"""
healthcare_clean.py
-------------------
Cleans a messy healthcare CSV dataset and produces:
  - healthcare_clean.csv   : standardised, analysis-ready data
  - quality_report.txt     : before/after summary of all issues fixed

Issues addressed:
  1. Leading/trailing whitespace in Patient Name
  2. Text values ("forty") in numeric Age column
  3. Five inconsistent date formats → ISO 8601 (YYYY-MM-DD)
  4. "None" strings in Condition column → NaN
  5. ALL CAPS medication names → Title Case
  6. Placeholder/fake emails (name@hospital.org etc.) → NaN
  7. Placeholder phone numbers (555-555-5555, 123-456-7890, 098-765-4321) → NaN
  8. Blank string cells → NaN

Author : Kevin Kirui
GitHub : github.com/arapkirui513-hub
"""

import sys

import pandas as pd
import numpy as np
from dateutil import parser as dateparser
from pathlib import Path


# ── CONFIG ──────────────────────────────────────────────────────────────────

INPUT_FILE  = "healthcare_messy_data.csv"
OUTPUT_FILE = "healthcare_clean.csv"
REPORT_FILE = "quality_report.txt"

PLACEHOLDER_EMAILS = {
    "name@hospital.org",
    "contact@domain.com",
    "patient@example.com",
}

PLACEHOLDER_PHONES = {"555-555-5555", "123-456-7890", "098-765-4321"}

# pandas reads the string "None" as a missing value by default, which hides
# the 206 "None" strings in Condition from the report and from clean().
# This is pandas' default NA list without "None".
NA_VALUES = [
    "", "#N/A", "#N/A N/A", "#NA", "-1.#IND", "-1.#QNAN", "-NaN", "-nan",
    "1.#IND", "1.#QNAN", "<NA>", "N/A", "NA", "NULL", "NaN", "n/a", "nan", "null",
]

TEXT_AGE_MAP = {
    "forty":  40,
    "thirty": 30,
    "fifty":  50,
    "sixty":  60,
    "twenty": 20,
    "seventy": 70,
}


# ── HELPERS ─────────────────────────────────────────────────────────────────

def parse_date(value: str) -> str | float:
    """Normalise any recognisable date string to YYYY-MM-DD.
    Returns NaN for unparseable values."""
    if pd.isna(value):
        return np.nan
    try:
        normalised = str(value).replace(".", "-")
        return dateparser.parse(normalised).strftime("%Y-%m-%d")
    except (ValueError, TypeError):
        return np.nan


def snapshot(df: pd.DataFrame) -> dict:
    """Capture key quality metrics from a dataframe."""
    return {
        "rows":               len(df),
        "missing_age":        int(df["Age"].isna().sum()),
        "text_in_age":        int((df["Age"].astype(str).str.lower().isin(TEXT_AGE_MAP)).sum()),
        "non_iso_dates":      int((~df["Visit Date"].dropna().astype(str).str.match(r"^\d{4}-\d{2}-\d{2}$")).sum()),
        "names_with_spaces":  int(df["Patient Name"].str.strip().ne(df["Patient Name"]).sum()),
        "none_condition":     int((df["Condition"] == "None").sum()),
        "missing_condition":  int((df["Condition"].isna() | (df["Condition"] == "None")).sum()),
        "missing_bp":         int(df["Blood Pressure"].isna().sum()),
        "missing_chol":       int(df["Cholesterol"].isna().sum()),
        "placeholder_emails": int(df["Email"].isin(PLACEHOLDER_EMAILS).sum()),
        "placeholder_phones": int(df["Phone Number"].isin(PLACEHOLDER_PHONES).sum()),
        "missing_email":      int(df["Email"].isna().sum()),
        "missing_phone":      int(df["Phone Number"].isna().sum()),
    }


# ── CLEANING PIPELINE ───────────────────────────────────────────────────────

