#!/usr/bin/env python3
"""Synthetic tests for the offline institutional CSV preflight validator."""
from __future__ import annotations

import csv
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
VALID_ROWS = {
    "programmes.csv": [
        ["code","title","award_level","department","nbte_status","status_checked_at","is_accepting_applications"],
        ["ND-CS","Computer Science","ND","Computing","active","2026-12-18","true"],
    ],
    "academic_sessions.csv": [
        ["name","starts_on","ends_on","is_current"],
        ["2026/2027","2026-09-01","2027-07-31","true"],
    ],
    "students.csv": [
        ["matric_number","auth_user_id","student_email","full_name","programme_code","entry_session","current_level","academic_status"],
        ["IP/ND/001","123e4567-e89b-12d3-a456-426614174000","student@example.edu.ng","Synthetic Student","ND-CS","2026/2027","ND1","active"],
    ],
    "courses.csv": [
        ["code","title","programme_code","level","semester","credit_units","is_active"],
        ["CSC101","Introduction to Computing","ND-CS","ND1","First","3","true"],
    ],
    "lecturer_assignments.csv": [
        ["lecturer_auth_user_id","course_code","session_name"],
        ["123e4567-e89b-12d3-a456-426614174001","CSC101","2026/2027"],
    ],
    "fee_assessments.csv": [
        ["matric_number","session_name","fee_code","description","amount","currency","due_at"],
        ["IP/ND/001","2026/2027","TUITION","Tuition fee","125000","NGN","2027-01-31T23:59:00Z"],
    ],
    "historical_results.csv": [
        ["matric_number","course_code","session_name","score","grade","remarks","source_record_reference"],
        ["IP/ND/001","CSC101","2026/2027","78","A","Synthetic test","ARCHIVE-TEST-001"],
    ],
}

class ImportValidatorTests(unittest.TestCase):
    def run_validator(self, mutate=None):
        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory)
            rows = {name: [list(row) for row in values] for name, values in VALID_ROWS.items()}
            if mutate:
                mutate(rows)
            for name, values in rows.items():
                with (folder / name).open("w", newline="", encoding="utf-8") as handle:
                    csv.writer(handle).writerows(values)
            env = dict(os.environ, IGBAJO_IMPORT_TEMPLATES=str(folder))
            return subprocess.run(
                [sys.executable, str(ROOT / "tools" / "validate_imports.py")],
                env=env, capture_output=True, text=True
            )

    def test_valid_synthetic_batch_passes(self):
        result = self.run_validator()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("No database was contacted", result.stdout)

    def test_invalid_student_auth_uuid_is_rejected(self):
        def mutate(rows):
            rows["students.csv"][1][1] = "not-a-uuid"
        result = self.run_validator(mutate)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("auth_user_id must be the UUID", result.stdout)

    def test_multiple_current_sessions_are_rejected(self):
        def mutate(rows):
            rows["academic_sessions.csv"].append(["2027/2028","2027-09-01","2028-07-31","true"])
        result = self.run_validator(mutate)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("only one academic session", result.stdout)

    def test_unmatched_course_reference_is_rejected(self):
        def mutate(rows):
            rows["historical_results.csv"][1][1] = "UNKNOWN"
        result = self.run_validator(mutate)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("course_code does not match", result.stdout)

if __name__ == "__main__":
    unittest.main()
