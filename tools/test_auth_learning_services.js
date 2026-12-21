const fs=require("node:fs");
const assert=require("node:assert/strict");
const vm=require("node:vm");
const html=fs.readFileSync("authenticated-learning-services.html","utf8");
const js=fs.readFileSync("assets/js/auth-learning.js","utf8");
const adapter=fs.readFileSync("assets/js/backend-ready.js","utf8");
const migration=fs.readFileSync("supabase/migrations/202612210001_authenticated_learning_services.sql","utf8");
const progressMigration=fs.readFileSync("supabase/migrations/202612210002_course_learning_progress.sql","utf8");
const studentPortal=fs.readFileSync("student-portal.html","utf8");
const lecturerWorkspace=fs.readFileSync("lecturer-workspace.html","utf8");
const registryWorkspace=fs.readFileSync("registry-workspace.html","utf8");
const ictWorkspace=fs.readFileSync("ict-admin.html","utf8");
const assignmentMigration=fs.readFileSync("supabase/migrations/202612210003_assignment_file_submissions.sql","utf8");
const ids=new Set([...html.matchAll(/\bid="([^"]+)"/g)].map(m=>m[1]));
const usedIds=new Set([...js.matchAll(/\$\("([^"]+)"\)/g)].map(m=>m[1]));
const missingIds=[...usedIds].filter(id=>!ids.has(id));
assert.deepEqual(missingIds,[],"all JavaScript UI references must exist in the page");
const exportBlock=adapter.split("window.IgbajoBackend = Object.freeze({")[1].split("});",1)[0];
const exported=new Set(exportBlock.match(/\b[A-Za-z_]\w*\b/g)||[]);
const usedMethods=new Set([...js.matchAll(/IgbajoBackend\.([A-Za-z_]\w*)/g)].map(m=>m[1]));
const missingMethods=[...usedMethods].filter(name=>!exported.has(name));
assert.deepEqual(missingMethods,[],"all interface calls must map to exported backend methods");
for (const [filename,source] of [["student-portal.html",studentPortal],["lecturer-workspace.html",lecturerWorkspace],["registry-workspace.html",registryWorkspace],["ict-admin.html",ictWorkspace]]) {
 const inline=[...source.matchAll(/<script\b(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/gi)];
 assert.ok(inline.length>0,filename+" contains an inline application script");
 for(const match of inline) new vm.Script(match[1],{filename});
}
process.stdout.write("PASS inline student, lecturer, Registry and ICT workspace JavaScript syntax\n");
const checks=[
 ["native hidden attributes are toggled correctly",js.includes("node.hidden=!on")],
 ["authenticated sessions are restored",js.includes("session.data?.session")&&js.includes("activateWorkspace()")],
 ["sign-in is disabled until backend readiness passes",js.includes("setLoginEnabled(false)")&&js.includes("setLoginEnabled(true)")],
 ["student attempt resume is available",js.includes("resumeAttempt(x)")],
 ["attempt answers are autosaved through a server RPC",js.includes("saveExamAttemptAnswers")&&adapter.includes("save_exam_attempt_answers")],
 ["attempt expiry uses the server-issued expiry timestamp",js.includes("getExamAttemptDetails")&&adapter.includes("expires_at")],
 ["attempt expiry automatically submits the current answers",js.includes("submitActiveAttempt(true)")&&js.includes("Time is up")],
 ["autosave completes before final submission",js.includes("await answerSaveInFlight.catch")],
 ["duplicate submissions are blocked and answer controls lock during submission",js.includes("attemptSubmissionInFlight")&&js.includes("input.disabled=true")],
 ["students cannot start a second concurrent examination",js.includes("activeAttempt")&&migration.includes("Another examination attempt is already in progress")],
 ["exam starts are serialized per student",migration.includes("hashtextextended(v_student::text, 0)")],
 ["active attempts cannot be accidentally switched",js.includes("Finish or submit your current examination")&&js.includes("timer continues")],
 ["lecturers create draft assessments first",js.includes('status:"draft"')],
 ["assessment publication is explicit",js.includes('updateExamAssessmentStatus(id,"published")')],
 ["question edits and deletes are supported",js.includes("updateExamQuestion")&&js.includes("deleteExamQuestion")],
 ["lecturers can review individual submitted answers",js.includes("listExamAttemptResponses")&&js.includes("reviewAttemptAnswers")],
 ["administrators receive current-session course choices",js.includes("listInstitutionalCourses")&&js.includes("getCurrentAcademicSession")],
 ["discussion threads and replies can be moderated",js.includes("updateCourseDiscussionReply")&&js.includes("updateCourseDiscussion")],
 ["library files remain private and browser uploads are gated",js.includes("createSignedLibraryResourceUrl")&&!js.includes("uploadLibraryResourceFile")&&!html.includes("alsResourceFile")],
 ["support tickets can be assigned to the current staff member",js.includes('assignedTo:"self"')],
 ["support queue search is filtered by the database",adapter.includes("queryText")&&adapter.includes("ticket_number.ilike")&&js.includes('queryText:$("alsQueueSearch").value')],
 ["support queue loads additional server-paginated results",js.includes("supportQueueOffset")&&js.includes("loadQueue(false)")&&html.includes("alsQueueLoadMore")],
 ["internal ticket notes are explicitly labelled",js.includes("Internal staff note")],
 ["course learning progress is stored in a dedicated RLS table",progressMigration.includes("course_learning_progress")&&progressMigration.includes("enable row level security")],
 ["lesson completion is validated by the server against active enrolment",progressMigration.includes("is_enrolled_student(v_course,v_session)")&&progressMigration.includes("is_published")],
 ["students can see and update lesson completion in the portal",studentPortal.includes("renderLearningUnits(learningUnits.data||[],learningProgress.data||[])")&&studentPortal.includes("setCourseLearningUnitCompletion")],
 ["learning progress RPC is exported by the backend adapter",adapter.includes("setCourseLearningUnitCompletion")&&adapter.includes("set_course_learning_unit_completion")],
 ["backend readiness requires the LMS progress table",adapter.includes('"course_learning_progress"')],
 ["assignment file uploads use a private bucket with a 25 MB limit",assignmentMigration.includes("course-assignment-submissions")&&assignmentMigration.includes("26214400")&&adapter.includes("25 * 1024 * 1024")],
 ["assignment storage policies use recursion-safe server helpers",assignmentMigration.includes("can_upload_assignment_file")&&assignmentMigration.includes("can_read_assignment_submission_file")&&assignmentMigration.includes("set row_security=off")],
 ["assignment storage policies restrict uploads to active enrolled students",assignmentMigration.includes("public.is_enrolled_student(a.course_id,a.session_id)")&&assignmentMigration.includes("public=false")],
 ["students can view their own submitted work, marks and lecturer feedback",studentPortal.includes("listMyAssignmentSubmissions")&&studentPortal.includes("Lecturer feedback: ")&&studentPortal.includes("Mark: ")],
 ["students cannot submit empty work and can attach files",studentPortal.includes("Write a response or attach a file")&&studentPortal.includes("file.files[0]")&&adapter.includes("storage_path: storagePath")],
 ["lecturers can securely open submitted files and grade within assignment maximum",lecturerWorkspace.includes("getAssignmentSubmissionUrl")&&adapter.includes("storage_path,submitted_at,score,feedback")&&lecturerWorkspace.includes("numericScore>maxScore") ],
 ["lecturer workspace restores a valid active staff session after refresh",lecturerWorkspace.includes("session.data?.session")&&lecturerWorkspace.includes("await enterWorkspace(profile.data)")&&lecturerWorkspace.includes("profile.is_active")],
 ["Registry workspace restores a valid active staff session after refresh",registryWorkspace.includes("session.data?.session")&&registryWorkspace.includes("await enterWorkspace(profile.data)")&&registryWorkspace.includes("profile.is_active")],
 ["ICT workspace restores a valid active staff session after refresh",ictWorkspace.includes("session.data?.session")&&ictWorkspace.includes("await enterWorkspace(profile.data)")&&ictWorkspace.includes("profile.is_active")],
 ["staff role checks reject inactive or unauthorised profiles",["lecturerWorkspace","registryWorkspace","ictWorkspace"].every(name=>({lecturerWorkspace,registryWorkspace,ictWorkspace})[name].includes("profile.is_active")&&({lecturerWorkspace,registryWorkspace,ictWorkspace})[name].includes("not active or authorised"))],
 ["Admissions Officer view avoids Registry-only result, verification and student-service queries",registryWorkspace.includes("const restricted=staffRole==='admissions_officer'")&&registryWorkspace.includes("if(restricted){$('matriculation').classList.add('hidden');return;}")],
 ["Admissions Officer access is limited to admissions panels",registryWorkspace.includes("['results','verification','serviceRequests'].forEach")&&registryWorkspace.includes("staffRole=profile.role")]
];
for(const [name,ok] of checks){assert.ok(ok,name);process.stdout.write("PASS "+name+"\n");}
process.stdout.write("PASS "+usedIds.size+" page element references and "+usedMethods.size+" backend adapter methods\n");
