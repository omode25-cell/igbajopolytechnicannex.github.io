# Digital Campus staging acceptance plan

## Purpose and release rule

This plan verifies the academic journey end to end against an institution-owned **staging** Supabase project. Passing static checks or PostgreSQL migration syntax is not evidence that the live institutional workflows have been proven. Production release requires successful role-based tests below, recorded by the institution's UAT owner.

Never connect test accounts or sample student data to the production database. Never put a Supabase service-role key, database password, or private signing secret in this repository or a browser configuration file.

## Staging prerequisites

1. Create a separate Supabase project owned by Igbajo Polytechnic and label it STAGING.
2. Confirm the project region, backup/restore procedure, Auth email settings, storage limits, and approved data-retention policy.
3. Apply every migration in `supabase/migrations/` in filename order. Stop on the first error; do not skip or manually reorder migrations.
4. Run `tools/test_authenticated_learning_services.sql` in the staging SQL editor after migrations. Record the output and migration version.
5. Configure `assets/js/backend-config.js` with the staging project URL and its public anon key only. Keep the service-role key exclusively in trusted Edge Function secrets.
6. Provision isolated test identities for Student, Lecturer, Admissions Officer, Registrar and ICT Admin. Create a separate Super Admin only through the approved first-admin bootstrap procedure.
7. Use synthetic programmes, courses, sessions, enrolments, applicants and assessment data. Do not import identifiable student records until the institution authorises a controlled migration.
8. Confirm that each test account is active and that each staff account has only its approved role and assigned course scope.

## Role-based end-to-end scenarios

### Student

- Register/sign in, confirm email and recover an account.
- Save an admissions draft, upload required documents and submit only after the checklist is satisfied.
- Confirm the application status and document review outcome.
- After Registry matriculation, sign in and verify the linked matriculation number, programme, level and academic status.
- Open course registration during an active window; register eligible courses and confirm duplicate, closed-window and ineligible-course attempts are rejected.
- View timetable, attendance, published lessons and course resources.
- Mark a lesson complete, refresh/sign in again, and verify progress persists.
- Submit an assignment as text and as an allowed private attachment; verify deadline and file-size restrictions.
- Confirm own submission, grade and lecturer feedback appear after marking; confirm another student's work is inaccessible.
- Start an examination, save answers, resume an interrupted attempt, submit and confirm expiry/duplicate-attempt rules.
- Confirm results remain hidden until Registry approval, then appear in the student record.
- Submit Registry and transcript/verification requests and track their statuses.
- Verify fee assessment and payment references are displayed without treating an unverified payment as settled.

### Lecturer

- Sign in, refresh the page and verify the assigned-course workspace is restored.
- Confirm only assigned courses, sessions and registered students are visible.
- Create, edit, publish and withdraw learning content according to policy.
- Create an assignment, set the due date and maximum score, inspect submissions and retrieve a private attachment through its signed URL.
- Grade within the configured maximum and return meaningful feedback.
- Create an attendance session and record present, absent, late and excused outcomes; edit an existing record and confirm the audit trail.
- Create a draft examination, add/edit questions, publish it, inspect attempts and review responses.
- Submit a course result for Registry moderation; confirm the lecturer cannot approve or release it.
- Confirm lecturer A cannot read or alter lecturer B's course data.

### Admissions Officer and Registry

- Admissions Officer signs in and refreshes the page; only application, document and admissions-requirement panels should be available.
- Create/update the admissions document checklist and confirm applicants see active requirements.
- Review application documents and progress valid applications through permitted state transitions; invalid transitions must be rejected.
- Confirm Admissions Officer cannot access results moderation, student service requests, verification handling or matriculation controls.
- Registrar signs in and refreshes the full Registry workspace.
- Review applications and documents, process verification and student-service requests, and return a result to the lecturer with a required explanation.
- Approve a submitted result and verify that it becomes visible to the correct student only.
- Matriculate an offered applicant using a valid academic session and unique matriculation number; verify that student record creation and role conversion are atomic.
- Confirm Registry cannot grant ICT or Super Admin privileges through the admissions workflow.

### ICT Admin and Super Admin

- ICT Admin signs in and refreshes the workspace; inspect staff accounts and audit events.
- Confirm ICT Admin cannot provision or elevate staff roles.
- Super Admin provisions a verified staff account using the trusted provisioning function.
- Verify role changes are audited, inactive users are denied access, and protected role-overwrite rules prevent privilege escalation.
- Confirm the audit log captures the relevant create/update/review/provisioning events without exposing secrets.

## Negative security tests

- Student A cannot read Student B's profile, enrolments, submissions, attendance, exam attempts, support tickets or academic documents.
- A lecturer cannot read or change unassigned courses, student submissions or results.
- Admissions Officer cannot query Registrar-only data.
- A suspended/inactive profile cannot use a staff workspace or protected backend function.
- Anonymous and unapproved roles cannot read private storage objects or call privileged RPC/Edge Functions.
- A signed storage URL expires and cannot be used as a permanent public link.
- No browser bundle, page source, log or repository file contains a service-role key or database password.

## Evidence and sign-off

For each scenario record: test ID, staging project reference (never credentials), account role, synthetic record IDs, expected outcome, actual outcome, timestamp, tester and evidence link. Capture failures as defects and retest after the fix.

Release gates:
- All migrations apply cleanly in order.
- SQL security assertions pass.
- Student, Lecturer, Admissions Officer, Registrar and ICT Admin journeys pass.
- Negative role-boundary tests pass.
- No unresolved severity-1 or severity-2 defects remain.
- Institution's Registry, ICT and academic leadership approve UAT.
- Only after sign-off should the production project be configured and real data migration be considered.

## Current connection status

The repository's `assets/js/backend-config.js` currently contains blank `supabaseUrl` and `supabaseAnonKey` values. Therefore, the application can be syntax-validated and deployed as a front end, but a connected staging database and live role-based UAT have **not** yet been established. Do not report those tests as passed until the staging project is connected and the scenarios above have been executed.
