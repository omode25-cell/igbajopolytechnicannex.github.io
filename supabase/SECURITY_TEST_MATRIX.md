# Security test matrix — staging only

Run these tests only in an institution-owned staging Supabase project using synthetic accounts and records. Never use real student data for initial permission testing.

## Test identities
Create separate test users and provision their roles through the trusted administrator process:
- Applicant A and Applicant B
- Student A and Student B
- Lecturer A and Lecturer B
- Admissions Officer
- Registrar
- Bursar
- ICT Administrator / Super Administrator

Create synthetic student records for Student A and Student B, two programmes, two sessions, and courses assigned separately to Lecturer A and Lecturer B.

## Required positive tests

| Identity | Expected access |
|---|---|
| Applicant A | Own profile, own draft applications, own applicant details and own uploaded documents |
| Student A | Own student record, own enrolments, own timetable, published assignments, approved results and own verification requests |
| Lecturer A | Assigned course, enrolled class roster, assignments and submissions for assigned courses; submit marks/results |
| Admissions Officer | Application queue, applicant details and document review |
| Registrar | Institutional student records, course/session setup, registration windows, result moderation and verification request handling |
| Bursar | No broader academic record access is granted by the initial role policy; finance-specific scope must be implemented before bursary use |
| ICT / Super Admin | Approved administrative and audit functions according to institutional policy |

## Required negative tests

1. Applicant A cannot read, edit or upload against Applicant B's application or student record. An applicant cannot submit another applicant's draft or submit without complete personal details, the active programme and every configured required document.
2. Student A cannot read Student B's profile, record, documents, enrolments, results or verification requests.
3. Student A cannot register a course outside an open registration window, for a different programme/level, or when their academic status is not active. Only Registrar/Super Administrator can create, edit or close registration windows.
4. Lecturer A cannot read Lecturer B's assigned courses, class roster, submissions or results.
5. Lecturer A cannot change a result to the approved state; only Registrar or Super Admin may approve.
6. A lecturer cannot modify a result after it has been approved.
7. Assignment scores cannot exceed the assignment's configured maximum.
8. An applicant cannot create document metadata linked to another applicant's application or another student's record.
9. A student cannot create a verification request for another student's record.
10. No user can grant themselves a staff role or reactivate their own account. Staff provisioning must reject a target who already has a student role or a different staff role; a separate, approved role-change process is required.
11. Anonymous users can read only published public programmes and notices intended for everyone; no private student data or documents.
12. Storage objects remain private; a user cannot guess another user's storage path and retrieve the file.


## Additional finance, attendance and document-control tests

13. Student A can read only Student A fee assessments and payment references.
14. Student A can submit a pending payment reference only for Student A's fee assessment; Student A cannot set a payment status to confirmed or rejected.
15. Bursar can confirm a payment only after independent reconciliation; confirmed payments cannot exceed the fee assessment amount.
16. Bursar cannot alter a submitted payment's identity, reference or amount; a correction must be handled as a controlled separate record.
17. Lecturer A can create attendance sessions only for assigned courses and record attendance only for registered students in that class.
18. Student A can read Student A attendance only; Student A cannot insert or alter attendance.
19. Only Registry can record progression decisions; decisions update the student's current academic status/level and create an audit event.
20. Student A can read only issued academic documents belonging to Student A.
21. A certificate cannot be issued unless Registry has recorded the student as graduated.
22. An academic document cannot be issued unless it has first been approved by a different authorised officer.
23. Registry document PDFs remain in the private bucket; unauthorised users cannot access signed URLs or another student's folder.
30. Applicants cannot submit a draft when Admissions has not configured an active required-document checklist for that entry route; an applicant can submit only their own complete draft.
31. New applications receive unique system-generated application references; these references are not student matriculation numbers. ND/HND entry routes must match the selected programme award level.
32. An applicant cannot directly change application status; the submit RPC must validate details and required documents. Admissions cannot issue an offer directly from the submitted state; the application must first enter review. Terminal statuses cannot be reopened through the ordinary workflow.
33. An applicant with an unconfirmed email cannot submit an application, even if all other fields and documents are complete.

24. Registry can upload a draft PDF only into the private folder of an existing student record; a student cannot upload into another student's folder; anonymous users cannot upload or read any object.

27. Student A can submit a resumption request only for Student A; Student A cannot alter its review status.
28. Only Registry can approve resumption/deferment/reinstatement/withdrawal requests, and approval changes academic status only when the current status is eligible.
29. A student cannot change the request owner, request type or another student's service request.

## Launch acceptance evidence
For each test, record the account role, action attempted, expected result, actual result, timestamp and reviewer. Require all negative tests to pass before loading production records. Also test backup restoration, account recovery, MFA, email delivery, audit logging and incident response.

## Known not-yet-built areas
Automated payment-gateway callbacks, bank settlement feeds, refunds/reversals, bulk data import, full timetable administration, official ePortal integration and national-body API integration still require additional scoped implementation and institutional sign-off.


## LMS learning-progress controls

35. Student A can mark a published learning unit complete only when actively enrolled in its course and session.
36. Student A cannot mark an unpublished unit, a unit from another student's course, or a unit from a course where their enrolment is not registered.
37. Student A cannot insert, update or delete another student's progress row directly; completion changes must pass through the authenticated server function.
38. Lecturer A can inspect progress only for assigned course/session scope; Student B cannot read Student A's progress.
39. Progress rows are removed when their learning unit or student record is deleted, and changes are included in the audit trail.

## Additional LMS release checks

- Verify lesson completion persists after sign-out and a new browser session.
- Verify a student with withdrawn/suspended status cannot mark lessons complete.
- Verify lecturer course scope, exam question confidentiality, submission ownership and result approval separation.
- Verify the LMS behaves correctly on mobile, keyboard-only navigation and slow connections.
- Confirm whether the institution requires file-based assignment submissions, plagiarism review, rubrics, grade moderation, certificates of completion or SCORM/xAPI content before production acceptance. These must not be represented as live unless implemented and tested.


## Assignment submission acceptance controls

40. A student can submit one written response and/or one private attachment only for a published assignment in a currently registered course and before its deadline.
41. Assignment uploads accept only the configured document/image formats and remain in a non-public bucket with a 25 MB per-file limit.
42. A student cannot upload into another user's folder, another assignment's folder, or an assignment for which they are not actively enrolled.
43. Students can read only their own submitted response, attachment, mark and lecturer feedback; assigned lecturers can read submissions only for their assigned course/session.
44. A lecturer cannot award a score below zero or above the assignment's configured maximum.
45. An unlinked upload created during a failed submission transaction can be removed by its owner; an attachment already linked to a submission cannot be deleted through the student upload policy.
46. Verify the student can retrieve the submitted file through a short-lived signed URL and that the URL cannot be used after expiry.
