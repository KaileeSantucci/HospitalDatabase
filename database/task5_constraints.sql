-- =====================================================================
-- Task 5: Enforce Data Integrity (constraints and triggers)
-- Run order: schema.sql -> constraints.sql -> task5_constraints.sql -> task4_import.py
--
-- Rules that a single-row CHECK or a FOREIGN KEY can express are added as
-- ordinary constraints. Rules that compare a row with another table
-- (e.g. "a procedure happens during its admission") are enforced with
-- triggers. Rules that can only be judged once a whole admission has been
-- loaded (e.g. "every completed admission has a primary diagnosis") use a
-- DEFERRED constraint trigger, which runs at COMMIT. The import in
-- task4_import.py is one transaction, so admissions and their diagnoses are
-- both present when the deferred check runs.
-- This script is safe to run more than once.
-- =====================================================================


-- ---------------------------------------------------------------------
-- Part 1: extra ordinary constraints
-- ---------------------------------------------------------------------

-- Discharge must be strictly AFTER admission, and unit exit strictly AFTER
-- unit entry. schema.sql allowed equal times (>=), which would accept a
-- zero-length admission or unit stay. The original unnamed checks are found
-- by their definition and replaced with named, strict versions.
DO $$
DECLARE
    old_name TEXT;
BEGIN
    FOR old_name IN
        SELECT conname FROM pg_constraint
        WHERE conrelid = 'admissions'::regclass AND contype = 'c'
          AND pg_get_constraintdef(oid) LIKE '%discharge_datetime >= admission_datetime%'
    LOOP
        EXECUTE format('ALTER TABLE Admissions DROP CONSTRAINT %I', old_name);
    END LOOP;

    FOR old_name IN
        SELECT conname FROM pg_constraint
        WHERE conrelid = 'unitstays'::regclass AND contype = 'c'
          AND pg_get_constraintdef(oid) LIKE '%exit_datetime >= entry_datetime%'
    LOOP
        EXECUTE format('ALTER TABLE UnitStays DROP CONSTRAINT %I', old_name);
    END LOOP;
END;
$$;

ALTER TABLE Admissions DROP CONSTRAINT IF EXISTS chk_discharge_after_admission;
ALTER TABLE Admissions ADD CONSTRAINT chk_discharge_after_admission
    CHECK (discharge_datetime IS NULL OR discharge_datetime > admission_datetime);

ALTER TABLE UnitStays DROP CONSTRAINT IF EXISTS chk_exit_after_entry;
ALTER TABLE UnitStays ADD CONSTRAINT chk_exit_after_entry
    CHECK (exit_datetime IS NULL OR exit_datetime > entry_datetime);

-- ICD-9 codes are strings in one of the three valid ICD-9-CM shapes:
-- 3 digits (+ up to 2 decimals), V + 2 digits, or E + 3 digits.
ALTER TABLE ICD9Dictionary DROP CONSTRAINT IF EXISTS chk_icd9_code_format;
ALTER TABLE ICD9Dictionary ADD CONSTRAINT chk_icd9_code_format
    CHECK (icd9_code ~ '^([0-9]{3}(\.[0-9]{1,2})?|V[0-9]{2}(\.[0-9]{1,2})?|E[0-9]{3}(\.[0-9])?)$');

ALTER TABLE ICD9Dictionary DROP CONSTRAINT IF EXISTS chk_icd9_title_not_blank;
ALTER TABLE ICD9Dictionary ADD CONSTRAINT chk_icd9_title_not_blank
    CHECK (btrim(official_title) <> '');

-- A deceased patient must have a time of death (the schema only checked
-- the opposite direction: Alive -> no death time).
ALTER TABLE Patients DROP CONSTRAINT IF EXISTS chk_deceased_has_death_time;
ALTER TABLE Patients ADD CONSTRAINT chk_deceased_has_death_time
    CHECK (life_status <> 'Deceased' OR death_datetime IS NOT NULL);

-- Gender uses the standardized values produced by Task 2.
ALTER TABLE Patients DROP CONSTRAINT IF EXISTS chk_gender_domain;
ALTER TABLE Patients ADD CONSTRAINT chk_gender_domain
    CHECK (gender IS NULL OR gender IN ('Female', 'Male', 'Other'));

