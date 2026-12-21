# Institutional shared-data integration plan

## Systems in scope
1. Institutional mother website: `https://www.igbajopolytechnic.edu.ng/`
2. Existing admissions e-portal: `https://eportal.igbajopolytechnic.edu.ng/`
3. Igbajo Polytechnic Digital Campus (this repository).

The mother website and admissions portal are separate systems until their operators confirm otherwise. Do not assume they share a database, authentication provider or API.

## Current discovery status
- Public web pages and linked resources are reachable, but public reachability does not prove that a private API exists.
- No API documentation, OAuth client, API key, webhook specification, vendor contact or authorised test account has been supplied.
- The current Digital Campus Supabase configuration is blank. The bridge is therefore prepared in source but cannot yet be invoked against a live institutional backend.
- The bridge supports status discovery and explicitly allowlisted read-only JSON requests only. No upstream API routes are guessed and no writes are enabled.

## Data ownership proposal
| Data domain | Proposed system of record | Initial integration |
|---|---|---|
| Public pages, notices, contacts, programme descriptions | Mother website / Registry-approved content | Read-only sync |
| Applicant identity, application number, admission decision | Admissions e-portal / Admissions & Registry | Read-only status lookup |
| Fee invoice and payment confirmation | Approved finance/payment system | Read-only verified status |
| Matriculation number and student identity | Registry student record | Read-only identity verification |
| Course enrolment, LMS lessons, attendance, assessments | Digital Campus after Registry approval | Digital Campus owns these operational records |
| Approved results and transcript issuance | Registry academic record | Read-only initially; controlled write only after signed approval |

## Required institutional handover
Request from ICT/vendor for each platform:
1. API base URL and OpenAPI/Swagger/Postman documentation.
2. Authentication method (OAuth2 client credentials preferred, scoped API token acceptable); token issuance and rotation process.
3. Test/sandbox environment and synthetic test accounts.
4. Allowed resources and fields, rate limits, pagination, webhooks and error conventions.
5. Named system owner and written approval for each read/write operation.
6. Data-protection contact, lawful purpose, retention and incident process.

Do not request or accept a database password, hosting-panel password, staff login password or unrestricted production credential.

## Safe activation order
1. Confirm API ownership and permission.
2. Connect status checks with separate credentials for each system.
3. Read public notices/programme catalogue from the mother site, if an API is provided.
4. Read applicant/application status from the e-portal, using a verified applicant identity flow and minimum fields.
5. Reconcile records using institutional immutable IDs; do not match by name alone.
6. Add webhook or scheduled delta sync with cursor/checkpoint, idempotency and dead-letter/retry handling.
7. Consider writes only after a field-level contract and security review.

## Security and operational requirements
- Server-side credentials only; never put API secrets in static HTML, browser JavaScript, GitHub Pages or public configuration.
- Enforce role and field-level scopes; active ICT users only for bridge diagnostics.
- Keep read-only mode until explicit approvals exist.
- Log actor, system, resource, outcome, timestamp and correlation ID without logging passwords, tokens or full sensitive payloads.
- Rate-limit requests, cap payloads, reject redirects and non-HTTPS destinations.
- Provide freshness timestamps and visible stale/unavailable states.
- Establish conflict ownership and a manual reconciliation queue before any bidirectional synchronisation.

## Acceptance criteria
- ICT can see independent status for both upstream systems.
- A configured endpoint can return a JSON fixture in staging through the server-side bridge.
- An unapproved resource, external host, non-HTTPS URL, inactive account and non-ICT role are rejected.
- Upstream credentials never appear in browser network responses or source files.
- All imported records retain source system, source record ID, retrieved timestamp and sync outcome.
- No production writes occur until signed-off API contracts and institutional user acceptance tests are complete.
