# Institutional API bridge (read-only first)

This Edge Function is the server-side boundary between the Digital Campus and the Polytechnic's two existing platforms:
- Mother website: https://www.igbajopolytechnic.edu.ng/
- Admissions e-portal: https://eportal.igbajopolytechnic.edu.ng/

## What is implemented
- Authenticates the caller's Supabase access token.
- Allows only active `ict_admin` and `super_admin` profiles.
- Separates the two systems and their server-held API credentials.
- Supports a status action and GET-only JSON resource reads.
- Requires each resource to be explicitly allowlisted in server-side environment configuration.
- Restricts upstream HTTPS hosts to the institutional domains, rejects redirects, limits response size and times out after 10 seconds.
- Does not expose upstream credentials to browsers.

## Required Supabase Edge Function secrets
Set these in the institution-owned Supabase project (never in GitHub, browser configuration or chat):
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `SUPABASE_SERVICE_ROLE_KEY`
- `ALLOWED_ORIGIN` — exact deployed Digital Campus origin, e.g. `https://omode25-cell.github.io`
- `MOTHER_SITE_API_TOKEN` — only if the website team issues an API credential
- `EPORTAL_API_TOKEN` — only if the e-portal team issues an API credential
- `MOTHER_SITE_READ_ENDPOINTS` — JSON object mapping approved resource names to full HTTPS endpoint URLs
- `EPORTAL_READ_ENDPOINTS` — same format for the e-portal

Example endpoint maps (illustrative only; do not deploy guessed paths):
`{"public_notices":"https://www.igbajopolytechnic.edu.ng/api/approved-notices"}`

The example URL is not a claim that this endpoint exists. Obtain actual routes and schemas from the institution's platform vendor/developer first.

## Invocation
Authenticated ICT browser client invokes `institutional-bridge` with:
- `{ "action": "status", "system": "mother_site" }`
- `{ "action": "status", "system": "eportal" }`
- `{ "action": "read", "system": "eportal", "resource": "applicant_status" }`

The resource key must exist in the corresponding server-side allowlist. No caller-supplied URL or HTTP method is accepted.

## Write operations
Writes are deliberately disabled. Before enabling any write, the institution must provide a signed-off API contract defining identity matching, permitted fields, role scopes, idempotency, validation, audit events, conflict handling, rollback and data ownership. The first write candidates should be narrow operations such as submitting an approved student-service request—not changing grades, payments or matriculation status through a second system.

## Deployment
Deploy with the Supabase CLI after applying the institution's approved project configuration:
`supabase functions deploy institutional-bridge`
Then configure secrets above and test with synthetic data and an active ICT test account. This repository commit does not deploy the function to the institution's Supabase project.
