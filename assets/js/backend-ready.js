/* Igbajo Polytechnic backend adapter.
 * Loads the Supabase browser SDK only after approved public config is present.
 * All authorization is enforced by database RLS; UI role checks are not security.
 */
(function () {
  "use strict";
  const cfg = window.IGBAJO_BACKEND_CONFIG || {};
  const state = { configured: Boolean(cfg.supabaseUrl && cfg.supabaseAnonKey), client: null, sdkLoaded: false };
  let sdkPromise;
  let initPromise;

  function loadSdk() {
    if (window.supabase && window.supabase.createClient) {
      state.sdkLoaded = true;
      return Promise.resolve(window.supabase);
    }
    if (!sdkPromise) {
      sdkPromise = new Promise((resolve, reject) => {
        const script = document.createElement("script");
        let settled = false;
        const timeout = window.setTimeout(() => {
          if (settled) return;
          settled = true;
          script.remove();
          reject(new Error("Timed out loading the Supabase SDK. Check the connection and try again."));
        }, 15000);
        const finish = (error, sdk) => {
          if (settled) return;
          settled = true;
          window.clearTimeout(timeout);
          if (error) reject(error);
          else resolve(sdk);
        };
        script.src = "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/dist/umd/supabase.js";
        script.async = true;
        script.onload = () => {
          if (!window.supabase || !window.supabase.createClient) {
            finish(new Error("Supabase SDK did not initialise."));
            return;
          }
          state.sdkLoaded = true;
          finish(null, window.supabase);
        };
        script.onerror = () => finish(new Error("Could not load the Supabase SDK. Check network/CDN access."));
        document.head.appendChild(script);
      }).catch(error => {
        sdkPromise = null;
        throw error;
      });
    }
    return sdkPromise;
  }

  function init() {
    if (!state.configured) {
      return Promise.resolve({ ready: false, reason: "Project URL and public anon key have not been configured." });
    }
    if (state.client) return Promise.resolve({ ready: true });
    if (!initPromise) {
      initPromise = loadSdk().then(async sdk => {
        const client = sdk.createClient(cfg.supabaseUrl, cfg.supabaseAnonKey, {
          auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true }
        });
        const { error } = await client.auth.getSession();
        if (error) throw error;
        state.client = client;
        return { ready: true };
      }).catch(error => {
        initPromise = null;
        state.client = null;
        throw error;
      });
    }
    return initPromise;
  }

  function validatePublicConfig(projectUrl, publicKey) {
    let parsed;
    try { parsed = new URL(String(projectUrl || "").trim()); }
    catch { throw new Error("Enter a valid Supabase project URL, for example https://your-project.supabase.co."); }
    if (parsed.protocol !== "https:" || !parsed.hostname.endsWith(".supabase.co")) {
      throw new Error("Use the HTTPS URL of the institution-owned Supabase project (…supabase.co).");
    }
    const key = String(publicKey || "").trim();
    if (!key) throw new Error("Enter the Supabase anon or publishable key.");
    if (/^sb_secret_/i.test(key)) throw new Error("A secret key was detected. Only the public anon/publishable key is allowed in the browser.");
    try {
      const payload = key.split(".")[1];
      if (payload) {
        const decoded = JSON.parse(atob(payload.replace(/-/g, "+").replace(/_/g, "/")));
        if (decoded.role === "service_role") throw new Error("A service-role key was detected. It must never be used in the browser.");
      }
    } catch (error) {
      if (/service-role/i.test(error.message)) throw error;
    }
    return { url: parsed.origin, key };
  }

  function configure({ supabaseUrl, supabaseAnonKey }) {
    const safe = validatePublicConfig(supabaseUrl, supabaseAnonKey);
    cfg.supabaseUrl = safe.url;
    cfg.supabaseAnonKey = safe.key;
    state.configured = true;
    state.client = null;
    initPromise = null;
    return { configured: true, projectUrl: safe.url };
  }

  function requireClient() {
    if (!state.client) throw new Error("The institutional backend is not configured or has not initialised.");
    return state.client;
  }

  async function getMyApplicantDetails() {
    const client = requireClient();
    const { data: { user }, error } = await client.auth.getUser();
    if (error) throw error;
    if (!user) throw new Error("Sign in first.");
    return client.from("applicant_details")
      .select("date_of_birth,address,state_of_origin,lga,next_of_kin_name,next_of_kin_phone")
      .eq("applicant_id", user.id).maybeSingle();
  }

  async function saveMyApplicantDetails({ dateOfBirth, address, stateOfOrigin, lga, nextOfKinName, nextOfKinPhone }) {
    const client = requireClient();
    const { data: { user }, error } = await client.auth.getUser();
    if (error) throw error;
    if (!user) throw new Error("Sign in first.");
    return client.from("applicant_details").upsert({
      applicant_id: user.id, date_of_birth: dateOfBirth || null,
      address: (address || "").trim(), state_of_origin: (stateOfOrigin || "").trim(),
      lga: (lga || "").trim(), next_of_kin_name: (nextOfKinName || "").trim() || null,
      next_of_kin_phone: (nextOfKinPhone || "").trim() || null
    }, { onConflict: "applicant_id" }).select().single();
  }

  async function submitMyApplication({ applicationId }) {
    if (!applicationId) throw new Error("Select an application to submit.");
    return requireClient().rpc("submit_application", { p_application_id: applicationId });
  }

  async function listApplicationDocumentRequirements() {
    return requireClient().from("application_document_requirements")
      .select("id,entry_type,document_type,display_label,instructions,is_required,is_active,sort_order")
      .order("entry_type").order("sort_order").order("display_label");
  }

  async function saveApplicationDocumentRequirement({ entryType, documentType, displayLabel, instructions, isRequired, isActive, sortOrder }) {
    return requireClient().from("application_document_requirements").upsert({
      entry_type: entryType, document_type: documentType, display_label: displayLabel.trim(),
      instructions: (instructions || "").trim() || null, is_required: Boolean(isRequired),
      is_active: Boolean(isActive), sort_order: Number.isFinite(Number(sortOrder)) ? Number(sortOrder) : 0
    }, { onConflict: "entry_type,document_type" }).select().single();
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

  async function listMyAssignmentSubmissions() {
    const student = await getMyStudentRecord();
    if (student.error) throw student.error;
    if (!student.data) return { data: [], error: null };
    return requireClient().from("assignment_submissions")
      .select("id,assignment_id,response_text,storage_path,submitted_at,score,feedback,graded_at")
      .eq("student_id", student.data.id).order("submitted_at", { ascending: false });
  }

  async function getAssignmentSubmissionUrl(storagePath) {
    if (!storagePath) throw new Error("No submitted file is attached.");
    return requireClient().storage.from("course-assignment-submissions").createSignedUrl(storagePath, 120);
  }

  async function submitAssignment({ assignmentId, responseText, file }) {
    const client = requireClient();
    const student = await getMyStudentRecord();
    if (student.error) throw student.error;
    if (!student.data) throw new Error("No linked student record was found.");
    const text = (responseText || "").trim();
    if (!text && !file) throw new Error("Write a response or attach a file before submitting.");
    let storagePath = null;
    if (file) {
      const allowed = [
        "application/pdf","application/msword",
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        "application/vnd.ms-powerpoint",
        "application/vnd.openxmlformats-officedocument.presentationml.presentation",
        "application/vnd.ms-excel",
        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        "text/plain","image/jpeg","image/png"
      ];
      if (!(file instanceof File) || !allowed.includes(file.type)) {
        throw new Error("Choose a PDF, Word, PowerPoint, Excel, text, JPEG or PNG file.");
      }
      if (file.size > 25 * 1024 * 1024) throw new Error("Assignment files must not exceed 25 MB.");
      const safeName = file.name.replace(/[^a-zA-Z0-9._-]/g, "_");
      const { data: { user }, error } = await client.auth.getUser();
      if (error) throw error;
      if (!user) throw new Error("Sign in before submitting assignment work.");
      storagePath = user.id + "/" + assignmentId + "/" + crypto.randomUUID() + "-" + safeName;
      const uploaded = await client.storage.from("course-assignment-submissions")
        .upload(storagePath, file, { upsert: false, contentType: file.type });
      if (uploaded.error) throw uploaded.error;
    }
    const record = await client.from("assignment_submissions").insert({
      assignment_id: assignmentId, student_id: student.data.id,
      response_text: text || null, storage_path: storagePath
    }).select().single();
    if (record.error) {
      if (storagePath) await client.storage.from("course-assignment-submissions").remove([storagePath]);
      throw record.error;
    }
    return record;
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

  async function getCurrentAcademicSession() {
    return requireClient().from("academic_sessions").select("id,name").eq("is_current",true).maybeSingle();
  }
  async function listInstitutionalCourses() {
    return requireClient().from("courses")
      .select("id,code,title,level,semester,credit_units,programme_id")
      .eq("is_active",true).order("code");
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

  async function listCourseLearningUnits({ courseId, sessionId }) {
    return requireClient().from("course_learning_units")
      .select("id,title,summary,content,resource_url,resource_label,unit_type,sort_order,is_published,created_at,updated_at")
      .eq("course_id", courseId).eq("session_id", sessionId)
      .order("sort_order").order("created_at");
  }

  async function listMyLearningUnits() {
    const student = await getMyStudentRecord();
    if (student.error) throw student.error;
    if (!student.data) return { data: [], error: null };
    const enrolments = await requireClient().from("course_enrollments")
      .select("course_id,session_id").eq("student_id", student.data.id).eq("status", "registered");
    if (enrolments.error) throw enrolments.error;
    if (!enrolments.data.length) return { data: [], error: null };
    const courseIds = [...new Set(enrolments.data.map(x => x.course_id))];
    const sessionIds = [...new Set(enrolments.data.map(x => x.session_id))];
    return requireClient().from("course_learning_units")
      .select("id,course_id,session_id,title,summary,content,resource_url,resource_label,unit_type,sort_order,created_at,courses(code,title),academic_sessions(name)")
      .in("course_id", courseIds).in("session_id", sessionIds)
      .eq("is_published", true).order("sort_order").order("created_at");
  }

  async function listMyLearningProgress() {
    const student = await getMyStudentRecord();
    if (student.error) throw student.error;
    if (!student.data) return { data: [], error: null };
    return requireClient().from("course_learning_progress")
      .select("learning_unit_id,completed_at")
      .eq("student_id", student.data.id);
  }

  async function setCourseLearningUnitCompletion({ unitId, completed }) {
    return requireClient().rpc("set_course_learning_unit_completion", {
      p_learning_unit_id: unitId, p_completed: Boolean(completed)
    });
  }

  async function createCourseLearningUnit({ courseId, sessionId, title, summary, content, resourceUrl, resourceLabel, unitType, sortOrder, published }) {
    const { data: { user }, error: userError } = await requireClient().auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Sign in first.");
    return requireClient().from("course_learning_units").insert({
      course_id: courseId, session_id: sessionId, title: title.trim(),
      summary: summary || "", content: content || "",
      resource_url: resourceUrl || null, resource_label: resourceLabel || null,
      unit_type: unitType || "lesson", sort_order: Number(sortOrder) || 0,
      is_published: Boolean(published), created_by: user.id
    }).select().single();
  }

  async function updateCourseLearningUnit({ unitId, title, summary, content, resourceUrl, resourceLabel, unitType, sortOrder, published }) {
    return requireClient().from("course_learning_units").update({
      title: title.trim(), summary: summary || "", content: content || "",
      resource_url: resourceUrl || null, resource_label: resourceLabel || null,
      unit_type: unitType || "lesson", sort_order: Number(sortOrder) || 0,
      is_published: Boolean(published)
    }).eq("id", unitId).select().single();
  }

  async function deleteCourseLearningUnit(unitId) {
    return requireClient().from("course_learning_units").delete().eq("id", unitId);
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
      .select("id,student_id,response_text,storage_path,submitted_at,score,feedback,student_records(matric_number,current_level)")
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
      .select("id,applicant_id,application_number,entry_type,intake,status,created_at,applicant:profiles!applications_applicant_id_fkey(full_name,email)")
      .order("created_at", { ascending: false });
  }

  async function matriculateApplicant({ applicantId, applicationId, matricNumber, entrySession, currentLevel }) {
    return requireClient().functions.invoke("matriculate-applicant", {
      body: {
        applicant_id: applicantId, application_id: applicationId,
        matric_number: matricNumber, entry_session: entrySession, current_level: currentLevel
      }
    });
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

  async function listAcademicSessions() {
    return requireClient().from("academic_sessions")
      .select("id,name,starts_on,ends_on,is_current").order("starts_on", { ascending: false });
  }

  async function listFeeAssessments() {
    const profile = await getMyProfile();
    if (profile.error) throw profile.error;
    let query = requireClient().from("fee_assessments")
      .select("id,student_id,session_id,fee_code,description,amount,currency,due_at,status,created_at,student_records(matric_number),academic_sessions(name)")
      .order("created_at", { ascending: false });
    if (profile.data.role === "student") {
      const student = await getMyStudentRecord();
      if (student.error) throw student.error;
      if (!student.data) return { data: [], error: null };
      query = query.eq("student_id", student.data.id);
    } else if (!["bursar","registrar","super_admin"].includes(profile.data.role)) {
      throw new Error("Your account is not authorised to view fee assessments.");
    }
    return query;
  }

  async function createFeeAssessment({ studentId, sessionId, feeCode, description, amount, currency, dueAt }) {
    const { data: { user }, error } = await requireClient().auth.getUser();
    if (error) throw error;
    if (!user) throw new Error("Sign in first.");
    return requireClient().from("fee_assessments").insert({
      student_id: studentId, session_id: sessionId, fee_code: feeCode,
      description, amount, currency: currency || "NGN", due_at: dueAt || null, assessed_by: user.id
    }).select().single();
  }

  async function findStudentByMatricNumber(matricNumber) {
    return requireClient().from("student_records")
      .select("id,matric_number,current_level,academic_status,programme_id,user_id")
      .eq("matric_number", matricNumber.trim()).maybeSingle();
  }

  async function createPaymentReference({ feeAssessmentId, studentId, amount, currency, paymentChannel, paymentReference }) {
    return requireClient().from("payment_records").insert({
      fee_assessment_id: feeAssessmentId, student_id: studentId, amount,
      currency: currency || "NGN", payment_channel: paymentChannel || null,
      payment_reference: paymentReference, status: "pending"
    }).select().single();
  }

  async function listPaymentRecords() {
    return requireClient().from("payment_records")
      .select("id,fee_assessment_id,student_id,amount,currency,payment_channel,payment_reference,status,submitted_at,verified_at,verification_note,fee_assessments(fee_code,description,amount),student_records(matric_number)")
      .order("submitted_at", { ascending: false });
  }

  async function updatePaymentRecord({ paymentId, status, note }) {
    return requireClient().from("payment_records").update({
      status, verification_note: note || null
    }).eq("id", paymentId).select().single();
  }

  async function listRegistrationWindows() {
    return requireClient().from("course_registration_windows")
      .select("id,session_id,programme_id,level,semester,opens_at,closes_at,is_open,created_at,academic_sessions(name)")
      .order("opens_at", { ascending: false });
  }

  async function createRegistrationWindow({ sessionId, programmeId, level, semester, opensAt, closesAt, isOpen }) {
    const { data: { user }, error } = await requireClient().auth.getUser();
    if (error) throw error;
    if (!user) throw new Error("Sign in first.");
    if (!sessionId || !opensAt || !closesAt || new Date(closesAt) <= new Date(opensAt)) {
      throw new Error("Choose a session and a valid opening/closing time range.");
    }
    return requireClient().from("course_registration_windows").insert({
      session_id: sessionId, programme_id: programmeId || null,
      level: (level || "").trim() || null, semester: (semester || "").trim() || null,
      opens_at: opensAt, closes_at: closesAt, is_open: Boolean(isOpen), created_by: user.id
    }).select().single();
  }

  async function updateRegistrationWindow({ windowId, sessionId, level, semester, opensAt, closesAt, isOpen }) {
    if (!windowId) throw new Error("Select a registration window.");
    const patch = { is_open: Boolean(isOpen) };
    if (sessionId) patch.session_id = sessionId;
    if (level !== undefined) patch.level = (level || "").trim() || null;
    if (semester !== undefined) patch.semester = (semester || "").trim() || null;
    if (opensAt) patch.opens_at = opensAt;
    if (closesAt) patch.closes_at = closesAt;
    if (patch.opens_at && patch.closes_at && new Date(patch.closes_at) <= new Date(patch.opens_at)) {
      throw new Error("The closing time must be after the opening time.");
    }
    return requireClient().from("course_registration_windows")
      .update(patch).eq("id", windowId).select().single();
  }

  async function listTimetableEntries(sessionId) {
    return requireClient().from("timetable_entries")
      .select("id,course_id,session_id,starts_at,ends_at,venue,delivery_mode,courses(code,title),academic_sessions(name)")
      .eq("session_id", sessionId).order("starts_at");
  }

  async function createTimetableEntry({ courseId, sessionId, startsAt, endsAt, venue, deliveryMode }) {
    const { data: { user }, error } = await requireClient().auth.getUser();
    if (error) throw error;
    if (!user) throw new Error("Sign in first.");
    return requireClient().from("timetable_entries").insert({
      course_id: courseId, session_id: sessionId, starts_at: startsAt,
      ends_at: endsAt, venue: venue || null, delivery_mode: deliveryMode || "in_person",
      created_by: user.id
    }).select().single();
  }

  async function deleteTimetableEntry(entryId) {
    return requireClient().from("timetable_entries").delete().eq("id", entryId).select().single();
  }

  async function createAcademicNotice({ title, body, audience, expiresAt }) {
    const { data: { user }, error } = await requireClient().auth.getUser();
    if (error) throw error;
    if (!user) throw new Error("Sign in first.");
    return requireClient().from("academic_notices").insert({
      title, body, audience: audience || "all",
      published_at: new Date().toISOString(), expires_at: expiresAt || null, created_by: user.id
    }).select().single();
  }

  async function listAcademicNotices() {
    return requireClient().from("academic_notices")
      .select("id,title,body,audience,published_at,expires_at,created_at")
      .order("published_at", { ascending: false });
  }

  async function listCourseAttendanceSessions({ courseId, sessionId }) {
    return requireClient().from("attendance_sessions")
      .select("id,held_at,topic,created_at")
      .eq("course_id", courseId).eq("session_id", sessionId).order("held_at", { ascending: false });
  }

  async function createAttendanceSession({ courseId, sessionId, heldAt, topic }) {
    const { data: { user }, error } = await requireClient().auth.getUser();
    if (error) throw error;
    if (!user) throw new Error("Sign in first.");
    return requireClient().from("attendance_sessions").insert({
      course_id: courseId, session_id: sessionId, held_at: heldAt,
      topic: topic || null, created_by: user.id
    }).select().single();
  }

  async function listAttendanceRecords(attendanceSessionId) {
    return requireClient().from("attendance_records")
      .select("id,student_id,attendance_status,note,recorded_at,student_records(matric_number,current_level)")
      .eq("attendance_session_id", attendanceSessionId).order("recorded_at");
  }

  async function saveAttendance({ attendanceSessionId, studentId, attendanceStatus, note }) {
    const { data: { user }, error } = await requireClient().auth.getUser();
    if (error) throw error;
    if (!user) throw new Error("Sign in first.");
    return requireClient().from("attendance_records").upsert({
      attendance_session_id: attendanceSessionId, student_id: studentId,
      attendance_status: attendanceStatus, note: note || null, recorded_by: user.id
    }, { onConflict: "attendance_session_id,student_id" }).select().single();
  }

  async function listMyAttendance() {
    return requireClient().from("attendance_records")
      .select("id,attendance_status,note,recorded_at,attendance_sessions(held_at,topic,courses(code,title),academic_sessions(name))")
      .order("recorded_at", { ascending: false });
  }

  async function recordAcademicProgression({ studentId, fromLevel, toLevel, decision, effectiveOn, reason }) {
    const { data: { user }, error } = await requireClient().auth.getUser();
    if (error) throw error;
    if (!user) throw new Error("Sign in first.");
    return requireClient().from("academic_progression").insert({
      student_id: studentId, from_level: fromLevel || null, to_level: toLevel || null,
      decision, effective_on: effectiveOn || new Date().toISOString().slice(0,10),
      reason: reason || null, recorded_by: user.id
    }).select().single();
  }

  async function createStudentServiceRequest({ requestType, reason, requestedEffectiveDate }) {
    const student = await getMyStudentRecord();
    if (student.error) throw student.error;
    if (!student.data) throw new Error("Only a linked student account can submit an academic continuation request.");
    const { data: { user }, error } = await requireClient().auth.getUser();
    if (error) throw error;
    return requireClient().from("student_service_requests").insert({
      student_id: student.data.id, request_type: requestType, reason,
      requested_effective_date: requestedEffectiveDate || null,
      requested_by: user.id, status: "submitted"
    }).select().single();
  }

  async function listStudentServiceRequests() {
    return requireClient().from("student_service_requests")
      .select("id,request_number,student_id,request_type,reason,requested_effective_date,status,review_note,created_at,updated_at,student_records(matric_number,current_level,academic_status)")
      .order("created_at", { ascending: false });
  }

  async function updateStudentServiceRequest({ requestId, status, reviewNote }) {
    return requireClient().from("student_service_requests")
      .update({ status, review_note: reviewNote || null })
      .eq("id", requestId).select().single();
  }

  async function listAcademicProgression(studentId) {
    let query = requireClient().from("academic_progression")
      .select("id,student_id,from_level,to_level,decision,effective_on,reason,created_at,student_records(matric_number)")
      .order("effective_on", { ascending: false });
    if (studentId) query = query.eq("student_id", studentId);
    return query;
  }

  async function uploadAcademicIssueFile({ studentId, documentType, file, documentNumber, recipient, notes }) {
    const client = requireClient();
    const { data: { user }, error } = await client.auth.getUser();
    if (error) throw error;
    if (!user) throw new Error("Sign in first.");
    if (!(file instanceof File)) throw new Error("Choose a document file.");
    if (!["application/pdf"].includes(file.type)) throw new Error("Academic documents must be uploaded as PDF files.");
    if (file.size > 10 * 1024 * 1024) throw new Error("File exceeds the private storage bucket's 10 MB limit.");
    const student = await client.from("student_records").select("id,user_id").eq("id", studentId).single();
    if (student.error) throw student.error;
    const safeName = file.name.replace(/[^a-zA-Z0-9._-]/g, "_");
    const path = student.data.user_id + "/issued-documents/" + crypto.randomUUID() + "-" + safeName;
    const bucket = cfg.storageBucket || "student-private-documents";
    const uploaded = await client.storage.from(bucket).upload(path, file, { upsert: false, contentType: file.type });
    if (uploaded.error) throw uploaded.error;
    const record = await client.from("academic_document_issues").insert({
      student_id: studentId, document_type: documentType, issue_status: "draft",
      document_number: documentNumber || null, storage_path: path,
      recipient: recipient || null, notes: notes || null, created_by: user.id
    }).select().single();
    if (record.error) {
      await client.storage.from(bucket).remove([path]);
      throw record.error;
    }
    return record;
  }

  async function listAcademicDocumentIssues() {
    return requireClient().from("academic_document_issues")
      .select("id,student_id,document_type,issue_status,document_number,storage_path,recipient,notes,approved_by,approved_at,issued_by,issued_at,created_at,student_records(matric_number,current_level,academic_status)")
      .order("created_at", { ascending: false });
  }

  async function updateAcademicDocumentIssue({ issueId, issueStatus, documentNumber, recipient, notes }) {
    return requireClient().from("academic_document_issues").update({
      issue_status: issueStatus,
      document_number: documentNumber || null,
      recipient: recipient || null,
      notes: notes || null
    }).eq("id", issueId).select().single();
  }

  async function listInstitutionalUsers() {
    return requireClient().from("profiles")
      .select("id,email,full_name,role,is_active,created_at")
      .order("created_at", { ascending: false }).limit(200);
  }

  async function listAuditLogs() {
    return requireClient().from("audit_logs")
      .select("id,actor_id,action,table_name,record_id,occurred_at,metadata")
      .order("occurred_at", { ascending: false }).limit(100);
  }

  async function provisionStaffRole({ userId, role }) {
    return requireClient().functions.invoke("provision-staff", {
      body: { user_id: userId, role }
    });
  }

  // Authenticated examination APIs. Question answer keys are never selected by browser queries.
  async function listMyExamAssessments() {
    return requireClient().from("exam_assessments").select("id,course_id,session_id,title,instructions,duration_minutes,available_from,available_until,attempt_limit,pass_mark,status,courses(code,title)").eq("status","published").order("available_from");
  }
  async function startExamAttempt(assessmentId) {
    return requireClient().rpc("start_exam_attempt",{p_assessment_id:assessmentId});
  }
  async function getExamAttemptDetails(attemptId) {
    return requireClient().from("exam_attempts")
      .select("id,started_at,expires_at,status,submitted_at")
      .eq("id",attemptId).maybeSingle();
  }
  async function getExamAttemptQuestions(attemptId) {
    return requireClient().rpc("get_exam_attempt_questions",{p_attempt_id:attemptId});
  }
  async function saveExamAttemptAnswers(attemptId,answers) {
    return requireClient().rpc("save_exam_attempt_answers",{p_attempt_id:attemptId,p_answers:answers});
  }
  async function submitExamAttempt(attemptId,answers) {
    return requireClient().rpc("submit_exam_attempt",{p_attempt_id:attemptId,p_answers:answers});
  }
  async function listMyExamAttempts() {
    return requireClient().from("exam_attempts").select("id,assessment_id,started_at,expires_at,submitted_at,status,score,total_points,exam_assessments(title,instructions,duration_minutes)").order("created_at",{ascending:false});
  }
  async function listCourseDiscussions({courseId,includeHidden=false,limit=100}={}) {
    let query=requireClient().from("course_discussions").select("id,course_id,session_id,author_id,title,body,status,created_at,course_discussion_replies(id,author_id,body,status,created_at),courses(code,title)").order("created_at",{ascending:false}).limit(Math.min(Math.max(Number(limit)||100,1),200));
    if(!includeHidden) query=query.eq("status","published");
    if(courseId) query=query.eq("course_id",courseId);
    return query;
  }
  async function createCourseDiscussion({courseId,sessionId,title,body}) {
    const {data:{user},error}=await requireClient().auth.getUser(); if(error) throw error; if(!user) throw new Error("Sign in first.");
    return requireClient().from("course_discussions").insert({course_id:courseId,session_id:sessionId,author_id:user.id,title:title.trim(),body:body.trim()}).select().single();
  }
  async function replyToCourseDiscussion({discussionId,body}) {
    const {data:{user},error}=await requireClient().auth.getUser(); if(error) throw error; if(!user) throw new Error("Sign in first.");
    return requireClient().from("course_discussion_replies").insert({discussion_id:discussionId,author_id:user.id,body:body.trim()}).select().single();
  }
  async function listLibraryResources({courseId,category,queryText,includeDrafts=false,offset=0,limit=50}={}) {
    let query=requireClient().from("library_resources").select("id,title,description,resource_type,category,course_id,session_id,external_url,storage_path,visibility,status,created_at,courses(code,title)").order("title");
    if(!includeDrafts) query=query.eq("status","published");
    if(courseId) query=query.eq("course_id",courseId);
    if(category) query=query.eq("category",category);
    if(queryText) {
      const term=String(queryText).normalize("NFKC").trim().replace(/[^a-zA-Z0-9\s-]/g," ").slice(0,80);
      if(term) query=query.or("title.ilike.%"+term+"%,description.ilike.%"+term+"%,category.ilike.%"+term+"%");
    }
    const start=Math.max(0,Number(offset)||0),size=Math.min(Math.max(Number(limit)||50,1),100);
    return query.range(start,start+size-1);
  }
  async function createSignedLibraryResourceUrl(path) {
    const result=await requireClient().storage.from("institutional-library").createSignedUrl(path,300);
    if(result.error) throw result.error;
    return result.data.signedUrl;
  }
  async function createLibraryResource({title,description,resourceType,category,courseId,sessionId,externalUrl,storagePath,visibility}) {
    const {data:{user},error}=await requireClient().auth.getUser(); if(error) throw error; if(!user) throw new Error("Sign in first.");
    return requireClient().from("library_resources").insert({title:title.trim(),description:(description||"").trim(),resource_type:resourceType||"link",category:category||"general",course_id:courseId||null,session_id:sessionId||null,external_url:externalUrl||null,storage_path:storagePath||null,visibility:visibility||"institution",status:"draft",uploaded_by:user.id}).select().single();
  }
  async function listMySupportTickets() {
    return requireClient().from("student_support_tickets").select("id,ticket_number,requester_id,category,subject,description,status,priority,assigned_to,resolution_note,created_at,updated_at,student_support_messages(id,author_id,body,internal_note,created_at)").order("created_at",{ascending:false});
  }
  async function createSupportTicket({category,subject,description,priority}) {
    const {data:{user},error}=await requireClient().auth.getUser(); if(error) throw error; if(!user) throw new Error("Sign in first.");
    return requireClient().from("student_support_tickets").insert({requester_id:user.id,category:category.trim(),subject:subject.trim(),description:description.trim(),priority:priority||"normal"}).select().single();
  }
  async function addSupportTicketMessage({ticketId,body,internalNote=false}) {
    const {data:{user},error}=await requireClient().auth.getUser(); if(error) throw error; if(!user) throw new Error("Sign in first.");
    return requireClient().from("student_support_messages").insert({ticket_id:ticketId,author_id:user.id,body:body.trim(),internal_note:Boolean(internalNote)}).select().single();
  }
  async function updateSupportTicket({ticketId,status,priority,assignedTo,resolutionNote}) {
    const patch={};
    if(status!==undefined) patch.status=status;
    if(priority!==undefined) patch.priority=priority;
    if(assignedTo!==undefined) {
      if(assignedTo==="self") {
        const {data:{user},error}=await requireClient().auth.getUser();
        if(error) throw error;
        if(!user) throw new Error("Sign in first.");
        patch.assigned_to=user.id;
      } else patch.assigned_to=assignedTo;
    }
    if(resolutionNote!==undefined) patch.resolution_note=resolutionNote;
    return requireClient().from("student_support_tickets").update(patch).eq("id",ticketId).select().single();
  }

  async function getMyCourseContexts() {
    const student=await getMyStudentRecord();
    if(student.error) throw student.error;
    if(!student.data) return {data:[],error:null};
    return requireClient().from("course_enrollments").select("course_id,session_id,courses(code,title)").eq("student_id",student.data.id).eq("status","registered");
  }
  async function listTeachingExamAssessments(courseId) {
    let query=requireClient().from("exam_assessments").select("id,course_id,session_id,title,instructions,duration_minutes,available_from,available_until,attempt_limit,pass_mark,status,courses(code,title)").order("created_at",{ascending:false});
    if(courseId) query=query.eq("course_id",courseId);
    return query;
  }
  async function createExamAssessment({courseId,sessionId,title,instructions,durationMinutes,availableFrom,availableUntil,attemptLimit,passMark,status}) {
    const {data:{user},error}=await requireClient().auth.getUser(); if(error) throw error; if(!user) throw new Error("Sign in first.");
    return requireClient().from("exam_assessments").insert({course_id:courseId,session_id:sessionId,title:title.trim(),instructions:(instructions||"").trim(),duration_minutes:Number(durationMinutes)||30,available_from:availableFrom||null,available_until:availableUntil||null,attempt_limit:Number(attemptLimit)||1,pass_mark:passMark===undefined||passMark===null||passMark===""?40:Number(passMark),status:status||"draft",created_by:user.id}).select().single();
  }
  async function updateExamAssessmentStatus(assessmentId,status) {
    if(!["draft","published","closed"].includes(status)) throw new Error("Invalid assessment status.");
    return requireClient().from("exam_assessments").update({status}).eq("id",assessmentId).select().single();
  }
  async function addExamQuestion({assessmentId,prompt,options,correctOption,explanation,points,sortOrder}) {
    return requireClient().from("exam_questions").insert({assessment_id:assessmentId,prompt:prompt.trim(),options,correct_option:Number(correctOption),explanation:(explanation||"").trim(),points:Number(points)||1,sort_order:Number(sortOrder)||0}).select("id,assessment_id,prompt,options,explanation,points,sort_order").single();
  }
  async function updateExamQuestion({questionId,prompt,options,correctOption,explanation,points}) {
    return requireClient().from("exam_questions").update({
      prompt:prompt.trim(),options,correct_option:Number(correctOption),
      explanation:(explanation||"").trim(),points:Number(points)||1
    }).eq("id",questionId).select("id,assessment_id,prompt,options,explanation,points,sort_order").single();
  }
  async function listExamQuestions(assessmentId) {
    return requireClient().from("exam_questions").select("id,assessment_id,prompt,options,correct_option,explanation,points,sort_order").eq("assessment_id",assessmentId).order("sort_order");
  }
  async function deleteExamQuestion(questionId) {
    return requireClient().from("exam_questions").delete().eq("id",questionId);
  }
  async function listExamAttemptResponses(attemptId) {
    return requireClient().from("exam_responses")
      .select("id,selected_option,is_correct,awarded_points,exam_questions(prompt,options,correct_option,points)")
      .eq("attempt_id",attemptId).order("answered_at");
  }
  async function listAssessmentAttempts(assessmentId) {
    return requireClient().from("exam_attempts").select("id,student_id,started_at,expires_at,submitted_at,status,score,total_points,student_records(matric_number,profiles(full_name))").eq("assessment_id",assessmentId).order("created_at",{ascending:false});
  }
  async function updateCourseDiscussionReply({replyId,status}) {
    if(!["published","hidden"].includes(status)) throw new Error("Invalid reply moderation status.");
    return requireClient().from("course_discussion_replies").update({status}).eq("id",replyId).select().single();
  }
  async function updateCourseDiscussion({discussionId,status}) {
    return requireClient().from("course_discussions").update({status}).eq("id",discussionId).select().single();
  }
  async function updateLibraryResource({resourceId,status,visibility}) {
    return requireClient().from("library_resources").update({status,visibility}).eq("id",resourceId).select().single();
  }
  async function listSupportQueue({status,queryText,limit=100,offset=0}={}) {
    let query=requireClient().from("student_support_tickets").select("id,ticket_number,requester_id,category,subject,description,status,priority,assigned_to,resolution_note,created_at,updated_at,student_support_messages(id,author_id,body,internal_note,created_at)").order("created_at",{ascending:false});
    if(status) query=query.eq("status",status);
    const term=String(queryText||"").normalize("NFKC").trim().replace(/[^a-zA-Z0-9\s-]/g," ").replace(/\s+/g," ").slice(0,80);
    if(term) query=query.or("ticket_number.ilike.%"+term+"%,subject.ilike.%"+term+"%,description.ilike.%"+term+"%,category.ilike.%"+term+"%");
    const start=Math.max(0,Number(offset)||0),size=Math.min(Math.max(Number(limit)||100,1),200);
    return query.range(start,start+size-1);
  }

  async function invokeInstitutionalBridge(payload) {
    const client = requireClient();
    const { data: { session }, error: sessionError } = await client.auth.getSession();
    if (sessionError) throw sessionError;
    if (!session?.access_token) throw new Error("Sign in with an authorised ICT account first.");
    return client.functions.invoke("institutional-bridge", { body: payload || {} });
  }

  async function readiness() {
    const result = {
      configured: state.configured, sdkLoaded: state.sdkLoaded, authenticated: false,
      connection: false, database: false, schemaReady: false, missingTables: [], message: ""
    };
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
      result.connection = true;

      const requiredTables = [
        "profiles","applications","applicant_details","application_document_requirements","student_records","academic_sessions","courses",
        "course_enrollments","results","document_records","verification_requests",
        "lecturer_course_assignments","course_registration_windows","timetable_entries",
        "academic_notices","course_assignments","assignment_submissions","fee_assessments",
        "payment_records","attendance_sessions","attendance_records","academic_progression",
        "academic_document_issues","student_service_requests","course_learning_units","course_learning_progress","exam_assessments","exam_questions","exam_attempts","exam_responses","course_discussions","course_discussion_replies","library_resources","student_support_tickets","student_support_messages","audit_logs"
      ];
      const checks = await Promise.all(requiredTables.map(async table => {
        const { error } = await state.client.from(table).select("id", { head: true, count: "exact" });
        return { table, ok: !error, error: error?.message || null };
      }));
      result.missingTables = checks.filter(x => !x.ok).map(x => x.table);
      result.schemaReady = result.missingTables.length === 0;
      result.database = result.connection && result.schemaReady;
      result.message = result.schemaReady
        ? "Supabase is reachable and all required application tables are responding."
        : "Supabase is reachable, but the schema is incomplete. Missing or inaccessible tables: " + result.missingTables.join(", ");
    } catch (error) {
      result.message = error.message || "Backend connection check failed.";
    }
    return result;
  }

  window.IgbajoBackend = Object.freeze({
    init, configure, readiness, signUp, signIn, signOut, getSession, invokeInstitutionalBridge,
    getMyApplicantDetails, saveMyApplicantDetails, submitMyApplication,
    listApplicationDocumentRequirements, saveApplicationDocumentRequirement,
    createApplicationDraft, listMyApplications, listPublicProgrammes, uploadMyDocument,
    getMyStudentRecord, listMyEnrollments, listOpenRegistrationWindows, listActiveCourses,
    registerCourse, listMyTimetable, listMyAssignments, listMyAssignmentSubmissions, getAssignmentSubmissionUrl, submitAssignment,
    requestVerification, listMyVerificationRequests, listMyResults,
    listMyDocuments, getMyDocumentUrl, getMyProfile,
    listMyAssignedCourses, listCourseRoster, listCourseLearningUnits, listMyLearningUnits, listMyLearningProgress, setCourseLearningUnitCompletion, createCourseLearningUnit, updateCourseLearningUnit, deleteCourseLearningUnit, createCourseAssignment, listCourseAssignments,
    listCourseSubmissions, gradeAssignmentSubmission, submitCourseResult,
    listResultsForModeration, approveResult, returnResult,
    listApplicationsForReview, updateApplicationStatus, matriculateApplicant, listDocumentsForReview,
    reviewDocument, updateVerificationStatus,
    listAcademicSessions, listFeeAssessments, createFeeAssessment, findStudentByMatricNumber,
    createPaymentReference, listPaymentRecords, updatePaymentRecord,
    listRegistrationWindows, createRegistrationWindow, updateRegistrationWindow,
    listTimetableEntries, createTimetableEntry, deleteTimetableEntry, createAcademicNotice, listAcademicNotices,
    listCourseAttendanceSessions, createAttendanceSession, listAttendanceRecords,
    saveAttendance, listMyAttendance, createStudentServiceRequest, listStudentServiceRequests, updateStudentServiceRequest,
    recordAcademicProgression, listAcademicProgression,
    uploadAcademicIssueFile, listAcademicDocumentIssues, updateAcademicDocumentIssue,
    listInstitutionalUsers, listAuditLogs, provisionStaffRole,
    listMyExamAssessments, startExamAttempt, getExamAttemptDetails, getExamAttemptQuestions, saveExamAttemptAnswers, submitExamAttempt, listMyExamAttempts, updateExamAssessmentStatus,
    listCourseDiscussions, createCourseDiscussion, replyToCourseDiscussion,
    listLibraryResources, createLibraryResource, createSignedLibraryResourceUrl,
    listMySupportTickets, createSupportTicket, addSupportTicketMessage, updateSupportTicket,
    getMyCourseContexts, getCurrentAcademicSession, listInstitutionalCourses, listTeachingExamAssessments, createExamAssessment, addExamQuestion, updateExamQuestion, listExamQuestions, deleteExamQuestion, listAssessmentAttempts, listExamAttemptResponses,
    updateCourseDiscussion, updateCourseDiscussionReply, updateLibraryResource, listSupportQueue
  });
})();
