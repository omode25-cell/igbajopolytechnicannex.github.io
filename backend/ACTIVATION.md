# Backend activation runbook

The application now has a prepared student portal and staff workspace, a Supabase integration adapter, and three ordered database migrations. It remains safe to browse while the institution's database is not configured.

## Components
- `supabase/migrations/202612180001_initial_institutional_schema.sql`: identity profiles, applicant applications, student records, programmes, courses, sessions, enrolments, results, document metadata, verification requests, audit logs and private document bucket.
- `supabase/migrations/202612180002_academic_workflows.sql`: lecturer-course assignments, registration windows, timetable, notices, assignments, submissions and course-scoped lecturer access.
- `supabase/migrations/202612180003_registration_and_result_safeguards.sql`: eligibility-scoped course registration and Registry-only result approval safeguards.\n- `supabase/migrations/202612180004_scope_lecturer_student_records.sql`: restrict lecturer student-record visibility to assigned classes.\n- `supabase/migrations/202612180005_staff_scope_and_assessment_controls.sql`: class-list profile access, notice audience controls and assessment score limits.
- `assets/js/backend-ready.js`: Supabase client, authentication, applicant draft/document operations and student academic operations.
- `student-portal.html`: applicant account creation, sign-in, student dashboard, registration, assignments, approved results, timetable and verification request interface.
- `staff-workspace.html`: staff authentication entry point and operational module directory.
- `backend-status.html`: connection/readiness diagnostics.

## Activation sequence
1. Create an institution-owned Supabase project. Confirm data location, privacy, retention and processor agreements with the Polytechnic.
2. Have ICT, Registry and the data-protection lead review all three SQL migrations in order. Apply them to a staging project first.
3. Configure Auth email confirmation, institutional SMTP, MFA for privileged accounts, backups, monitoring and incident alerts.
4. Provision a first super-administrator through a trusted server-side process. Never expose the service-role key in the browser, GitHub, or this repository.
5. Populate programmes, academic sessions, courses, registration windows, lecturer assignments and student records from verified institutional sources.
6. Configure `assets/js/backend-config.js` with only the approved Supabase project URL and public anon/publishable key. The anon key is intended for browser use only because RLS enforces access.
7. Test with separate applicant, student, lecturer, admissions, registrar, bursary and ICT accounts. Confirm negative tests: one student cannot see another student's records; a lecturer cannot access an unassigned course; lecturers cannot approve results; students cannot register outside open windows.
8. Only after approval, connect the existing admissions records, payment provider and external verification workflows using documented institutional integrations.

## Student adapter operations
- `readiness()`, `signUp()`, `signIn()`, `signOut()`, `getSession()`
- `createApplicationDraft()`, `listMyApplications()`, `uploadMyDocument()`
- `getMyStudentRecord()`, `listMyEnrollments()`, `listOpenRegistrationWindows()`, `listActiveCourses()`, `registerCourse()`
- `listMyTimetable()`, `listMyAssignments()`, `submitAssignment()`, `listMyResults()`
- `requestVerification()`, `listMyVerificationRequests()`

## Still requiring institutional or provider access
- Import and reconciliation of official applicant, student, programme, course and historical result data.
- Role provisioning and verification of staff identities.
- Existing admissions portal integration and payment gateway onboarding.
- Lecturer class-list, grade submission and moderation screens; Registry case-management and bulk import/export screens.
- Transcript/certificate templates, authorised digital signatures and controlled issuance.
- NBTE/JAMB/other national-body API credentials or approved manual submission protocol.
- Privacy notice, retention schedule, data-subject request process, backup restoration tests, penetration testing and operational sign-off.

## Safety boundary
No live institution database is connected in this repository yet. Do not enter real student data or use the system for official decisions until institutional approval, configuration, policy tests and operational acceptance are complete. An internal verification request is only a request for Registry review; it is not proof that a national body has verified or certified a record.
