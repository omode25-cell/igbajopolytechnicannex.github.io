# Igbajo Polytechnic Digital Campus Gateway

Public website source for the Igbajo Polytechnic digital campus project.

## Live routes
- `/` — institutional gateway and programme register snapshot
- `/admissions.html` — applicant route guide and handoff to the existing official admissions portal
- `/student-services.html` — returning student, resumption and academic lifecycle guide

## Identity and official references
- Mother website: https://www.igbajopolytechnic.edu.ng/
- Existing admissions sign-in: https://eportal.igbajopolytechnic.edu.ng/AdmissionApplication/signin
- New applicant registration: https://eportal.igbajopolytechnic.edu.ng/Admission/register/
- NBTE institution register: https://digitalnbte.nbte.gov.ng/Public/Institutions/100275
- NBTE register code: 100275
- Slogan: “Practical knowledge for sustainable development.”

## Programme data
The homepage includes the NBTE register snapshot checked 17 December 2026 (23 records: 14 active, 9 expired). It labels accreditation type separately from status. In particular, some entries marked Active by NBTE are “Approval to commence”, not full accreditation. Always use the live NBTE register as the source of truth.

## Important production boundary
This release provides a working public website, navigation, programme filtering, responsive layout, and links to existing official systems. It does not create or submit admissions applications, accept payments, authenticate students, display grades, register courses, store documents, issue certificates, or connect to NBTE/JAMB APIs. Those features require institutional authorisation, verified APIs/data ownership, secure backend services, role-based access, audit logs, privacy controls, backups, and operational approval. Do not collect passwords or sensitive student information on these static pages.

## Design system
All pages share `assets/css/global.css`. Shared navigation, year display and programme search are in `assets/js/app.js`.

## GitHub Pages
Repository root is the published site. In GitHub Settings → Pages, choose **GitHub Actions** as the source. Deployment workflow: `.github/workflows/deploy-pages.yml`.
