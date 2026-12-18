# Institutional data import preparation

This directory contains empty CSV templates and a validator for a future institution-authorised migration. No real student or staff data is included.

## Files
- `templates/programmes.csv`
- `templates/academic_sessions.csv`
- `templates/students.csv`
- `templates/courses.csv`
- `templates/lecturer_assignments.csv`
- `templates/fee_assessments.csv`
- `templates/historical_results.csv`

## Validate
Run:

```sh
python3 tools/validate_imports.py
```

The validator checks column headers, required fields, duplicates, programme/session/course references, account UUID format, academic statuses, email shape, numeric values and source references for historical results.

## Before any real import
1. Obtain written institutional approval and identify the data owner.
2. Export data from the official source system using an authorised account.
3. Store working copies in an access-controlled encrypted location, not this public repository.
4. Remove records that are not required for the stated migration purpose.
5. Resolve duplicate matriculation numbers, programme mappings, session names and course-code differences with Registry.
6. Reconcile a small synthetic/staging batch first; obtain Registry and ICT sign-off.
7. Use a server-side import process with transaction logs, dry-run, rollback and a reconciliation report. Do not import through a browser page or commit real student data to Git.

Historical results must be backed by official source records and independently reconciled. The template does not automatically mark a result as approved or create a student identity.
