# Backend activation runbook

The application now has applicant and student self-service, lecturer and Registry workspaces, a Bursary workspace, an academic-records workspace, a Supabase adapter and seventeen ordered database migrations. It remains safe to browse while the institution's database is not configured.

## Components
- Migrations 001–006: identity, admissions, student records, academic workflows, scoped access, private documents and verification ownership.
- `supabase/migrations/202612180007_finance_attendance_progression_documents.sql`: fee assessments, pending payment references, Bursary verification, attendance, progression history and two-officer academic document issuance.
- `supabase/migrations/202612180008_timetable_conflict_prevention.sql`: prevent overlapping course, room and assigned lecturer bookings.
- `supabase/migrations/202612180009_student_continuation_requests.sql`: authenticated student resumption/deferment/reinstatement requests and Registry-controlled academic status changes.
- `supabase/migrations/202612180010_atomic_staff_provisioning.sql`: atomic staff-role provisioning restricted to the Supabase service role.
- `supabase/migrations/202612180011_secure_applicant_matriculation.sql`: offered-applicant conversion, applicant-to-student role transition and atomic student-record creation.
- `supabase/migrations/202612180012_registry_document_storage_uploads.sql`: allows authorised Registry staff to upload controlled academic-document drafts into the student's private storage folder without making the bucket public.
- `supabase/migrations/202612180013_staff_role_overwrite_guard.sql`: prevents staff onboarding from converting existing student accounts or overwriting a different privileged staff role.
- `supabase/migrations/202612180014_application_submission_workflow.sql`: adds Registry-configured document checklists, applicant personal details and a server-validated application submission action.
- `supabase/migrations/202612180015_application_status_state_machine.sql`: enforces applicant submission and controlled Admissions/Registry status transitions at the database boundary.
- `supabase/migrations/202612180016_application_reference_numbers.sql`: generates unique internal application tracking references; these are not student matriculation numbers.
- `supabase/migrations/202612190001_course_learning_units.sql`: lecturer-authored course lessons and resources, with published-content visibility restricted to enrolled students and assigned lecturers.
- `assets/js/backend-ready.js`: authentication, applicant/student services, lecturer operations, Registry review, finance, attendance, progression and document-issuance operations.
- `student-portal.html`: applicant drafts, private document uploads, registration, assignments, approved results, timetable, attendance, verification requests, issued academic documents and academic continuation requests.
- `lecturer-workspace.html`: assigned courses, rosters, assignment publication, marking, result submission and attendance capture.
- `registry-workspace.html`: application/document review, result moderation, verification tracking and student continuation request review.
- `bursary-workspace.html`: fee assessment, student payment-reference submission and Bursary reconciliation.
- `academic-records-workspace.html`: Registry progression decisions and two-officer transcript/certificate issuance.
- `academic-operations.html`: Registry timetable scheduling and audience-targeted notices.
- `ict-admin.html`: account directory, audit log review and Super Administrator staff provisioning.
- `data-import/` and `tools/validate_imports.py`: empty CSV templates and offline cross-file validation before a separately authorised server-side import.
- `backend-status.html`: guided connection wizard for the approved project URL/public anon key, live connectivity/schema probes and safe public configuration preview. Test connection is browser-session-only until the approved public config is committed to the site.
- `supabase/functions/provision-staff/`: server-side staff provisioning function; service-role secrets stay in Supabase.
- `supabase/functions/matriculate-applicant/`: Registry-only applicant-to-student conversion.\n- `supabase/functions/institutional-bridge/`: ICT-only read-only connector for approved mother-site and admissions e-portal API endpoints. Its endpoint maps and upstream tokens are configured only as Supabase Edge Function secrets.

## Guided connection and activation sequence

1. Open the published `/backend-status.html` page. Enter the institution-owned Supabase project URL and public anon/publishable key, then select **Test connection**. The page checks the URL/key format, rejects known secret/service-role formats, loads the Supabase SDK, verifies the session endpoint and probes the required tables.
2. A successful test in that browser is not yet a site-wide deployment. Provide the approved public URL and public key through the institution's approved handover channel so the development workflow can update `assets/js/backend-config.js`, validate and redeploy the public site. The public anon/publishable key is designed for browser exposure when RLS is correctly configured.
3. Continue with the institutional activation sequence below. The service-role key and database password must never be pasted into the browser form, GitHub, or chat.

## Activation sequence
1. Create an institution-owned Supabase project. Confirm the organisation's data-residency, privacy, retention, backup and processor requirements with the Polytechnic before entering personal data.
2. Have ICT, Registry, Bursary and the data-protection lead review all seventeen SQL migrations in `supabase/migrations/` in filename order. Apply them to a staging project first; the repository CI validates the migrations against PostgreSQL but does not deploy them to the institution's Supabase project.
3. Configure Auth email confirmation, institutional SMTP, MFA for privileged accounts, backups, monitoring and incident alerts.
4. Provision the first Super Administrator through a controlled, audited out-of-band process. Then deploy both `supabase/functions/provision-staff` and `supabase/functions/matriculate-applicant`; set `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` and `ALLOWED_ORIGIN` as Supabase Edge Function secrets. Use `provision_staff_role` for subsequent staff role changes. Never expose the service-role key in the browser, GitHub, this repository, or chat.
5. Populate verified programmes, academic sessions, courses, registration windows, lecturer assignments and student records. The current CSV utility performs offline preflight validation only; it is not a database importer. Student rows must map to existing, verified Supabase Auth accounts by `auth_user_id`, reconciled against the institutional email/account register. Import fee schedules only after Finance approval.
6. Configure `assets/js/backend-config.js` with only the approved Supabase project URL and public anon/publishable key. The anon key is intended for browser use only because RLS enforces access. Do not add a database password, personal access token or service-role key to this file.
7. Test with separate applicant, student, lecturer, admissions, registrar, bursary and ICT accounts. Test cross-student access, lecturer course boundaries, Registry result/document controls, and payment reconciliation using synthetic records.
8. Configure an approved payment provider separately if automated payment confirmation is required. Never mark a payment confirmed from a student-submitted reference alone.
9. Only after approval, connect the existing admissions records and national-body verification workflows using documented institutional integrations.

