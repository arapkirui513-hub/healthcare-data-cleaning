# Healthcare Data Cleaning & Analysis

A data quality pipeline for a messy, synthetic clinical records dataset: a Python cleaning script, a normalised PostgreSQL schema, and two standalone HTML reports (data quality and EDA).

> **Status:** Locally verified (10 Dec 2026) · synthetic data only · no real patients

## Goals

1. Make a 1,000-row clinical-style CSV analysis-ready without dropping any record.
2. Standardise names, ages, dates and medication text, and turn placeholder or junk values into explicit nulls.
3. Model the result as a relational schema (patients, visits, conditions, medications, readings) with constraints that keep bad values out.
4. Report every fix before and after, so a reviewer can check the cleaning rather than trust it.

### Why GitHub labels this repo HTML

Most of the bytes are in `data_quality_report.html` and `eda_dashboard.html`, so GitHub's language detector picks HTML. The cleaning logic is Python (`healthcare_clean.py`) and the schema is SQL (`schema.sql`). There are no notebooks in this repo.

### About the data

The dataset is synthetic. It has 10 distinct patient names repeated across 1,000 rows, and every email and phone value is a placeholder such as `patient@example.com` or `555-555-5555`. Findings below describe this dataset only and say nothing about real patient populations.

---

## What This Project Demonstrates

- Identifying and fixing common data quality issues found in clinical records
- Writing reproducible, well-documented Python cleaning scripts
- Normalising a flat CSV into a relational database schema
- Communicating findings clearly to non-technical stakeholders

---

## Dataset

| Property | Value |
|---|---|
| Rows | 1,000 |
| Columns | 10 |
| Domain | Healthcare / Clinical Records |
| Fields | Patient Name, Age, Gender, Condition, Medication, Visit Date, Blood Pressure, Cholesterol, Email, Phone |

---

## Issues Found & Fixed

| Issue | Count | Fix Applied |
|---|---|---|
| Leading/trailing whitespace in names | 1,000 | `str.strip()` + Title Case |
| Text values in Age column (`"forty"`) | 176 | Lookup dict → numeric |
| Inconsistent date formats (5 formats) | all rows | Normalised to `YYYY-MM-DD` |
| `"None"` string instead of null | 206 | Replaced with `NaN` |
| ALL CAPS medication names | all rows | Title Case |
| Placeholder emails | 616 | Replaced with `NaN` |
| Placeholder phones (`555-555-5555`) | 193 | Replaced with `NaN` |

**No rows were removed.** All 1,000 records are preserved in the output.

---

## Files

```
├── healthcare_messy_data.csv   ← raw input
├── healthcare_clean.csv        ← cleaned output
├── healthcare_clean.py         ← cleaning pipeline (Python)
├── schema.sql                  ← normalised PostgreSQL schema + loader
├── quality_report.txt          ← before/after validation report
├── data_quality_report.html    ← standalone data quality report
├── eda_dashboard.html          ← standalone EDA dashboard
└── README.md
```

---

## How to Run

**Requirements**
```bash
pip install pandas python-dateutil
```

**Run the cleaning pipeline**
```bash
python healthcare_clean.py
```

Outputs:
- `healthcare_clean.csv` — analysis-ready data
- `quality_report.txt` — before/after summary

**Load into PostgreSQL**
```sql
-- 1. Run schema.sql to create tables
-- 2. Copy CSV into staging:
\COPY staging_healthcare FROM 'healthcare_clean.csv' CSV HEADER;
-- 3. Run the transform:
SELECT load_from_staging();
```

---

## Key Findings (EDA)

These describe the synthetic dataset only.

- **Conditions** are nearly evenly distributed: Asthma (21.1%), Heart Disease (20.7%), Diabetes (20.5%), Hypertension (17.1%)
- **20.6% of records** have no condition recorded — the most critical data gap
- **Diabetes patients** have the highest rate of 140/90 blood pressure readings (30.7%)
- **Average cholesterol** is consistent across conditions (188–191 mg/dL), suggesting limited discriminatory power in this dataset
- **Asthma** skews female (90F vs 61M); **Diabetes** skews male (80M vs 68F)
- **40% of patients** fall in the 30–44 age band; no patients aged 75+

---

## Schema Design

The raw flat CSV is normalised into **5 tables**:

```
patients ──< visits >── conditions
                 │
                 ├──── medications
                 │
                 └──< clinical_readings
```

Key decisions:
- `blood_pressure` stored as `bp_systolic` + `bp_diastolic` integers (not strings) for numeric querying
- `conditions` and `medications` extracted as lookup tables with FK constraints
- Nullable columns preserved where data is genuinely missing — no silent imputation
- Constraint: both BP values must be present together or both null

---

## Known Limitations

1. **Two placeholder phone patterns are kept.** The script nulls `555-555-5555` but leaves `123-456-7890` (245 rows) and `098-765-4321` (183 rows) in `healthcare_clean.csv`.
2. **Report step fails on Windows.** `quality_report.txt` is written with the system default encoding, so on Windows the `⚑` symbol raises `UnicodeEncodeError` after the CSV is saved. It works on macOS and Linux, or with `PYTHONUTF8=1`.
3. **HTML reports are not regenerated by the script.** They are standalone files and can drift from the code if the cleaning rules change.
4. **No automated tests.** The run is checked by comparing output; re-running on 10 Dec 2026 reproduced the committed `healthcare_clean.csv` byte for byte.

---

## Author

**Kevin Kirui** — Healthcare Data Engineer & Biomedical Engineer, Nairobi, Kenya

- GitHub: [github.com/arapkirui513-hub](https://github.com/arapkirui513-hub)
- LinkedIn: [linkedin.com/in/kevin-kirui-ba9593275](https://linkedin.com/in/kevin-kirui-ba9593275)
