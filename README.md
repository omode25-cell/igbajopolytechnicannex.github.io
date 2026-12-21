# Igbajo Polytechnic Digital Campus Gateway

Public website and prepared institutional application source for Igbajo Polytechnic.

## Application routes
- `/` — institutional gateway and programme register snapshot
- `/admissions.html` — applicant route guide and existing admissions portal handoff
- `/student-services.html` — returning student, resumption and academic lifecycle guide
- Student Portal includes authenticated Registry requests for resumption, deferment, reinstatement, withdrawal and clearance
- `/student-portal.html` — applicant and student self-service
- `/staff-workspace.html` — staff workspace directory
- `/lecturer-workspace.html` — assigned course, roster, lesson publishing, assessment, result and attendance operations
- `/registry-workspace.html` — admissions, document, result and verification request review
- `/bursary-workspace.html` — fee assessment and payment-reference reconciliation
- `/academic-records-workspace.html` — progression decisions and controlled transcript/certificate issuance
- `/academic-operations.html` — registration windows, timetable scheduling and academic notices
- `/ict-admin.html` — institutional account directory, audit events and controlled staff provisioning
- `/backend-status.html` — guided Supabase connection wizard, database/schema readiness diagnostics and public-config preview\n- `/institutional-integrations.html` — ICT-only diagnostics and approved read-only API bridge for the mother website and admissions e-portal

## Institutional identity and references
- Mother website: https://www.igbajopolytechnic.edu.ng/
- Existing admissions sign-in: https://eportal.igbajopolytechnic.edu.ng/AdmissionApplication/signin
- New applicant registration: https://eportal.igbajopolytechnic.edu.ng/Admission/register/
- NBTE institution register: https://digitalnbte.nbte.gov.ng/Public/Institutions/100275
- NBTE register code: 100275
- Slogan: “Practical knowledge for sustainable development.”

## Backend and activation
Seventeen ordered Supabase migrations are in `supabase/migrations/`. The guided `/backend-status.html` connection wizard accepts the institution's Supabase project URL and public anon/publishable key, validates the key format, connects from the current browser and probes the database/schema. It never accepts or stores a service-role key. A successful browser test does not publish the configuration for other users; the approved public values must also be committed to `assets/js/backend-config.js` and redeployed. Secure staff-role provisioning and applicant matriculation are prepared in `supabase/functions/provision-staff/` and `supabase/functions/matriculate-applicant/`; both require Supabase-side secrets. The application includes applicant/student self-service, secure offered-applicant matriculation, Registry-controlled private document uploads, lecturer course lesson publishing and enrolled-student learning materials, lecturer teaching and attendance, Registry admissions/results/document workflows, Bursary fee and payment-reference reconciliation, and academic progression/document issuance. Follow [the activation runbook](backend/ACTIVATION.md) and [the staging security test matrix](supabase/SECURITY_TEST_MATRIX.md). Empty data-import templates and an offline cross-file validator are in [data-import](data-import/README.md).

All pages share `assets/css/global.css`. Shared navigation and public programme search are in `assets/js/app.js`.

## Institutional shared-data integration\nThe integration architecture and data ownership plan are documented in `INSTITUTIONAL_API_INTEGRATION.md`. A server-side, ICT-restricted, read-only Edge Function is prepared at `supabase/functions/institutional-bridge/`. It accepts only explicitly allowlisted HTTPS JSON GET endpoints on institutional domains; upstream API credentials remain in Supabase Edge Function secrets. No mother-site/e-portal API documentation or credentials have yet been supplied, so no upstream endpoint is claimed to be connected. Write operations remain disabled until written institutional approval and a field-level API contract are available.\n\n## Production boundary
The repository does not contain an institution-owned Supabase project configuration or production student records. No real payment provider, bank settlement feed, NBTE/JAMB API, digital-signature provider or institutional identity provider is connected. Payment references remain pending until independently reconciled by authorised Bursary staff. Official documents require Registry approval and a different officer to issue them. Do not use the portal for real institutional transactions until the migrations, account provisioning, policy tests and operational sign-off are complete.

## Global visual design system
All public, admissions and LMS workspaces use `assets/css/global.css` as the shared source of truth. It now includes institutional design tokens, accessible interaction states, responsive editorial layouts, reusable blog/article cards, media treatments and consistent spacing, typography, surfaces and controls.

The visual direction is informed by published international university design-system guidance (including UCL, Yale and HarvardSites), adapted to Igbajo Polytechnic's existing navy-and-gold identity rather than copying another institution's branding.

## Photography credits
- Homepage classroom image: Kampus Production, via Pexels, free-to-use photo: https://www.pexels.com/photo/black-students-and-teacher-sitting-at-conference-in-university-5940830/
- The photo is illustrative stock photography, not a photograph of Igbajo Polytechnic or a claim about its facilities. Replace it with institution-approved campus and student photography when available.

## GitHub Pages
The repository root is the published site. In GitHub Settings → Pages, choose **GitHub Actions** as the source. Deployment workflow: `.github/workflows/deploy-pages.yml`.


## Learning Hub and Digital Campus Handbook

The deployed `learning-hub.html` adds browser-preview practice quizzes with answer explanations, a searchable starter resource catalogue and bookmarks, course discussion drafts, and student-support request drafts. Preview data is stored in the current browser only and is not shared with staff or other students. These tools do not constitute official examinations, institutional forum posts, or submitted support tickets until the approved Supabase backend modules are activated.

The `digital-campus-handbook.html` route and `DIGITAL_CAMPUS_HANDBOOK.md` document explain applicant, student, lecturer, Registry, Bursary and ICT workflows, security practices and production activation gates.

A GitHub Actions workflow packages the current repository source into a downloadable ZIP artifact named `igbajo-digital-campus-source` after each push to `main` (and can also be run manually). It excludes local secret environment files.


Learning Hub preview data controls now handle unavailable browser storage, prevent duplicate quiz submission, and provide explicit JSON export and confirmed local erasure. These are device-local controls only; they do not synchronise or delete institutional backend records.


## Authenticated Learning Services
The authenticated-learning-services.html route provides role-aware interfaces for examination delivery and lecturer assessment authoring, shared course discussions and moderation, the searchable institutional library with HTTPS resource submissions and publication controls, and student support tickets. Student examination answers are saved through an authenticated server-side RPC so an in-progress attempt can be resumed. Assessments are created as drafts, their question sets are frozen on publication, and server-side expiry/scoring remain authoritative.

The service interface is not live until the institution connects its approved Supabase project, applies the ordered migrations, provisions institutional users and completes role/RLS acceptance tests. The private institutional-library storage bucket and signed-read policies are created by migration 18. Direct browser uploads to this bucket are deliberately disabled until ICT deploys a trusted upload service; HTTPS links are supported now. The disposable PostgreSQL 16 CI job applies the full migration chain, verifies schema/RLS/RPC grants, and runs synthetic-user integration checks for examination autosave/scoring, answer-key isolation, forum moderation, private library reads, and support-ticket controls. The integration fixtures are rolled back and never touch institutional records. tools/test_auth_learning_services.js checks interface IDs and adapter exports.