-- Death cannot happen before birth.
ALTER TABLE Patients DROP CONSTRAINT IF EXISTS chk_death_after_birth;
ALTER TABLE Patients ADD CONSTRAINT chk_death_after_birth
    CHECK (death_datetime IS NULL OR death_datetime::date >= date_of_birth);

-- Triage measurements must be physically plausible (same ranges Task 2 used).
ALTER TABLE TriageAssessments DROP CONSTRAINT IF EXISTS chk_triage_ranges;
ALTER TABLE TriageAssessments ADD CONSTRAINT chk_triage_ranges CHECK (
        (heart_rate        IS NULL OR heart_rate        BETWEEN 20 AND 250)
    AND (respiratory_rate  IS NULL OR respiratory_rate  BETWEEN 5  AND 60)
    AND (body_temperature  IS NULL OR body_temperature  BETWEEN 30 AND 45)
    AND (oxygen_saturation IS NULL OR oxygen_saturation BETWEEN 50 AND 100));

-- The mapping table must point to a real patient created from that same
-- source record (enforced with a composite FK).
-- (the FK is dropped first because it depends on the UNIQUE constraint)
ALTER TABLE PatientSourceMapping DROP CONSTRAINT IF EXISTS fk_mapping_patient_source;
ALTER TABLE Patients DROP CONSTRAINT IF EXISTS unique_patient_source;
ALTER TABLE Patients ADD CONSTRAINT unique_patient_source
    UNIQUE (patient_id, source_code);
ALTER TABLE PatientSourceMapping ADD CONSTRAINT fk_mapping_patient_source
    FOREIGN KEY (patient_id, source_code) REFERENCES Patients(patient_id, source_code);


-- ---------------------------------------------------------------------
-- Part 2: event must fall inside its admission period
-- One generic function, reused for every table that has admission_id and
-- an event timestamp. TG_ARGV[0] = name of the timestamp column.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_event_within_admission() RETURNS trigger AS $$
DECLARE
    event_time  TIMESTAMP := (to_jsonb(NEW) ->> TG_ARGV[0])::TIMESTAMP;
    adm_start   TIMESTAMP;
    adm_end     TIMESTAMP;
BEGIN
    IF event_time IS NULL THEN
        RETURN NEW;  -- NOT NULL rules are handled by the column definition
    END IF;

    SELECT admission_datetime, discharge_datetime
      INTO adm_start, adm_end
      FROM Admissions WHERE admission_id = NEW.admission_id;

    IF NOT FOUND THEN
        RETURN NEW;  -- the foreign key reports the missing admission
    END IF;

    IF event_time < adm_start OR (adm_end IS NOT NULL AND event_time > adm_end) THEN
        RAISE EXCEPTION '%.% = % is outside admission % (% to %)',
            TG_TABLE_NAME, TG_ARGV[0], event_time, NEW.admission_id,
            adm_start, COALESCE(adm_end::TEXT, 'open')
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_diagnosis_in_admission ON Diagnosis;
CREATE TRIGGER trg_diagnosis_in_admission BEFORE INSERT OR UPDATE ON Diagnosis
    FOR EACH ROW EXECUTE FUNCTION trg_event_within_admission('diagnosis_datetime');

DROP TRIGGER IF EXISTS trg_triage_in_admission ON TriageAssessments;
CREATE TRIGGER trg_triage_in_admission BEFORE INSERT OR UPDATE ON TriageAssessments
    FOR EACH ROW EXECUTE FUNCTION trg_event_within_admission('assessment_datetime');

DROP TRIGGER IF EXISTS trg_note_in_admission ON ClinicalNotes;
CREATE TRIGGER trg_note_in_admission BEFORE INSERT OR UPDATE ON ClinicalNotes
    FOR EACH ROW EXECUTE FUNCTION trg_event_within_admission('note_datetime');

DROP TRIGGER IF EXISTS trg_order_in_admission ON DiagnosticOrders;
CREATE TRIGGER trg_order_in_admission BEFORE INSERT OR UPDATE ON DiagnosticOrders
    FOR EACH ROW EXECUTE FUNCTION trg_event_within_admission('request_datetime');

