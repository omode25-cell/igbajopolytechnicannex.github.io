# Backend activation runbook

This repo is prepared for a configuration-led activation. The public website remains usable while the institutional backend is not configured.

## Files
- `supabase/migrations/202612180001_initial_institutional_schema.sql`: schema, RLS, private storage bucket and auth profile bootstrap.
- `assets/js/backend-config.example.js`: safe configuration template.
- `assets/js/backend-ready.js`: Supabase client bootstrap and starter applicant operations.
- `backend-status.html`: live readiness diagnostics.
- `.env.example`: environment variable names; values are intentionally blank.

## One-time activation
1. Create a Supabase project under institutional ownership and set its region/data residency according to the Polytechnic's approved requirements.
2. Review the migration with the Registrar, ICT lead and data-protection lead. Apply it to the approved project.
3. Copy `assets/js/backend-config.example.js` to `assets/js/backend-config.js`, then fill in only the project URL and anon/publishable key. Commit this public configuration file only after approval. The anon key is designed for browser use with RLS; it is not a secret.
4. Enable email confirmation, configure institutional SMTP, require MFA for privileged staff, configure backups and alerts.
5. Provision staff roles using a trusted administrator process. Never expose service-role credentials or permit self-service role assignment.
6. Add the approved course/programme/session catalogue and run the role-based access tests.
7. Test applicant sign-up, email confirmation, sign-in, draft application, private document upload, review, student conversion, enrolment and approved-result visibility.
8. Configure authorised NBTE/JAMB/other external-body handoffs only after written access and API/protocol details are supplied.

## Current adapter functions
- `IgbajoBackend.readiness()`
- `IgbajoBackend.signUp({email,password,fullName})`
- `IgbajoBackend.signIn({email,password})`
- `IgbajoBackend.signOut()`
- `IgbajoBackend.getSession()`
- `IgbajoBackend.createApplicationDraft({entryType,programmeId,intake})`
- `IgbajoBackend.listMyApplications()`
- `IgbajoBackend.uploadMyDocument({file,documentType,applicationId})`

## Important limitations and launch gates
- No real Supabase project is currently connected; the readiness page reports this explicitly.
- The adapter is an integration layer, not a complete admissions/SIS/LMS user interface.
- The database migration must be reviewed and security-tested before real records are imported. Confirm all RLS policies with separate test identities; add stricter field-level update controls and staff scope rules before production.
- Payment processing, grade moderation, transcript/certificate generation, notifications, timetable, attendance and external-body API integration remain separate implementation tasks.
- Do not use real applicant or student data until institutional approvals, privacy notices, retention, incident response and backup restoration are signed off.
