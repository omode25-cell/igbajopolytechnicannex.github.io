# Supabase backend — Igbajo Polytechnic

## Ordered migrations
1. `migrations/202612180001_initial_institutional_schema.sql`
2. `migrations/202612180002_academic_workflows.sql`
3. `migrations/202612180003_registration_and_result_safeguards.sql`
4. `migrations/202612180004_scope_lecturer_student_records.sql`
5. `migrations/202612180005_staff_scope_and_assessment_controls.sql`
6. `migrations/202612180006_document_and_verification_ownership.sql`

Apply and test in a staging project first. Have the ICT, Registry and data-protection leads review the policies before production.

## Core capabilities
- Supabase Auth profiles with least-privilege applicant defaults.
- Applicants, applications, student records, programmes, courses and academic sessions.
- Course registration constrained by student status, programme/level eligibility and open registration windows.
- Lecturer-course assignments used to scope lecturer access.
- Timetable, notices, assignments and submissions.
- Result submission and Registry-only approval enforcement.
- Private document storage, verification requests and audit trails.

## Security and operational gates
- Provision staff roles only through a trusted administrator process. Never expose a service-role key in browser code or GitHub.
- Require MFA for privileged staff and configure institutional SMTP, backups, alerts, retention and incident response.
- Test every role with positive and negative access tests. In particular, confirm that students cannot read other students' data, lecturers are limited to assigned courses, and only Registry can approve results.
- Import no real personal data until lawful purpose, privacy notice, retention, data ownership and access controls are approved.
- Payment gateway, historical data import, transcript/certificate production and external NBTE/JAMB verification integrations require separate authorised implementation.
- The web adapter is a browser client. Row Level Security is the enforcement boundary; hiding a screen or button is never a security control.

## Security test matrix

Run the staging-only role and negative-access checks in [SECURITY_TEST_MATRIX.md](SECURITY_TEST_MATRIX.md) before importing any real applicant or student data.
