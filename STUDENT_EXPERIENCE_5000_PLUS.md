# Igbajo Polytechnic — 5,000+ Student Experience and Service Reliability Plan

**Purpose:** Improve the complete digital campus journey for applicants, 5,000+ students, lecturers, Registry, Bursary, academic leadership and ICT. This is an implementation and acceptance plan, not a claim that the current deployment has already passed production testing.

## 1. Service promise

Every user should be able to understand where they are in a process, what they must do next, what information or documents are required, whether an action was saved or submitted, who is responsible for the next step, when to expect an update, and how to get help if something fails.

The system must never show a success message for an action that the server has not confirmed. Every important action must have a traceable reference, timestamp, status and responsible role.

## 2. Student-first experience

### A. One personal dashboard
After secure sign-in, each student should see a concise dashboard with identity and programme, current level and academic session; registration status and outstanding actions; fee assessment and independently reconciled payment status; registered courses and timetable; current learning materials and assignments; attendance summary; released results and academic standing; open service requests and their progress; official notices and deadlines.

Only show records belonging to the signed-in student. Do not expose another student's profile, results, fees, submissions or documents through search, URL manipulation or client-side filtering.

### B. A clear “What should I do next?” panel
Prioritise tasks by deadline and dependency: urgent actions with a verified deadline; registration, clearance or document requirements blocking progress; assignments and learning activities; pending service requests; optional guidance and announcements.

Each task should explain why it is needed, the exact next action, the deadline (if confirmed), and what happens after submission. Do not invent deadlines or imply that an unapproved request has been accepted.

### C. Mobile-first and low-bandwidth access
- Design for narrow screens first, then scale to tablets and desktop.
- Keep essential pages light; avoid large decorative media in authenticated workflows.
- Paginate long lists and load only the records needed for the current view.
- Compress uploaded images and provide clear file-size/type guidance.
- Preserve form progress safely; warn before leaving an unsaved form.
- Use retry controls for recoverable network errors and avoid duplicate submissions.
- Make critical notices readable without relying on colour, animation or images.
- Test on lower-cost Android devices and intermittent mobile networks.

### D. Accessible interactions
Target WCAG 2.2 AA: keyboard operation and visible focus; meaningful headings, labels and error summaries; screen-reader status announcements; sufficient colour contrast and scalable text; accessible tables and form instructions; captions/transcripts for learning media where applicable; reduced-motion support; no colour-only status indicators.

## 3. End-to-end journeys

### Applicant
Discover approved programmes → confirm entry route → create account → verify email → complete profile → save application draft → upload required documents → review checklist → submit once → receive a reference and confirmation → track status → respond to a Registry request → view an offer → accept or decline through the approved process.

The official admissions portal remains the authoritative route until the institution approves migration of the application and payment process. Avoid creating duplicate applicant accounts across systems.

### Newly admitted student
Offer confirmed → Registry verifies admission → authorised matriculation → student receives institutional identity and account instructions → first sign-in and password/MFA setup → profile review → fee assessment → payment verification → course registration → timetable and learning access.

Matriculation must be an authorised server-side operation, not a browser-side status change.

### Returning student
Sign in → see current academic standing → resolve outstanding Registry/Bursary requirements → complete eligible course registration → confirm timetable → access course materials → submit assessments → view attendance and released results → request support where necessary.

Block registration only for a clear, policy-backed reason and explain the route to resolution.

### Lecturer
See assigned courses only → view the correct class roster → publish course learning units → create assessments with clear instructions and deadlines → record attendance → mark submissions → review grading totals → submit results → receive a traceable acknowledgement.

Lecturers must not see unrelated courses or edit approved results without the institution's controlled correction workflow.

### Registry
Process queues by status, age and priority → verify applicant evidence → request missing documents → record admission decisions → matriculate approved applicants → manage registration windows and academic records → approve results → handle student continuation requests → manage document approval and issuance.

High-risk actions require role checks, reason capture, audit events and (where defined) dual approval.