DROP TRIGGER IF EXISTS trg_radiology_in_admission ON RadiologyExaminations;
CREATE TRIGGER trg_radiology_in_admission BEFORE INSERT OR UPDATE ON RadiologyExaminations
    FOR EACH ROW EXECUTE FUNCTION trg_event_within_admission('exam_datetime');

DROP TRIGGER IF EXISTS trg_surgery_in_admission ON SurgicalProcedures;
CREATE TRIGGER trg_surgery_in_admission BEFORE INSERT OR UPDATE ON SurgicalProcedures
    FOR EACH ROW EXECUTE FUNCTION trg_event_within_admission('procedure_datetime');

-- Unit stays: entry AND exit must both be inside the admission.
DROP TRIGGER IF EXISTS trg_unitstay_entry_in_admission ON UnitStays;
CREATE TRIGGER trg_unitstay_entry_in_admission BEFORE INSERT OR UPDATE ON UnitStays
    FOR EACH ROW EXECUTE FUNCTION trg_event_within_admission('entry_datetime');
DROP TRIGGER IF EXISTS trg_unitstay_exit_in_admission ON UnitStays;
CREATE TRIGGER trg_unitstay_exit_in_admission BEFORE INSERT OR UPDATE ON UnitStays
    FOR EACH ROW EXECUTE FUNCTION trg_event_within_admission('exit_datetime');


-- ---------------------------------------------------------------------
-- Part 3: diagnostic examinations have no admission_id of their own;
-- they reach the admission through their order. An exam must happen
-- after it was ordered and inside the order's admission.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_exam_within_order_admission() RETURNS trigger AS $$
DECLARE
    ordered_at TIMESTAMP;
    adm_start  TIMESTAMP;
    adm_end    TIMESTAMP;
BEGIN
    IF NEW.exam_datetime IS NULL THEN
        RETURN NEW;
    END IF;

    SELECT o.request_datetime, a.admission_datetime, a.discharge_datetime
      INTO ordered_at, adm_start, adm_end
      FROM DiagnosticOrders o JOIN Admissions a ON a.admission_id = o.admission_id
     WHERE o.order_id = NEW.order_id;

    IF NOT FOUND THEN
        RETURN NEW;
    END IF;

    IF NEW.exam_datetime < ordered_at THEN
        RAISE EXCEPTION 'Examination % at % happens before its order % (%)',
            NEW.exam_id, NEW.exam_datetime, NEW.order_id, ordered_at
            USING ERRCODE = 'check_violation';
    END IF;

    IF NEW.exam_datetime < adm_start OR (adm_end IS NOT NULL AND NEW.exam_datetime > adm_end) THEN
        RAISE EXCEPTION 'Examination % at % is outside its admission (% to %)',
            NEW.exam_id, NEW.exam_datetime, adm_start, COALESCE(adm_end::TEXT, 'open')
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_exam_in_admission ON DiagnosticExaminations;
CREATE TRIGGER trg_exam_in_admission BEFORE INSERT OR UPDATE ON DiagnosticExaminations
    FOR EACH ROW EXECUTE FUNCTION trg_exam_within_order_admission();


-- A radiology report cannot be written before the examination it describes.
CREATE OR REPLACE FUNCTION trg_report_after_exam() RETURNS trigger AS $$
DECLARE
    examined_at TIMESTAMP;
BEGIN
    SELECT exam_datetime INTO examined_at
      FROM RadiologyExaminations WHERE radiology_exam_id = NEW.radiology_exam_id;

    IF FOUND AND NEW.report_datetime < examined_at THEN
        RAISE EXCEPTION 'Report % at % is before radiology exam % (%)',
            NEW.report_id, NEW.report_datetime, NEW.radiology_exam_id, examined_at
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_report_after_exam ON RadiologyReports;
CREATE TRIGGER trg_report_after_exam BEFORE INSERT OR UPDATE ON RadiologyReports
    FOR EACH ROW EXECUTE FUNCTION trg_report_after_exam();


