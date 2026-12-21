# Supabase backend — Igbajo Polytechnic

## Ordered migrations
1. `migrations/202612180001_initial_institutional_schema.sql`
2. `migrations/202612180002_academic_workflows.sql`
3. `migrations/202612180003_registration_and_result_safeguards.sql`
4. `migrations/202612180004_scope_lecturer_student_records.sql`
5. `migrations/202612180005_staff_scope_and_assessment_controls.sql`
6. `migrations/202612180006_document_and_verification_ownership.sql`
7. `migrations/202612180007_finance_attendance_progression_documents.sql`
8. `migrations/202612180008_timetable_conflict_prevention.sql`
9. `migrations/202612180009_student_continuation_requests.sql`
10. `migrations/202612180010_atomic_staff_provisioning.sql`
11. `migrations/202612180011_secure_applicant_matriculation.sql`
12. `migrations/202612180012_registry_document_storage_uploads.sql`
13. `migrations/202612180013_staff_role_overwrite_guard.sql`
14. `migrations/202612180014_application_submission_workflow.sql`
15. `migrations/202612180015_application_status_state_machine.sql`
16. `migrations/202612180016_application_reference_numbers.sql`
17. `migrations/202612190001_course_learning_units.sql`
18. `migrations/202612210001_authenticated_learning_services.sql`

Apply and test in a new institution-owned staging project first. Have ICT, Registry, Bursary and the data-protection lead review all policies before production.

## Core capabilities
- Supabase Auth profiles with least-privilege applicant defaults.
- Applicants, applications, student records, programmes, courses and academic sessions.
- Course registration constrained by student status, programme/level eligibility and open registration windows.
- Lecturer-course assignments and course-scoped class rosters.
- Registry-managed course-registration windows, timetable, notices, assignments, submissions and attendance sessions/records.
- Lecturer result submission and Registry-only result approval.
- Fee assessments, student-submitted payment references and Bursary reconciliation.
- Academic progression history that updates student level/status through a Registry-controlled decision.
- Private document storage and a two-officer transcript/certificate issuance workflow.
- Timetable conflict prevention for course, room and assigned lecturer overlaps; Registry-managed academic notices.
- Student resumption, deferment, reinstatement, withdrawal and clearance requests with Registry-controlled status transitions.
- Atomic conversion of an offered, email-verified applicant into a student record by authorised Registry staff.
- Registry/Super Administrator upload of controlled academic-document drafts into a student's private storage folder; the bucket remains private.
- Staff provisioning cannot overwrite existing student or differently privileged staff accounts.
- Applicants save personal details, attach documents to a draft, and submit only after the active Admissions checklist is satisfied and the programme is accepting applications. Database triggers enforce the application state machine and prevent bypassing the submission step. New drafts receive a unique internal application reference separate from the Registry-assigned matriculation number.
- Lecturer-authored course learning units (lessons, readings, videos and external resources), with published content limited to enrolled students and assigned lecturers.
- Authenticated exam assessments and question banks, private answer keys, server-side attempt creation/submission and enrolled-student course access.
- Course discussions and replies scoped to enrolled students and assigned lecturers.
- Institutional and course-scoped library resource catalogue with publication and visibility controls.
- Student support tickets, ticket numbering, threaded replies, internal staff notes and staff workflow controls.
- Verification requests and audit trails.

## Staff administration

The `functions/provision-staff` Edge Function calls the atomic `provision_staff_role` SQL function. The `functions/matriculate-applicant` Edge Function converts offered applicants into student records using `matriculate_applicant`. Only an active Super Administrator can assign the allowed staff roles; a first Super Administrator must be bootstrapped out-of-band. The service-role key is held only in Supabase function secrets.

## Finance boundary
The Bursary workspace records fee assessments and payment references. It does not initiate transfers, capture card data, call a payment gateway, or independently prove settlement. Bursary staff must reconcile each reference against the institution's bank/provider statement before confirming it. A provider integration requires the institution's merchant account, credentials and approved callback/signature-verification design.

## Security and operational gates
- Provision staff roles through the server-only `functions/provision-staff` Edge Function and atomic `provision_staff_role` SQL function. The first Super Administrator must still be bootstrapped out-of-band. Never expose a service-role key in browser code or GitHub.
- Require MFA for privileged staff and configure institutional SMTP, backups, alerts, retention and incident response.
- Test every role with positive and negative access tests. Confirm students cannot read other students' data, lecturers are limited to assigned courses, and only Registry can approve results or issue official documents.
- Academic document approval and final issuance require two different authorised officers. Certificate issuance is blocked unless the student record is marked graduated.
- Import no real personal data until lawful purpose, privacy notice, retention, data ownership and access controls are approved.
- Payment gateway, historical data import, digital signatures and external NBTE/JAMB verification integrations require separate authorised implementation.
- The web adapter is a browser client. Row Level Security and database triggers are the enforcement boundary; hiding a screen or button is never a security control.

## Security test matrix
Run the staging-only role and negative-access checks in [SECURITY_TEST_MATRIX.md](SECURITY_TEST_MATRIX.md) before importing any real applicant or student data.


## Migration 18 — authenticated learning services
Migration 202612210001_authenticated_learning_services.sql adds secure examination attempts and server-side scoring, shared course discussions, a searchable institutional library, a private institutional-library Storage bucket with signed-read policies (browser uploads remain disabled until a trusted upload service is deployed), and support tickets with staff-only internal notes. It also freezes examination questions after publication, enforces attempt expiry, serialises examination starts per student to prevent simultaneous attempts across courses, and limits the privileged examination RPCs to authenticated users. The browser countdown uses the database-issued expiry and automatically submits at zero; the server remains authoritative.

The CI workflow applies every migration to a disposable PostgreSQL 16 service and runs tools/test_authenticated_learning_services.sql. In addition to schema and policy checks, it creates synthetic student, lecturer and registrar identities to exercise examination start/autosave/resume/scoring, direct answer-key denial, discussion creation/moderation, private library file access, and support ticket workflow/internal-note restrictions. The fixtures are rolled back. This is a repeatable integration test, not a substitute for staging-project acceptance tests with real institutional users.
