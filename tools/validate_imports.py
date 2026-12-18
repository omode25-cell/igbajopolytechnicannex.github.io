#!/usr/bin/env python3
"""Validate institutional CSV import files without connecting to or changing a database."""
from __future__ import annotations

import csv
import os
import re
import sys
import uuid
from datetime import date
from decimal import Decimal, InvalidOperation
from pathlib import Path

ROOT = Path(os.environ.get("IGBAJO_IMPORT_TEMPLATES", Path(__file__).resolve().parents[1] / "data-import" / "templates"))
SCHEMAS = {
    "programmes.csv": ["code","title","award_level","department","nbte_status","status_checked_at","is_accepting_applications"],
    "academic_sessions.csv": ["name","starts_on","ends_on","is_current"],
    "students.csv": ["matric_number","auth_user_id","student_email","full_name","programme_code","entry_session","current_level","academic_status"],
    "courses.csv": ["code","title","programme_code","level","semester","credit_units","is_active"],
    "lecturer_assignments.csv": ["lecturer_auth_user_id","course_code","session_name"],
    "fee_assessments.csv": ["matric_number","session_name","fee_code","description","amount","currency","due_at"],
    "historical_results.csv": ["matric_number","course_code","session_name","score","grade","remarks","source_record_reference"],
}
errors: list[str] = []

def read_rows(filename: str) -> list[dict[str, str]]:
    path = ROOT / filename
    if not path.is_file():
        errors.append(f"{filename}: missing template file")
        return []
    with path.open(newline="", encoding="utf-8-sig") as handle:
        reader = csv.DictReader(handle)
        headers = reader.fieldnames or []
        missing = [field for field in SCHEMAS[filename] if field not in headers]
        if missing:
            errors.append(f"{filename}: missing columns {missing}")
            return []
        return [{k: (v or "").strip() for k, v in row.items() if k is not None} for row in reader]

data = {name: read_rows(name) for name in SCHEMAS}

def unique(rows: list[dict[str,str]], field: str, filename: str) -> set[str]:
    seen: set[str] = set()
    for number, row in enumerate(rows, 2):
        value = row.get(field, "")
        if not value:
            errors.append(f"{filename}:{number}: {field} is required")
        elif value.casefold() in seen:
            errors.append(f"{filename}:{number}: duplicate {field} {value!r}")
        seen.add(value.casefold())
    return seen

programmes = data["programmes.csv"]
sessions = data["academic_sessions.csv"]
students = data["students.csv"]
courses = data["courses.csv"]
assignments = data["lecturer_assignments.csv"]
fees = data["fee_assessments.csv"]
results = data["historical_results.csv"]

programme_codes = unique(programmes, "code", "programmes.csv")
session_names = unique(sessions, "name", "academic_sessions.csv")
student_numbers = unique(students, "matric_number", "students.csv")
student_auth_ids = unique(students, "auth_user_id", "students.csv")
student_emails = unique(students, "student_email", "students.csv")
course_codes = unique(courses, "code", "courses.csv")

for filename, rows in data.items():
    for line, row in enumerate(rows, 2):
        if not any(row.values()):
            errors.append(f"{filename}:{line}: blank row; remove it rather than importing it")

for line, row in enumerate(programmes, 2):
    if row.get("award_level") not in {"ND","HND","Other"}:
        errors.append(f"programmes.csv:{line}: award_level must be ND, HND or Other")
    if row.get("nbte_status") not in {"active","expired","approval_to_commence","unverified"}:
        errors.append(f"programmes.csv:{line}: invalid NBTE status")
    if row.get("is_accepting_applications") not in {"true","false","TRUE","FALSE","1","0"}:
        errors.append(f"programmes.csv:{line}: is_accepting_applications must be true or false")

current_sessions = [row for row in sessions if row.get("is_current", "").lower() in {"true", "1"}]
if len(current_sessions) > 1:
    errors.append("academic_sessions.csv: only one academic session may be marked current")

for line, row in enumerate(sessions, 2):
    for field in ("starts_on","ends_on"):
        if row.get(field):
            try: date.fromisoformat(row[field])
            except ValueError: errors.append(f"academic_sessions.csv:{line}: {field} must be YYYY-MM-DD")
    if row.get("starts_on") and row.get("ends_on") and row["ends_on"] < row["starts_on"]:
        errors.append(f"academic_sessions.csv:{line}: ends_on is earlier than starts_on")
    if row.get("is_current") not in {"true","false","TRUE","FALSE","1","0"}:
        errors.append(f"academic_sessions.csv:{line}: is_current must be true or false")

