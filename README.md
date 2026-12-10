# Healthcare Data Cleaning & Analysis

A complete end-to-end data quality pipeline for a messy healthcare dataset — from raw CSV to a normalised PostgreSQL schema, with exploratory analysis and a client-ready validation report.

---

## What This Project Demonstrates

- Identifying and fixing real-world data quality issues in clinical data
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
| Placeholder phones (`555-555-5555`, `123-456-7890`, `098-765-4321`) | 621 | Replaced with `NaN` |

**No rows were removed.** All 1,000 records are preserved in the output.

**`Phone Number` is intentionally all null in the cleaned CSV.** Every source value was either a placeholder (621) or blank (379), so none was a usable phone number.

---

## Files

```
├── healthcare_messy_data.csv   ← raw input
├── healthcare_clean.csv        ← cleaned output
├── healthcare_clean.py         ← cleaning pipeline (Python)
├── schema.sql                  ← normalised PostgreSQL schema + loader
├── quality_report.txt          ← before/after validation report
└── README.md
```

---

## How to Run

**Requirements**
```bash
pip install -r requirements.txt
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

## Author

**Kevin Kirui** — Healthcare Data Engineer & Biomedical Engineer, Nairobi, Kenya

- GitHub: [github.com/arapkirui513-hub](https://github.com/arapkirui513-hub)
- LinkedIn: [linkedin.com/in/kevin-kirui-ba9593275](https://linkedin.com/in/kevin-kirui-ba9593275)
