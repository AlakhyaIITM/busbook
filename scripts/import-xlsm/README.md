# scripts/import-xlsm

Python migration from the yearly Excel workbook (StudentRecord, Daily, Fuel, Employee) into Supabase.
Merges spelling variants after confirmation, normalises route codes, converts "P" months into paid dues
and Daily rows into payments allocated to months. See docs/SPEC.md → Migration from Excel.

Run locally only. The .xlsm stays out of Git (.gitignore).