### Bursary
Publish approved fee assessments → see payment references awaiting reconciliation → compare references with trusted bank/provider evidence → confirm, reject or request clarification → record the officer and evidence trail → publish the updated student balance.

A student-entered reference is not proof of payment. Never show a payment as settled before authorised reconciliation or a verified provider callback.

### ICT and institutional leadership
Provision staff through a controlled server-side process → enforce least privilege and MFA → monitor system health and audit events → review service performance and exceptions → manage access changes and incident response. Leadership dashboards should use aggregated, permission-appropriate data rather than unrestricted student records.

## 4. Operational design for 5,000+ students

Five thousand registered students is not the same as five thousand simultaneous active users. Capacity must be based on measured peak concurrency, request rate, upload traffic and the most expensive database queries.

Before launch, agree a workload model with the institution. Suggested initial staging scenarios:
- 5,000 student accounts represented in staging test data;
- 500 concurrent active sessions as an initial load-test scenario;
- 1,000 concurrent sessions as a higher-load scenario;
- short bursts during registration/result publication;
- realistic mixes of dashboard reads, course registration, file uploads and assignment submissions.

These are proposed test scenarios, not measured capacity claims. Increase them if institutional usage forecasts require it.

### Architecture requirements
- Keep GitHub Pages as a static front-end host only; do not treat it as the application database or authentication authority.
- Connect an institution-owned production backend with managed PostgreSQL, Auth, private object storage and server-side functions.
- Use Row Level Security and database constraints as the enforcement boundary.
- Add appropriate indexes for student ownership, session, course, status, dates and queue filters.
- Paginate server-side; never download thousands of student rows to filter in the browser.
- Use idempotency keys or equivalent duplicate protection for submissions, payments, matriculation and other critical writes.
- Use background jobs for bulk imports, notifications, document processing and large exports.
- Apply upload limits, file validation, malware scanning where available, private storage and short-lived signed access.
- Configure rate limits, abuse protection, database connection pooling and sensible timeouts.
- Keep service-role credentials and other secrets exclusively in approved server-side secret storage.

### Reliability and recovery
Define service hours and support ownership; configure database backups and test restoration; define recovery point and recovery time objectives with institutional leadership; monitor API errors, slow queries, failed logins, storage failures, queue age and deployment health; provide a clear maintenance notice and read-only/fallback guidance for planned outages; maintain incident ownership, escalation contacts and a documented recovery checklist.

## 5. Security, privacy and institutional controls

Before real student data is loaded:
- approve the lawful purpose, privacy notice, data-retention schedule and data-controller responsibilities;
- verify all staff roles and least-privilege access;
- require MFA for privileged staff;
- test negative access cases, not only successful workflows;
- prevent students from accessing other students' records;
- restrict lecturers to assigned courses and authorised class records;
- separate result entry, approval and publication responsibilities;
- require two distinct authorised officers for official transcript/certificate approval and issuance where policy requires;
- log privileged actions, record changes, export events and failed access attempts;
- define account recovery, staff departure and emergency-access procedures;
- never store passwords, service-role keys or payment-card data in application tables or public source files.

The first Super Administrator must be provisioned through the documented out-of-band secure process. Do not create a public sign-up path that grants staff privileges.

## 6. Service quality targets

These are proposed service-level objectives to approve and measure; they are not current measured results.

| Measure | Proposed target |
|---|---:|
| Successful completion of tested critical user journeys | ≥ 99% |
| Monthly application availability | ≥ 99.5% initially |
| Standard dashboard/API response | p95 under 2 seconds under agreed load |
| Critical write confirmation | p95 under 3 seconds, excluding external provider delays |
| Duplicate critical submissions | 0 accepted duplicates |
| Cross-student data exposure | 0 |
| Privileged access without approved role | 0 |
| Confirmed payment without reconciliation | 0 |
| Official document issued without required approvals | 0 |
| Critical incident acknowledgement | Within 15 minutes during staffed service hours |

