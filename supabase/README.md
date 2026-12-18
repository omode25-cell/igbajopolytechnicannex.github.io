# Supabase backend foundation — Igbajo Polytechnic

This folder contains the first database migration for a secure institutional backend.

## Architecture
- Supabase Auth: identity and sign-in (email confirmation/MFA should be enabled before launch).
- Supabase PostgreSQL: applicants, students, programmes, courses, sessions, enrolments, results, documents and verification requests.
- Row Level Security: owner-scoped applicant/student access and staff role policies.
- Supabase Storage: private bucket for applicant/student documents.
- Audit log: records sensitive application, student-record, result and verification changes.

## Apply
1. Create a Supabase project owned by/approved for Igbajo Polytechnic.
2. Review this migration with the institution's ICT, registry and data-protection leads.
3. Apply `migrations/202612180001_initial_institutional_schema.sql` using the Supabase CLI or SQL editor.
4. Enable email confirmation and MFA for privileged staff. Configure SMTP, backups, retention and alerts.
5. Provision the first super-admin out-of-band using a trusted server-side process. Never let a user choose or update their own role.
6. Add programme/session/course data only from verified institutional records.
7. Run policy tests using separate applicant, student, lecturer, admissions, registrar and administrator accounts.

## Required environment variables
Use server-side secrets only. Never commit a Supabase service-role key.
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY` (safe for browser when RLS is correctly enabled)
- `SUPABASE_SERVICE_ROLE_KEY` (server/Edge Function secret only; never expose to browser)

## Important production gates
- This migration is a foundation, not a completed production SIS/LMS.
- The institution must approve data ownership, lawful processing, retention, access roles and migration of existing records.
- National verification/certification must use authorised NBTE/JAMB/other-body channels. No external API is assumed or fabricated here.
- Payment gateway, email/SMS, transcript generation, grade approval workflows, import validation and incident response need separate implementation and testing.
- Review policies before importing real personal data. The initial policies are intentionally conservative but still require an institutional security review and automated tests.