## Mother-site and e-portal API integration\nSee `INSTITUTIONAL_API_INTEGRATION.md` and `supabase/functions/institutional-bridge/README.md`. The bridge requires separate approved endpoint maps and credentials for each system. Deploy it only after the Digital Campus Supabase project is institution-owned and configured. It supports status checks and allowlisted JSON GET reads; write operations are disabled.\n\n## Current adapter operations
- Auth: `readiness()`, `signUp()`, `signIn()`, `signOut()`, `getSession()`, `getMyProfile()`, `createStudentServiceRequest()`, `listStudentServiceRequests()`, `updateStudentServiceRequest()`.
- Applicants: `createApplicationDraft()`, `listMyApplications()`, `listPublicProgrammes()`, `uploadMyDocument()`, `listMyDocuments()`.
- Students: `getMyStudentRecord()`, `listMyEnrollments()`, `listOpenRegistrationWindows()`, `listActiveCourses()`, `registerCourse()`, `listMyTimetable()`, `listMyAttendance()`, `listMyAssignments()`, `submitAssignment()`, `listMyResults()`, `requestVerification()`, `listAcademicDocumentIssues()`.
- Lecturers: `listMyAssignedCourses()`, `listCourseRoster()`, `createCourseAssignment()`, `listCourseAssignments()`, `listCourseSubmissions()`, `gradeAssignmentSubmission()`, `submitCourseResult()`, `createAttendanceSession()`, `saveAttendance()`.
- Registry: `listApplicationsForReview()`, `matriculateApplicant()`, `updateApplicationStatus()`, `listDocumentsForReview()`, `reviewDocument()`, `listResultsForModeration()`, `approveResult()`, `returnResult()`, `recordAcademicProgression()`, `uploadAcademicIssueFile()`, `updateAcademicDocumentIssue()`.
- Bursary: `listFeeAssessments()`, `createFeeAssessment()`, `createPaymentReference()`, `listPaymentRecords()`, `updatePaymentRecord()`.

## Project handover information required before connection
Supply these through an institution-approved secure channel, not a public Git commit:
- The approved Supabase project URL (or project reference) and confirmation that the project is owned/controlled by the Polytechnic.
- The public anon/publishable key, which is designed for browser use and will be placed in `assets/js/backend-config.js` only after approval.
- Confirmation that a staging project is available and the named ICT administrator can apply migrations and deploy Edge Functions.
- The approved, encrypted export files for the import templates, plus the Registry/Bursary data owner and written approval for each dataset.

The service-role key is not needed in the website configuration and should not be sent in chat. The institution's Supabase administrator must enter it directly into Supabase Edge Function secrets. Do not send passwords, private keys, student records or unredacted exports through this conversation.

## Still requiring institutional or provider access
- Institution-owned Supabase project, verified staff identities, role provisioning and production data import.
- Existing admissions portal integration and reconciliation of applicant records.
- Merchant account/payment provider credentials and verified server-side payment callbacks for automated payment confirmation.
- Approved fee schedules, bank reconciliation procedures, refunds/reversals policy and Finance sign-off.
- Transcript/certificate templates, digital signatures, secure document-number policy and Registry authorisation.
- NBTE/JAMB/other national-body API credentials or approved manual submission protocol.
- Privacy notice, retention schedule, data-subject request process, backup restoration tests, penetration testing and operational sign-off.
- Full timetable administration, attendance policy, finance exports/reports, notifications and bulk data-import tooling.

## Safety boundary
No live institution database is connected in this repository yet. Do not enter real student data or use the system for official decisions until institutional approval, configuration, policy tests and operational acceptance are complete. A submitted payment reference is not proof of settlement. An internal verification request is not proof that a national body has verified or certified a record.


## Authenticated learning services (migration 18)
The migration `202612210001_authenticated_learning_services.sql` adds exam assessments/questions/attempts/responses, course discussions/replies, library resources, and student support tickets/messages. It adds RLS policies scoped to enrolled students, assigned lecturers and authorised support roles. Exam question answer keys are not exposed by table SELECT; students use the `start_exam_attempt`, `get_exam_attempt_questions`, `save_exam_attempt_answers` and `submit_exam_attempt` RPCs. Answer autosave and resume are supported; browser countdown uses the attempt expiry returned by the database, and the client automatically submits when the timer reaches zero. The database owns expiry and scoring and serialises starts per student so only one unexpired attempt can be active at a time. Question sets can only be edited while an assessment is a draft and are frozen on publication. The migration also creates a private `institutional-library` storage bucket and signed-read access policies. Direct browser INSERTs to this bucket are intentionally disabled until ICT deploys a trusted upload Edge Function or equivalent server-side service; library managers can currently submit and publish HTTPS resource links. The browser adapter exposes student assessment/history, attempt start/resume, secure answer autosave/submission; lecturer draft assessment creation, question add/edit/delete, publication and per-question results review; course discussion threads/replies/moderation; searchable paginated library resources, HTTPS link publication and signed reads for service-provisioned private files; and student support ticket tracking, staff assignment, status changes, public replies and staff-only notes. These methods require the approved Supabase project and authenticated roles. Apply and test migration 18 in staging; do not run it against production without institutional approval.