-- ---------------------------------------------------------------------
-- Part 4: discharge information agrees with admission status
--   * a discharge record may only exist for a completed admission
--   * its discharge time must equal the admission's discharge time
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_discharge_matches_admission() RETURNS trigger AS $$
DECLARE
    adm_end    TIMESTAMP;
    adm_status VARCHAR(20);
BEGIN
    SELECT discharge_datetime, final_status INTO adm_end, adm_status
      FROM Admissions WHERE admission_id = NEW.admission_id;

    IF NOT FOUND THEN
        RETURN NEW;
    END IF;

    IF adm_end IS NULL OR adm_status IS NULL THEN
        RAISE EXCEPTION 'Discharge record % belongs to admission % which is still open',
            NEW.discharge_id, NEW.admission_id USING ERRCODE = 'check_violation';
    END IF;

    IF NEW.discharge_datetime <> adm_end THEN
        RAISE EXCEPTION 'Discharge record % time % differs from admission % discharge time %',
            NEW.discharge_id, NEW.discharge_datetime, NEW.admission_id, adm_end
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_discharge_matches_admission ON DischargeRecords;
CREATE TRIGGER trg_discharge_matches_admission BEFORE INSERT OR UPDATE ON DischargeRecords
    FOR EACH ROW EXECUTE FUNCTION trg_discharge_matches_admission();


-- A 'Deceased' admission must belong to a patient recorded as Deceased,
-- and the patient's death time must be within that admission.
CREATE OR REPLACE FUNCTION trg_deceased_admission_matches_patient() RETURNS trigger AS $$
DECLARE
    p_status VARCHAR(12);
    p_death  TIMESTAMP;
BEGIN
    IF NEW.final_status IS DISTINCT FROM 'Deceased' THEN
        RETURN NEW;
    END IF;

    SELECT life_status, death_datetime INTO p_status, p_death
      FROM Patients WHERE patient_id = NEW.patient_id;

    IF NOT FOUND THEN
        RETURN NEW;
    END IF;

    IF p_status <> 'Deceased'
       OR p_death < NEW.admission_datetime
       OR p_death > NEW.discharge_datetime THEN
        RAISE EXCEPTION 'Admission % is Deceased but patient % is % (death time %)',
            NEW.admission_id, NEW.patient_id, p_status, p_death
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_deceased_admission_matches_patient ON Admissions;
CREATE TRIGGER trg_deceased_admission_matches_patient BEFORE INSERT OR UPDATE ON Admissions
    FOR EACH ROW EXECUTE FUNCTION trg_deceased_admission_matches_patient();


-- ---------------------------------------------------------------------
-- Part 5: every completed admission has at least one Primary diagnosis.
-- Checked at COMMIT (deferred) because diagnoses are loaded after
-- admissions in the same transaction.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_completed_admission_has_primary() RETURNS trigger AS $$
DECLARE
    adm_id INTEGER;
BEGIN
    IF TG_TABLE_NAME = 'admissions' THEN
        adm_id := NEW.admission_id;
    ELSE
        adm_id := OLD.admission_id;  -- a diagnosis was deleted or changed
    END IF;

    IF EXISTS (SELECT 1 FROM Admissions a
                WHERE a.admission_id = adm_id
                  AND a.discharge_datetime IS NOT NULL
                  AND NOT EXISTS (SELECT 1 FROM Diagnosis d
                                   WHERE d.admission_id = a.admission_id
                                     AND d.diagnosis_type = 'Primary')) THEN
        RAISE EXCEPTION 'Completed admission % has no Primary ICD-9 diagnosis', adm_id
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_admission_primary_dx ON Admissions;
CREATE CONSTRAINT TRIGGER trg_admission_primary_dx
    AFTER INSERT OR UPDATE ON Admissions
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW EXECUTE FUNCTION trg_completed_admission_has_primary();

DROP TRIGGER IF EXISTS trg_diagnosis_primary_dx ON Diagnosis;
CREATE CONSTRAINT TRIGGER trg_diagnosis_primary_dx
    AFTER UPDATE OR DELETE ON Diagnosis
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW EXECUTE FUNCTION trg_completed_admission_has_primary();