for line, row in enumerate(students, 2):
    try:
        uuid.UUID(row.get("auth_user_id", ""))
    except (ValueError, AttributeError):
        errors.append(f"students.csv:{line}: auth_user_id must be the UUID of an existing, approved Supabase Auth account")
    if not row.get("full_name", ""):
        errors.append(f"students.csv:{line}: full_name is required for Registry reconciliation")
    if row.get("programme_code","").casefold() not in programme_codes:
        errors.append(f"students.csv:{line}: programme_code does not match programmes.csv")
    if row.get("entry_session","").casefold() not in session_names:
        errors.append(f"students.csv:{line}: entry_session does not match academic_sessions.csv")
    if row.get("academic_status") not in {"active","deferred","suspended","withdrawn","graduated"}:
        errors.append(f"students.csv:{line}: invalid academic_status")
    email = row.get("student_email","")
    if not re.fullmatch(r"[^\s@]+@[^\s@]+\.[^\s@]+", email):
        errors.append(f"students.csv:{line}: student_email is not a valid email format")

for line, row in enumerate(courses, 2):
    if row.get("programme_code") and row["programme_code"].casefold() not in programme_codes:
        errors.append(f"courses.csv:{line}: programme_code does not match programmes.csv")
    try:
        if int(row.get("credit_units","")) < 0: raise ValueError()
    except ValueError:
        errors.append(f"courses.csv:{line}: credit_units must be a non-negative integer")
    if row.get("is_active") not in {"true","false","TRUE","FALSE","1","0"}:
        errors.append(f"courses.csv:{line}: is_active must be true or false")

for line, row in enumerate(assignments, 2):
    try:
        uuid.UUID(row.get("lecturer_auth_user_id", ""))
    except (ValueError, AttributeError):
        errors.append(f"lecturer_assignments.csv:{line}: lecturer_auth_user_id must be an existing Auth UUID")
    if row.get("course_code","").casefold() not in course_codes:
        errors.append(f"lecturer_assignments.csv:{line}: course_code does not match courses.csv")
    if row.get("session_name","").casefold() not in session_names:
        errors.append(f"lecturer_assignments.csv:{line}: session_name does not match academic_sessions.csv")

for line, row in enumerate(fees, 2):
    if not re.fullmatch(r"[A-Z]{3}", row.get("currency", "")):
        errors.append(f"fee_assessments.csv:{line}: currency must be a three-letter uppercase ISO currency code")
    if row.get("matric_number","").casefold() not in student_numbers:
        errors.append(f"fee_assessments.csv:{line}: matric_number does not match students.csv")
    if row.get("session_name","").casefold() not in session_names:
        errors.append(f"fee_assessments.csv:{line}: session_name does not match academic_sessions.csv")
    try:
        if Decimal(row.get("amount","")) <= 0: raise InvalidOperation()
    except (InvalidOperation, ValueError):
        errors.append(f"fee_assessments.csv:{line}: amount must be greater than zero")

for line, row in enumerate(results, 2):
    if row.get("matric_number","").casefold() not in student_numbers:
        errors.append(f"historical_results.csv:{line}: matric_number does not match students.csv")
    if row.get("course_code","").casefold() not in course_codes:
        errors.append(f"historical_results.csv:{line}: course_code does not match courses.csv")
    if row.get("session_name","").casefold() not in session_names:
        errors.append(f"historical_results.csv:{line}: session_name does not match academic_sessions.csv")
    if not row.get("source_record_reference"):
        errors.append(f"historical_results.csv:{line}: source_record_reference is required for audit")
    try:
        score = Decimal(row.get("score",""))
        if score < 0 or score > 100: raise InvalidOperation()
    except (InvalidOperation, ValueError):
        errors.append(f"historical_results.csv:{line}: score must be between 0 and 100")

if errors:
    print("IMPORT VALIDATION FAILED")
    print("\n".join(f"- {item}" for item in errors))
    sys.exit(1)

print("Import templates and cross-file references are valid.")
for name, rows in data.items():
    print(f"{name}: {len(rows)} rows")
print("No database was contacted and no records were imported.")
