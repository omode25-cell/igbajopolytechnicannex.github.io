# Secure applicant matriculation

This Edge Function converts an applicant with an official **offered** application into a student record.

## Secrets
Configure the same Supabase function secrets used by `provision-staff`:
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `SUPABASE_SERVICE_ROLE_KEY`
- `ALLOWED_ORIGIN` (exact website origin)

## Deploy
```sh
supabase functions deploy matriculate-applicant
```

## Registry workflow
1. Admissions staff must first complete the institution's official admission decision and set the application status to `offered`.
2. Confirm the applicant has an Auth account and verified email.
3. Registry supplies the applicant Auth UUID, offered application UUID, unique matriculation number, existing academic session name and current level.
4. The function verifies the signed-in caller is an active Registrar or Super Administrator.
5. The service-role-only SQL function rechecks the role, verifies the offered application/session/email, changes the applicant profile role to `student`, creates the student record and writes an audit event in one transaction.

The function cannot create a student from an unoffered application, change an existing student, or assign a role through a public browser call. The service-role key remains in Supabase secrets only.
