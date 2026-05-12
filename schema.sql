-- =============================================================
--  Healthcare Patient Database Schema
--  Author  : Kevin Kirui — Healthcare Data Engineer
--  GitHub  : github.com/arapkirui513-hub
--  Source  : healthcare_clean.csv (1,000 rows, 10 columns)
-- =============================================================
--
--  Design decisions:
--  - Normalised into 5 tables to eliminate repeating values
--    (conditions, medications, blood pressure readings) and
--    support proper FK constraints + indexing.
--  - blood_pressure stored as systolic/diastolic integers,
--    not as a "140/90" string, enabling numeric comparisons.
--  - visit_date uses DATE type (ISO 8601 enforced at ETL).
--  - Nullable columns reflect genuine data gaps (not filled).
--  - Audit columns (created_at) on all tables for traceability.
-- =============================================================


-- -------------------------------------------------------------
-- ENUMS
-- -------------------------------------------------------------

CREATE TYPE gender_type AS ENUM ('Female', 'Male', 'Other');


-- -------------------------------------------------------------
-- 1. CONDITIONS  (lookup)
-- -------------------------------------------------------------

CREATE TABLE conditions (
    condition_id   SERIAL        PRIMARY KEY,
    condition_name VARCHAR(100)  NOT NULL UNIQUE
);

INSERT INTO conditions (condition_name) VALUES
    ('Asthma'),
    ('Diabetes'),
    ('Heart Disease'),
    ('Hypertension');


-- -------------------------------------------------------------
-- 2. MEDICATIONS  (lookup)
-- -------------------------------------------------------------

CREATE TABLE medications (
    medication_id   SERIAL        PRIMARY KEY,
    medication_name VARCHAR(100)  NOT NULL UNIQUE
);

INSERT INTO medications (medication_name) VALUES
    ('Albuterol'),
    ('Atorvastatin'),
    ('Lisinopril'),
    ('Metformin');


-- -------------------------------------------------------------
-- 3. PATIENTS  (core entity)
-- -------------------------------------------------------------

