# Igbajo Polytechnic Digital Campus — User Handbook

**Purpose:** A practical guide to the current Digital Campus application and its intended institutional workflows.

> **Operational status:** The public website and browser interfaces are deployed separately from the live institutional database. Supabase project configuration, migrations, Edge Functions, first administrator provisioning and acceptance testing are still required before live student records and cross-user workflows can operate. The Learning Hub preview stores practice activity, discussion drafts, saved resources and support drafts in the current browser only.

## 1. Getting started

Open the institutional website and choose the appropriate route:
- **Applicant:** Admissions and the Student Portal.
- **Student:** Student Portal and Learning Hub.
- **Lecturer:** Lecturer Workspace.
- **Registry:** Registry Workspace and Academic Records.
- **Bursary:** Bursary Workspace.
- **ICT administrator:** ICT Admin and Backend Connection Centre.

Use an institution-approved account for staff and enrolled students. Do not share passwords or use another person's account. The institution's official admissions portal remains authoritative until a formal migration is approved.

## 2. Applicant journey

1. Read the programme and admissions guidance.
2. Create an applicant account using an email address you control.
3. Confirm the email if authentication requires it.
4. Complete personal details and choose an entry route, programme and intake.
5. Save an application draft.
6. Upload only the requested supporting documents in accepted formats.
7. Review the application status and respond to Registry requests.
8. An authorised Registry officer checks the application and makes the institutional admission decision.
9. Matriculation is an authorised institutional process; a browser account or saved draft is not an admission offer.

## 3. Student journey

1. Sign in with the institution-issued account.
2. Review the linked student record and matriculation details.
3. Check registration windows and register eligible courses.
4. Review course enrolments, timetable, published learning materials and assignments.
5. Submit one written response and/or one private attachment (PDF, Office document, text, JPEG or PNG) before the lecturer's deadline. The upload is limited to 25 MB; the server checks course enrolment and the due date.
6. Return to the Student Portal to see the submission time, mark and lecturer feedback when marking is complete. You can securely reopen your submitted attachment.
7. Check attendance records and request corrections through the appropriate process.
8. View results only after the institutional approval workflow is complete.
9. Submit Registry requests for deferment, resumption, reinstatement, withdrawal, clearance or programme changes.
10. Request transcripts, certificates or verification through the official student service workflow.
11. Track fee assessments and payment references; payment evidence must be reconciled by Bursary. The website does not itself confirm bank settlement.

## 4. Learning Hub

### Practice and quizzes
Choose a sample topic, select a time limit, answer each question and submit. The review shows the correct answers and explanations. These are practice questions only. They are not official examinations, do not affect grades and are stored only in the browser that created them.

### Authenticated LMS
Use **Learning Services** for institution-backed course assessments, examination attempts, course discussions, the institutional library and support tickets. Students can start or resume an authorised examination, save answers, see the server-controlled expiry time, submit and review permitted history. Lecturers can create draft assessments, manage questions, publish examinations and review submitted work for their assigned courses. Students can mark published learning units complete; completion is recorded against their authenticated student record and checked against current course enrolment by the database. Only approved results appear in the student results view.

Course learning materials, assignments, attendance, timetable and approved results are also available in the authenticated Student Portal and Lecturer Workspace. Practice Hub activity remains local and must never be mistaken for official academic records.

### Digital library
Search and filter the starter resource catalogue. Links open external learning-resource websites. Save a resource to the current browser's local list. Lecturers and the Library should approve institutional reading lists before they are presented as prescribed course materials.

### Course discussions
Prepare a course discussion draft with a title and contribution. Drafts remain on the current device; they are not visible to other students. Live forums need authenticated accounts, course membership, moderation and database policies.

### Student support
Prepare a support request draft and review or delete it locally. Until the backend is activated, this is not an official ticket and no staff member receives it. For urgent safety matters, contact the appropriate campus authority directly.

## 5. Lecturer journey

1. Sign in using an authorised staff account.
2. Review assigned courses and sessions.
3. Open the course roster and confirm the correct class.
4. Publish course learning materials with clear titles, summaries, resource links and ordering.
5. Create assignments with instructions, due dates and maximum scores.
6. Review student submissions and provide marks and feedback.
7. Record attendance for the correct class session.
8. Submit results for Registry approval. A lecturer submission is not automatically an approved result.

## 6. Registry journey

1. Review applicant submissions and supporting documents.
2. Verify required information and request corrections where appropriate.
3. Record admission decisions through approved workflows.
4. Verify matriculation and student-record creation.
5. Manage academic status, programme and progression requests.
6. Review and approve academic results according to institutional policy.
7. Process transcript, certificate and external verification requests.
8. Ensure official documents follow the required approval and audit process.

## 7. Bursary journey

1. Review approved fee schedules and student fee assessments.
2. Match submitted payment evidence to authoritative bank/provider records.
3. Reconcile discrepancies and maintain an audit trail.
4. Update payment status only after verification.
5. Escalate reversals, duplicate references and disputed transactions.
6. Do not collect or store card PINs, passwords or full card details in the portal.

## 8. ICT and system administration

1. Confirm the institution owns and controls the Supabase project.
2. Configure only the public anon/publishable key in the browser.
3. Apply all ordered database migrations to the approved project.
4. Deploy and configure Edge Functions using server-side secrets.
5. Provision the first Super Admin through a secure, audited process.
6. Verify Row Level Security and role scopes with positive and negative tests.
7. Configure private storage, backups, monitoring and incident response.
8. Run user acceptance and load tests before opening the system to the whole institution.

**Never put a Supabase service-role key, database password, provider secret, student export or other confidential credential in public JavaScript, a public repository, the browser connection wizard or a chat message.**

## 9. Privacy, security and good practice

- Use strong, unique passwords and sign out on shared devices.
- Do not share OTPs, reset links or credentials.
- Upload only documents requested for the relevant workflow.
- Do not enter sensitive personal data into preview/demo modules.
- Report suspicious activity, incorrect records and suspected data exposure promptly.
- Use official institutional channels for urgent or legally significant requests.

## 10. Current limitations and activation gates

The deployed site is a front-end application with backend integration prepared. Until an institution-owned Supabase project is connected and tested:
- User accounts and records are not institution-wide.
- Learning Hub preview activity is local to the browser.
- Forum posts and support drafts are not shared with staff or students.
- Practice assessments are not official examinations.
- Payment references are not proof of settlement.
- Production security, concurrency and availability have not been demonstrated.

Production launch requires database migration, Edge Function deployment, administrator provisioning, reference-data loading, RLS/security testing, browser/device acceptance testing, load/resilience testing, backup verification and institutional sign-off.

## 11. Help and escalation

Use the Student Services route for guidance and the appropriate staff workspace for authorised institutional work. Contact ICT through the institution's approved support channel for login, access or platform faults. Contact Registry for official student-record matters and Bursary for payment reconciliation.
