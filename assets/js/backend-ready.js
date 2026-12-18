/* Igbajo Polytechnic backend adapter.
 * Loads the Supabase browser SDK only after approved public config is present.
 * All authorization is enforced by database RLS; UI role checks are not security.
 */
(function () {
  "use strict";
  const cfg = window.IGBAJO_BACKEND_CONFIG || {};
  const state = { configured: Boolean(cfg.supabaseUrl && cfg.supabaseAnonKey), client: null, sdkLoaded: false };
  let sdkPromise;

  function loadSdk() {
    if (window.supabase && window.supabase.createClient) {
      state.sdkLoaded = true;
      return Promise.resolve(window.supabase);
    }
    if (!sdkPromise) {
      sdkPromise = new Promise((resolve, reject) => {
        const script = document.createElement("script");
        script.src = "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/dist/umd/supabase.js";
        script.async = true;
        script.onload = () => {
          if (!window.supabase || !window.supabase.createClient) return reject(new Error("Supabase SDK did not initialise."));
          state.sdkLoaded = true;
          resolve(window.supabase);
        };
        script.onerror = () => reject(new Error("Could not load the Supabase SDK. Check network/CDN access."));
        document.head.appendChild(script);
      });
    }
    return sdkPromise;
  }

  async function init() {
    if (!state.configured) return { ready: false, reason: "Project URL and public anon key have not been configured." };
    const sdk = await loadSdk();
    state.client = sdk.createClient(cfg.supabaseUrl, cfg.supabaseAnonKey, {
      auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true }
    });
    const { error } = await state.client.auth.getSession();
    if (error) throw error;
    return { ready: true };
  }

  function requireClient() {
    if (!state.client) throw new Error("The institutional backend is not configured or has not initialised.");
    return state.client;
  }

  async function signUp({ email, password, fullName }) {
    const client = requireClient();
    return client.auth.signUp({ email, password, options: { data: { full_name: fullName } } });
  }
  async function signIn({ email, password }) {
    return requireClient().auth.signInWithPassword({ email, password });
  }
  async function signOut() { return requireClient().auth.signOut(); }
  async function getSession() { return requireClient().auth.getSession(); }

  async function createApplicationDraft({ entryType, programmeId, intake }) {
    const client = requireClient();
    const { data: { user }, error: userError } = await client.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Sign in before starting an application.");
    return client.from("applications").insert({
      applicant_id: user.id, entry_type: entryType, programme_id: programmeId || null,
      intake: intake || null, status: "draft"
    }).select().single();
  }

  async function listMyApplications() {
    return requireClient().from("applications").select("id,application_number,entry_type,intake,status,created_at,updated_at").order("created_at", { ascending: false });
  }

  async function uploadMyDocument({ file, documentType, applicationId }) {
    const client = requireClient();
    const { data: { user }, error: userError } = await client.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Sign in before uploading documents.");
    if (!(file instanceof File)) throw new Error("Choose a valid document file.");
    const allowed = ["application/pdf", "image/jpeg", "image/png"];
    if (!allowed.includes(file.type)) throw new Error("Only PDF, JPEG and PNG files are accepted.");
    if (file.size > 10 * 1024 * 1024) throw new Error("File exceeds the 10 MB initial limit.");
    const safeName = file.name.replace(/[^a-zA-Z0-9._-]/g, "_");
    const path = user.id + "/" + crypto.randomUUID() + "-" + safeName;
    const bucket = cfg.storageBucket || "student-private-documents";
    const uploaded = await client.storage.from(bucket).upload(path, file, { upsert: false, contentType: file.type });
    if (uploaded.error) throw uploaded.error;
    const record = await client.from("document_records").insert({
      owner_id: user.id, application_id: applicationId || null,
      document_type: documentType, storage_path: path, original_filename: file.name,
      mime_type: file.type, file_size_bytes: file.size
    }).select().single();
    if (record.error) {
      await client.storage.from(bucket).remove([path]);
      throw record.error;
    }
    return record;
  }

  async function getMyStudentRecord() {
    const client = requireClient();
    const { data: { user }, error: userError } = await client.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Sign in to access student services.");
    return client.from("student_records")
      .select("id,matric_number,entry_session,current_level,academic_status,programme_id,programmes(title,code)")
      .eq("user_id", user.id).maybeSingle();
  }

  async function listMyEnrollments() {
    const student = await getMyStudentRecord();
    if (student.error) throw student.error;
    if (!student.data) return { data: [], error: null };
    return requireClient().from("course_enrollments")
      .select("id,status,registered_at,courses(code,title,credit_units,semester),academic_sessions(name)")
      .eq("student_id", student.data.id).order("registered_at", { ascending: false });
  }

  async function listOpenRegistrationWindows() {
    return requireClient().from("course_registration_windows")
      .select("id,session_id,programme_id,level,semester,opens_at,closes_at")
      .eq("is_open", true).lte("opens_at", new Date().toISOString()).gte("closes_at", new Date().toISOString());
  }

  async function listActiveCourses() {
    return requireClient().from("courses")
      .select("id,code,title,level,semester,credit_units,programme_id")
      .eq("is_active", true).order("code");
  }

  async function registerCourse({ courseId, sessionId }) {
    const student = await getMyStudentRecord();
    if (student.error) throw student.error;
    if (!student.data) throw new Error("No student record is linked to this account. Contact the Registry.");
    return requireClient().from("course_enrollments")
      .insert({ student_id: student.data.id, course_id: courseId, session_id: sessionId, status: "registered" })
      .select().single();
  }

  async function listMyTimetable() {
    const student = await getMyStudentRecord();
    if (student.error) throw student.error;
    if (!student.data) return { data: [], error: null };
    const enrolments = await requireClient().from("course_enrollments")
      .select("course_id,session_id").eq("student_id", student.data.id).eq("status", "registered");
    if (enrolments.error) throw enrolments.error;
    if (!enrolments.data.length) return { data: [], error: null };
    const pairs = enrolments.data;
    const courseIds = [...new Set(pairs.map(x => x.course_id))];
    const sessionIds = [...new Set(pairs.map(x => x.session_id))];
    return requireClient().from("timetable_entries")
      .select("id,starts_at,ends_at,venue,delivery_mode,courses(code,title),academic_sessions(name)")
      .in("course_id", courseIds).in("session_id", sessionIds).order("starts_at");
  }

  async function listMyAssignments() {
    const student = await getMyStudentRecord();
    if (student.error) throw student.error;
    if (!student.data) return { data: [], error: null };
    const enrolments = await requireClient().from("course_enrollments")
      .select("course_id,session_id").eq("student_id", student.data.id).eq("status", "registered");
    if (enrolments.error) throw enrolments.error;
    if (!enrolments.data.length) return { data: [], error: null };
    const courseIds = [...new Set(enrolments.data.map(x => x.course_id))];
    return requireClient().from("course_assignments")
      .select("id,title,instructions,due_at,max_score,courses(code,title)")
      .in("course_id", courseIds).eq("published", true).order("due_at");
  }

  async function submitAssignment({ assignmentId, responseText }) {
    const student = await getMyStudentRecord();
    if (student.error) throw student.error;
    if (!student.data) throw new Error("No linked student record was found.");
    return requireClient().from("assignment_submissions")
      .insert({ assignment_id: assignmentId, student_id: student.data.id, response_text: responseText })
      .select().single();
  }

  async function requestVerification({ requestType, destinationBody }) {
    const student = await getMyStudentRecord();
    if (student.error) throw student.error;
    if (!student.data) throw new Error("Only a linked student account can request academic verification.");
    const { data: { user }, error: userError } = await requireClient().auth.getUser();
    if (userError) throw userError;
    return requireClient().from("verification_requests").insert({
      student_record_id: student.data.id, request_type: requestType,
      destination_body: destinationBody || null, requested_by: user.id, status: "received"
    }).select().single();
  }

  async function listMyVerificationRequests() {
    return requireClient().from("verification_requests")
      .select("id,request_type,destination_body,reference_number,status,external_reference,created_at,updated_at")
      .order("created_at", { ascending: false });
  }

  async function listMyResults() {
    const student = await getMyStudentRecord();
    if (student.error) throw student.error;
    if (!student.data) return { data: [], error: null };
    const enrolments = await requireClient().from("course_enrollments")
      .select("id,courses(code,title),academic_sessions(name)")
      .eq("student_id", student.data.id);
    if (enrolments.error) throw enrolments.error;
    const ids = enrolments.data.map(x => x.id);
    if (!ids.length) return { data: [], error: null };
    return requireClient().from("results")
      .select("id,enrollment_id,score,grade,remarks,approved_at,workflow_status")
      .in("enrollment_id", ids).eq("workflow_status", "approved");
  }

  async function listPublicProgrammes() {
    return requireClient().from("programmes")
      .select("id,code,title,award_level,department,nbte_status,is_accepting_applications")
      .eq("is_accepting_applications", true).order("title");
  }

  async function listMyDocuments() {
    return requireClient().from("document_records")
      .select("id,document_type,original_filename,mime_type,file_size_bytes,review_status,created_at,storage_path")
      .order("created_at", { ascending: false });
  }

  async function getMyDocumentUrl(storagePath) {
    const client = requireClient();
    const bucket = cfg.storageBucket || "student-private-documents";
    return client.storage.from(bucket).createSignedUrl(storagePath, 60);
  }

  async function getMyProfile() {
    const client = requireClient();
    const { data: { user }, error: userError } = await client.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Sign in first.");
    return client.from("profiles").select("id,email,full_name,role,is_active").eq("id", user.id).single();
  }

  async function listMyAssignedCourses() {
    return requireClient().from("lecturer_course_assignments")
      .select("id,course_id,session_id,courses(id,code,title,level,semester,credit_units),academic_sessions(name)")
      .order("created_at", { ascending: false });
  }

  async function listCourseRoster({ courseId, sessionId }) {
    return requireClient().from("course_enrollments")
      .select("id,status,student_id,student_records(id,matric_number,current_level,academic_status,profiles(full_name,email))")
      .eq("course_id", courseId).eq("session_id", sessionId).eq("status", "registered");
  }

  async function createCourseAssignment({ courseId, sessionId, title, instructions, dueAt, maxScore }) {
    const { data: { user }, error: userError } = await requireClient().auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Sign in first.");
    return requireClient().from("course_assignments").insert({
      course_id: courseId, session_id: sessionId, title, instructions: instructions || "",
      due_at: dueAt || null, max_score: maxScore || 100, created_by: user.id, published: true
    }).select().single();
  }

  async function listCourseSubmissions(assignmentId) {
    return requireClient().from("assignment_submissions")
      .select("id,student_id,response_text,submitted_at,score,feedback,student_records(matric_number,current_level)")
      .eq("assignment_id", assignmentId).order("submitted_at");
  }

  async function gradeAssignmentSubmission({ submissionId, score, feedback }) {
    const { data: { user }, error: userError } = await requireClient().auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Sign in first.");
    return requireClient().from("assignment_submissions").update({
      score, feedback: feedback || "", graded_by: user.id, graded_at: new Date().toISOString()
    }).eq("id", submissionId).select().single();
  }

  async function submitCourseResult({ enrollmentId, score, grade, remarks }) {
    const client = requireClient();
    const existing = await client.from("results").select("id,workflow_status").eq("enrollment_id", enrollmentId).maybeSingle();
    if (existing.error) throw existing.error;
    if (existing.data?.workflow_status === "approved") throw new Error("This result is already approved and locked.");
    const payload = { enrollment_id: enrollmentId, score, grade, remarks: remarks || "", workflow_status: "submitted" };
    if (existing.data) return client.from("results").update(payload).eq("id", existing.data.id).select().single();
    return client.from("results").insert(payload).select().single();
  }

  async function listResultsForModeration() {
    return requireClient().from("results")
      .select("id,enrollment_id,score,grade,remarks,workflow_status,submitted_by,created_at,course_enrollments(id,student_records(matric_number),courses(code,title),academic_sessions(name))")
      .in("workflow_status", ["submitted","returned"]).order("created_at");
  }

  async function approveResult(resultId) {
    return requireClient().from("results").update({ workflow_status: "approved", returned_note: null })
      .eq("id", resultId).select().single();
  }

  async function returnResult(resultId, note) {
    return requireClient().from("results").update({ workflow_status: "returned", returned_note: note })
      .eq("id", resultId).select().single();
  }

  async function listCourseAssignments({ courseId, sessionId }) {
    return requireClient().from("course_assignments")
      .select("id,title,instructions,due_at,max_score,published,created_at")
      .eq("course_id", courseId).eq("session_id", sessionId).order("created_at", { ascending: false });
  }

  async function listApplicationsForReview() {
    return requireClient().from("applications")
      .select("id,application_number,entry_type,intake,status,created_at,applicant:profiles!applications_applicant_id_fkey(full_name,email)")
      .order("created_at", { ascending: false });
  }

  async function updateApplicationStatus({ applicationId, status }) {
    return requireClient().from("applications").update({ status }).eq("id", applicationId).select().single();
  }

  async function listDocumentsForReview() {
    return requireClient().from("document_records")
      .select("id,owner_id,application_id,document_type,storage_path,original_filename,mime_type,file_size_bytes,review_status,created_at")
      .order("created_at", { ascending: false });
  }

  async function reviewDocument({ documentId, reviewStatus }) {
    const { data: { user }, error: userError } = await requireClient().auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Sign in first.");
    return requireClient().from("document_records").update({
      review_status: reviewStatus, reviewed_by: user.id, reviewed_at: new Date().toISOString()
    }).eq("id", documentId).select().single();
  }

  async function updateVerificationStatus({ requestId, status, externalReference, outcomeNote }) {
    const { data: { user }, error: userError } = await requireClient().auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Sign in first.");
    return requireClient().from("verification_requests").update({
      status, external_reference: externalReference || null,
      outcome_note: outcomeNote || null, handled_by: user.id
    }).eq("id", requestId).select().single();
  }

  async function readiness() {
    const result = { configured: state.configured, sdkLoaded: state.sdkLoaded, authenticated: false, database: false, message: "" };
    if (!state.configured) {
      result.message = "Waiting for the approved Supabase project URL and anon key.";
      return result;
    }
    try {
      await init();
      const session = await getSession();
      result.authenticated = Boolean(session.data && session.data.session);
      const probe = await state.client.from("programmes").select("id", { head: true, count: "exact" });
      if (probe.error) throw probe.error;
      result.database = true;
      result.message = "Supabase connection and public programme-table access are responding.";
    } catch (error) {
      result.message = error.message || "Backend connection check failed.";
    }
    return result;
  }

  window.IgbajoBackend = Object.freeze({
    init, readiness, signUp, signIn, signOut, getSession,
    createApplicationDraft, listMyApplications, uploadMyDocument,
    getMyStudentRecord, listMyEnrollments, listOpenRegistrationWindows, listActiveCourses,
    registerCourse, listMyTimetable, listMyAssignments, submitAssignment,
    requestVerification, listMyVerificationRequests, listMyResults
  });
})();