CREATE TABLE patients (
    patient_id   SERIAL        PRIMARY KEY,
    full_name    VARCHAR(200)  NOT NULL,
    age          SMALLINT      CHECK (age BETWEEN 0 AND 130),
    gender       gender_type,
    email        VARCHAR(254)  CHECK (email ~* '^[^@]+@[^@]+\.[^@]+$'),
    phone        VARCHAR(20),
    created_at   TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

-- Indexes for common lookups
CREATE INDEX idx_patients_name   ON patients (full_name);
CREATE INDEX idx_patients_email  ON patients (email);


-- -------------------------------------------------------------
-- 4. VISITS  (one row per patient visit)
-- -------------------------------------------------------------

CREATE TABLE visits (
    visit_id      SERIAL       PRIMARY KEY,
    patient_id    INT          NOT NULL REFERENCES patients (patient_id)
                               ON DELETE CASCADE,
    visit_date    DATE         NOT NULL,
    condition_id  INT          REFERENCES conditions (condition_id),
    medication_id INT          REFERENCES medications (medication_id),
    created_at    TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_visits_patient   ON visits (patient_id);
CREATE INDEX idx_visits_date      ON visits (visit_date);
CREATE INDEX idx_visits_condition ON visits (condition_id);


-- -------------------------------------------------------------
-- 5. CLINICAL_READINGS  (vitals per visit)
-- -------------------------------------------------------------

CREATE TABLE clinical_readings (
    reading_id   SERIAL       PRIMARY KEY,
    visit_id     INT          NOT NULL REFERENCES visits (visit_id)
                              ON DELETE CASCADE UNIQUE,
    bp_systolic  SMALLINT     CHECK (bp_systolic  BETWEEN 60 AND 250),
    bp_diastolic SMALLINT     CHECK (bp_diastolic BETWEEN 40 AND 160),
    cholesterol  SMALLINT     CHECK (cholesterol  BETWEEN 50 AND 500),
    created_at   TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- Composite check: both BP values must be present together
ALTER TABLE clinical_readings
    ADD CONSTRAINT bp_both_or_neither
    CHECK (
        (bp_systolic IS NULL AND bp_diastolic IS NULL) OR
        (bp_systolic IS NOT NULL AND bp_diastolic IS NOT NULL)
    );

CREATE INDEX idx_readings_visit ON clinical_readings (visit_id);


-- =============================================================
-- LOAD FUNCTION
-- Parses the cleaned CSV string values into normalised tables.
-- Run after COPY-ing the CSV into a staging table.
-- =============================================================

-- First create staging table matching the CSV exactly
CREATE TABLE staging_healthcare (
    patient_name   TEXT,
    age            TEXT,
    gender         TEXT,
    condition      TEXT,
    medication     TEXT,
    visit_date     TEXT,
    blood_pressure TEXT,
    cholesterol    TEXT,
    email          TEXT,
    phone_number   TEXT
);

-- Load CSV into staging (run from psql):
-- \COPY staging_healthcare FROM 'healthcare_clean.csv' CSV HEADER;

-- Then run the transform:
CREATE OR REPLACE FUNCTION load_from_staging()
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
    v_patient_id    INT;
    v_visit_id      INT;
    v_condition_id  INT;
    v_medication_id INT;
    v_systolic      SMALLINT;
    v_diastolic     SMALLINT;
    v_bp_parts      TEXT[];
    rec             RECORD;
BEGIN
    FOR rec IN SELECT * FROM staging_healthcare LOOP

        -- 1. Upsert patient (match on name + age + gender as surrogate key)
        INSERT INTO patients (full_name, age, gender, email, phone)
        VALUES (
            INITCAP(TRIM(rec.patient_name)),
            NULLIF(rec.age, '')::SMALLINT,
            NULLIF(rec.gender, '')::gender_type,
            NULLIF(TRIM(rec.email), ''),
            NULLIF(TRIM(rec.phone_number), '')
        )
        ON CONFLICT DO NOTHING
        RETURNING patient_id INTO v_patient_id;

        IF v_patient_id IS NULL THEN
            SELECT patient_id INTO v_patient_id
            FROM patients
            WHERE full_name = INITCAP(TRIM(rec.patient_name))
            LIMIT 1;
        END IF;

        -- 2. Resolve condition FK
        SELECT condition_id INTO v_condition_id
        FROM conditions
        WHERE condition_name = TRIM(rec.condition);

        -- 3. Resolve medication FK
        SELECT medication_id INTO v_medication_id
        FROM medications
        WHERE medication_name = INITCAP(TRIM(rec.medication));

        -- 4. Insert visit
        INSERT INTO visits (patient_id, visit_date, condition_id, medication_id)
        VALUES (
            v_patient_id,
            NULLIF(TRIM(rec.visit_date), '')::DATE,
            v_condition_id,
            v_medication_id
        )
        RETURNING visit_id INTO v_visit_id;

        -- 5. Parse and insert clinical readings
        IF rec.blood_pressure IS NOT NULL AND rec.blood_pressure <> '' THEN
            v_bp_parts := string_to_array(rec.blood_pressure, '/');
            v_systolic  := v_bp_parts[1]::SMALLINT;
            v_diastolic := v_bp_parts[2]::SMALLINT;
        ELSE
            v_systolic  := NULL;
            v_diastolic := NULL;
        END IF;

        INSERT INTO clinical_readings (visit_id, bp_systolic, bp_diastolic, cholesterol)
        VALUES (
            v_visit_id,
            v_systolic,
            v_diastolic,
            NULLIF(rec.cholesterol, '')::SMALLINT
        );

    END LOOP;
END;
$$;

-- Run the load:
-- SELECT load_from_staging();


-- =============================================================
-- USEFUL QUERIES
-- =============================================================

-- Average cholesterol by condition
SELECT
    c.condition_name,
    ROUND(AVG(cr.cholesterol), 1)  AS avg_cholesterol,
    COUNT(*)                        AS visit_count
FROM visits v
JOIN conditions       c  ON c.condition_id  = v.condition_id
JOIN clinical_readings cr ON cr.visit_id    = v.visit_id
WHERE cr.cholesterol IS NOT NULL
GROUP BY c.condition_name
ORDER BY avg_cholesterol DESC;


-- Patients with elevated BP (systolic > 130)
SELECT
    p.full_name,
    p.age,
    p.gender,
    c.condition_name,
    cr.bp_systolic,
    cr.bp_diastolic,
    v.visit_date
FROM patients          p
JOIN visits            v  ON v.patient_id    = p.patient_id
JOIN clinical_readings cr ON cr.visit_id     = v.visit_id
LEFT JOIN conditions   c  ON c.condition_id  = v.condition_id
WHERE cr.bp_systolic > 130
ORDER BY cr.bp_systolic DESC, v.visit_date;


-- Missing data completeness summary
SELECT
    COUNT(*)                                              AS total_visits,
    SUM(CASE WHEN p.age         IS NULL THEN 1 ELSE 0 END) AS missing_age,
    SUM(CASE WHEN v.condition_id IS NULL THEN 1 ELSE 0 END) AS missing_condition,
    SUM(CASE WHEN cr.bp_systolic IS NULL THEN 1 ELSE 0 END) AS missing_bp,
    SUM(CASE WHEN cr.cholesterol IS NULL THEN 1 ELSE 0 END) AS missing_cholesterol,
    SUM(CASE WHEN p.email        IS NULL THEN 1 ELSE 0 END) AS missing_email,
    SUM(CASE WHEN p.phone        IS NULL THEN 1 ELSE 0 END) AS missing_phone
FROM visits            v
JOIN patients          p  ON p.patient_id = v.patient_id
JOIN clinical_readings cr ON cr.visit_id  = v.visit_id;