Measure task completion separately from academic outcomes. The application can improve access, feedback and administrative reliability; it cannot guarantee that every student passes or achieves a particular grade.

## 7. Testing and launch gates

### Gate 1 — Functional verification
Test every route and role with realistic data: applicant registration, verification, draft, upload, submission and tracking; student sign-in, profile, registration, learning materials, assignments, attendance, results and service requests; lecturer roster, teaching content, assessment, marking, attendance and result submission; Registry review, admission, matriculation, document review, results and student requests; Bursary assessment, reconciliation and correction; ICT provisioning, access removal and audit review.

### Gate 2 — Security verification
Run the complete positive and negative-access matrix in supabase/SECURITY_TEST_MATRIX.md. Confirm database policies and server functions enforce the same restrictions even if a user bypasses the interface.

### Gate 3 — Load and resilience verification
Run controlled tests against staging, not production: baseline, ramp-up, peak and spike tests; database query and connection saturation checks; file-upload and download concurrency; intermittent network and retry behaviour; backup restoration and recovery exercise; failure of email, storage, database and third-party services.

Record test scripts, test data size, concurrency, duration, response percentiles, error rates, bottlenecks and remediation. Do not advertise a capacity figure until the test report supports it.

### Gate 4 — User acceptance
Recruit representative applicants, students, lecturers, Registry, Bursary and ICT users. Observe real tasks on mobile and desktop. Record completion rate, time on task, errors, support requests and accessibility issues. Fix blockers and repeat the tests.

### Gate 5 — Controlled launch
Start with staff and a small pilot cohort; reconcile imported records against approved source registers; train support staff and publish help guidance; expand in measured cohorts; monitor daily during registration and results periods; retain a tested rollback and incident response plan.

## 8. Delivery sequence

**Phase 1 — Foundation:** institution-owned Supabase project, staging/production separation, secrets, migrations, backups, SMTP, MFA, first Super Administrator and approved data governance.

**Phase 2 — Core student journey:** authentication, student identity, programme/session data, admissions handoff, matriculation, course registration, fees and student dashboard.

**Phase 3 — Teaching and academic lifecycle:** learning content, assignments, submissions, attendance, result submission/approval, progression and student service requests.

**Phase 4 — Staff operations:** Registry, Bursary, lecturer, academic records, ICT provisioning, audit and reporting workflows.

**Phase 5 — Scale and assurance:** accessibility remediation, load testing, security testing, recovery exercise, user acceptance and phased rollout.

## 9. Current readiness boundary

The repository currently contains a static GitHub Pages front end, prepared Supabase browser adapter, ordered database migrations, two server-side Edge Function source folders and a security test matrix. The browser backend configuration currently has an empty Supabase URL and empty public anon key. The database migrations have not been applied to an institution-owned production project, and no live institutional student dataset or payment-provider integration is connected.

Therefore the public site can be viewed, but it is not proof of an operational student information system; backend-dependent workflows cannot be treated as live until configuration and staging tests pass; the existing official admissions portal remains authoritative for real applications and payments; and no 5,000-user capacity claim is valid until a measured load test is completed.

## 10. Institution inputs required to complete activation

The institution must provide through secure administrative channels:
1. An institution-owned Supabase project for staging and production.
2. Approval of the data model, privacy notice, retention policy and role matrix.
3. An authorised first Super Administrator and MFA policy.
4. Verified programme, course, academic session, fee and timetable data.
5. A reconciled student/applicant import file with a named institutional data owner.
6. Approved email sender, support contacts and operational escalation process.
7. Payment provider/bank reconciliation requirements, if online payment integration is to be commissioned.

Never send a service-role key, database password or other secret in chat or commit it to GitHub.

---

**Success means:** students can complete the tasks they are entitled to complete, staff can process them accurately, every critical action is traceable, private records stay private, and the institution can demonstrate performance under a measured workload. It does not mean promising a mathematically impossible 100% success rate.