def clean(df: pd.DataFrame) -> pd.DataFrame:
    """Apply all cleaning steps. Returns a new dataframe."""
    out = df.copy()

    # 1. Patient Name: strip whitespace + Title Case
    out["Patient Name"] = out["Patient Name"].str.strip().str.title()

    # 2. Age: map text → number, then coerce to numeric
    out["Age"] = (
        out["Age"]
        .astype(str)
        .str.lower()
        .str.strip()
        .replace(TEXT_AGE_MAP)
    )
    out["Age"] = pd.to_numeric(out["Age"], errors="coerce")

    # 3. Visit Date: normalise all formats → YYYY-MM-DD
    out["Visit Date"] = out["Visit Date"].apply(parse_date)

    # 4. Condition: replace "None" string with real NaN
    out["Condition"] = out["Condition"].replace("None", np.nan)

    # 5. Medication: Title Case
    out["Medication"] = out["Medication"].str.title()

    # 6. Email: replace placeholders + blank strings with NaN
    out["Email"] = out["Email"].str.strip().replace("", np.nan)
    out["Email"] = out["Email"].replace(list(PLACEHOLDER_EMAILS), np.nan)

    # 7. Phone Number: replace placeholders + blank strings with NaN
    out["Phone Number"] = out["Phone Number"].str.strip().replace("", np.nan)
    out["Phone Number"] = out["Phone Number"].replace(list(PLACEHOLDER_PHONES), np.nan)

    return out


# ── REPORT WRITER ───────────────────────────────────────────────────────────

def write_report(before: dict, after: dict, path: str) -> None:
    """Write a plain-text before/after quality report."""
    lines = [
        "=" * 60,
        "  HEALTHCARE DATA QUALITY REPORT",
        "  Author: Kevin Kirui | github.com/arapkirui513-hub",
        "=" * 60,
        "",
        f"  Input  : {INPUT_FILE}",
        f"  Output : {OUTPUT_FILE}",
        "",
        f"  {'METRIC':<30} {'BEFORE':>8}  {'AFTER':>8}  STATUS",
        "  " + "-" * 56,
    ]

    checks = [
        ("Total rows",             "rows",               False),
        ("Missing Age",            "missing_age",        True),
        ("Text values in Age",     "text_in_age",        True),
        ("Non-ISO visit dates",    "non_iso_dates",      True),
        ("Names with whitespace",  "names_with_spaces",  True),
        ("'None' in Condition",    "none_condition",     True),
        ("Missing Condition",      "missing_condition",  True),
        ("Missing Blood Pressure", "missing_bp",         True),
        ("Missing Cholesterol",    "missing_chol",       True),
        ("Placeholder emails",     "placeholder_emails", True),
        ("Placeholder phones",     "placeholder_phones", True),
        ("Total missing emails",   "missing_email",      False),
        ("Total missing phones",   "missing_phone",      False),
    ]

    for label, key, lower_is_better in checks:
        b = before[key]
        a = after[key]
        if lower_is_better:
            status = "✓ FIXED" if a < b else ("⚑ FLAGGED" if a == b else "✗ WORSE")
        else:
            status = "—"
        lines.append(f"  {label:<30} {b:>8}  {a:>8}  {status}")

    lines += [
        "",
        "  NOTES",
        "  -----",
        "  • Blood Pressure and Cholesterol nulls are retained.",
        "    Clinical imputation requires domain expertise.",
        "  • All placeholder emails/phones replaced with NaN.",
        "  • Date format unified to ISO 8601 (YYYY-MM-DD).",
        "  • 'forty' → 40 in Age. Extend TEXT_AGE_MAP for others.",
        "",
        "=" * 60,
    ]

    Path(path).write_text("\n".join(lines), encoding="utf-8")
    print(f"Report saved → {path}")


# ── MAIN ────────────────────────────────────────────────────────────────────

def main() -> None:
    # Windows consoles and redirected output default to cp1252, which cannot
    # encode the arrows and check marks printed below.
    sys.stdout.reconfigure(encoding="utf-8")

    print(f"Loading  → {INPUT_FILE}")
    df_raw = pd.read_csv(INPUT_FILE, keep_default_na=False, na_values=NA_VALUES)

    before = snapshot(df_raw)

    print("Cleaning ...")
    df_clean = clean(df_raw)

    after = snapshot(df_clean)

    df_clean.to_csv(OUTPUT_FILE, index=False)
    print(f"Saved    → {OUTPUT_FILE}  ({len(df_clean):,} rows)")

    write_report(before, after, REPORT_FILE)


if __name__ == "__main__":
    main()
