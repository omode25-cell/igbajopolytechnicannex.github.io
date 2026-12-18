# Secure staff-role provisioning function

This Edge Function is the prepared server-side route for assigning institutional staff roles after the Polytechnic has connected its own Supabase project.

## Required function secrets
Set these in the Supabase project function secrets, not in this repository or browser code:
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `SUPABASE_SERVICE_ROLE_KEY`
- `ALLOWED_ORIGIN` — exact production website origin, for example `https://omode25-cell.github.io` or the institution's approved custom-domain origin.

## Deployment
Deploy with the Supabase CLI from the repository root:

```sh
supabase functions deploy provision-staff
supabase secrets set --env-file .env.functions
```

Keep `.env.functions` outside Git and never commit it. Use a secret manager or the Supabase dashboard in production.

## Bootstrap and use
1. The project owner creates the first Super Administrator through a controlled, audited, out-of-band process after identity verification. This endpoint deliberately cannot create or assign another Super Administrator.
2. The target staff member first obtains an Auth account through the institution's approved invitation/onboarding process and confirms their email.
3. An active Super Administrator calls the function with a valid staff session and JSON body containing the existing `user_id` and an allowed role: `lecturer`, `admissions_officer`, `registrar`, `bursar`, or `ict_admin`.
4. The function validates the caller's JWT, then calls the service-role-only `provision_staff_role` SQL function. That function verifies the active Super Administrator, checks the target Auth account and confirmed email, updates the profile and writes the audit event atomically.
5. Test with synthetic accounts in staging. Rotate secrets and review audit events before production.

The service-role key is used only inside this server-side function. Never pass it to a browser, static page, Colab notebook, or GitHub commit. Role changes are not exposed as a public client-side operation.
