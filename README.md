# Igbajo Polytechnic — Digital Learning Portal

This repository hosts the initial responsive public website foundation for Igbajo Polytechnic.

## Current status
- Responsive public landing page at the repository root.
- Navigation and institutional information sections.
- Learning-resource, academic-calendar, student-support and portal entry-point previews.
- GitHub Pages deployment workflow.

## Important implementation boundary
This release is a public website foundation, not yet a functioning LMS. Authentication, student/lecturer roles, course enrolment, grades, payments, attendance, assignment submission, notifications and student records require a verified backend, institutional data and security configuration. The page intentionally does not collect passwords or sensitive student information.

## Publish
The GitHub Actions workflow in `.github/workflows/deploy-pages.yml` deploys the repository root to GitHub Pages on pushes to `main`.

In GitHub, open **Settings → Pages** and set **Build and deployment → Source** to **GitHub Actions** if it is not already selected.

## Next production phase
1. Confirm the institution's approved logo, official contact details, programmes and academic policies.
2. Select and configure a backend (for example, Supabase or a managed PostgreSQL/API service).
3. Implement secure authentication, role-based access, audit logging, backups and privacy controls.
4. Build and test student and lecturer workflows with authorised institutional stakeholders.
5. Run accessibility, security, load and recovery tests before live student use.
