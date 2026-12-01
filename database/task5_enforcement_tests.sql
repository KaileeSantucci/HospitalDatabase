-- =====================================================================
-- Task 5: Enforcement tests
-- Each test (28 in total) tries to insert or change a row that breaks one rule and
-- expects the database to REJECT it. Prints PASS when the database
-- refuses the bad row and FAIL when it accepts it.
-- Everything runs inside one transaction that is rolled back at the end,
-- so the imported data is never changed.
--     psql -d hospital_phase2_db -f task5_enforcement_tests.sql
-- =====================================================================
BEGIN;

-- A small helper: run one statement, report PASS if it is rejected.
CREATE OR REPLACE FUNCTION pg_temp.expect_reject(test_name TEXT, stmt TEXT)
RETURNS TEXT AS $$
BEGIN
    EXECUTE stmt;
    RETURN 'FAIL  ' || test_name || '  (bad row was accepted)';
EXCEPTION
    WHEN check_violation OR foreign_key_violation OR not_null_violation OR unique_violation THEN
        RETURN 'PASS  ' || test_name || '  -> ' || SQLERRM;
END;
$$ LANGUAGE plpgsql;

-- Test fixtures: one patient, one completed admission with a primary
-- diagnosis, and one order. High IDs so they never clash with real data.
INSERT INTO Patients (patient_id, first_name, last_name, date_of_birth, gender, address,
                      telephone_number, health_insurance_number, life_status, source_code, source_record_id)
VALUES (990001, 'Test', 'Patient', DATE '1980-01-01', 'Other', '1 Test St', '555-0000',
        'TEST00000001', 'Alive', 'A', 'TEST-P1');

INSERT INTO Admissions (admission_id, patient_id, admission_datetime, admission_type,
                        discharge_datetime, final_status, source_code, source_record_id)
VALUES (990001, 990001, TIMESTAMP '2023-01-10 08:00', 'urgent',
        TIMESTAMP '2023-01-15 12:00', 'Discharged', 'A', 'TEST-A1');

INSERT INTO Diagnosis (diagnosis_id, patient_id, admission_id, icd9_code, diagnosis_datetime,
                       diagnosis_type, diagnosing_physician, source_code, source_record_id)
VALUES (990001, 990001, 990001, '401.9', TIMESTAMP '2023-01-10 09:00', 'Primary', 'Dr Test', 'A', 'TEST-D1');

INSERT INTO DiagnosticOrders (order_id, admission_id, requesting_physician, requested_examination,
                              request_datetime, priority, order_status, source_code, source_record_id)
VALUES (990001, 990001, 'Dr Test', 'Blood test', TIMESTAMP '2023-01-11 10:00', 'High', 'Completed', 'A', 'TEST-O1');

-- Make the deferred "primary diagnosis" check run now for the fixtures.
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;

SELECT result FROM (VALUES

-- R1 primary keys
 (pg_temp.expect_reject('R1  duplicate primary key',
   $q$INSERT INTO Sources VALUES ('A', 'X', 'X', 'X', 0)$q$)),
 (pg_temp.expect_reject('R1  null primary key',
   $q$INSERT INTO ICD9Dictionary (icd9_code, official_title) VALUES (NULL, 'x')$q$)),

-- R2 / R3 / R4 foreign keys
 (pg_temp.expect_reject('R3  admission for a patient that does not exist',
   $q$INSERT INTO Admissions (patient_id, admission_datetime, admission_type, source_code, source_record_id)
      VALUES (999999999, now(), 'urgent', 'A', 'TEST-BAD')$q$)),
 (pg_temp.expect_reject('R4  diagnosis for an admission that does not exist',
   $q$INSERT INTO Diagnosis (patient_id, admission_id, icd9_code, diagnosis_datetime, diagnosis_type, diagnosing_physician, source_code, source_record_id)
      VALUES (990001, 999999999, '401.9', now(), 'Secondary', 'Dr', 'A', 'TEST-BAD')$q$)),
 (pg_temp.expect_reject('R4  diagnosis with an ICD-9 code not in the dictionary',
   $q$INSERT INTO Diagnosis (patient_id, admission_id, icd9_code, diagnosis_datetime, diagnosis_type, diagnosing_physician, source_code, source_record_id)
      VALUES (990001, 990001, '999.99', TIMESTAMP '2023-01-11 09:00', 'Secondary', 'Dr', 'A', 'TEST-BAD')$q$)),
 (pg_temp.expect_reject('R4  ICD-9 code in an invalid format',
   $q$INSERT INTO ICD9Dictionary (icd9_code, official_title) VALUES ('4019', 'bad format')$q$)),

-- R5 patient and admission identifiers agree
 (pg_temp.expect_reject('R5  diagnosis patient differs from admission patient',
   $q$INSERT INTO Diagnosis (patient_id, admission_id, icd9_code, diagnosis_datetime, diagnosis_type, diagnosing_physician, source_code, source_record_id)
      VALUES (1, 990001, '401.9', TIMESTAMP '2023-01-11 09:00', 'Secondary', 'Dr', 'A', 'TEST-BAD')$q$)),

-- R6 discharge after admission
 (pg_temp.expect_reject('R6  discharge before admission',
   $q$UPDATE Admissions SET discharge_datetime = TIMESTAMP '2023-01-01 00:00' WHERE admission_id = 990001$q$)),
 (pg_temp.expect_reject('R6  discharge at the same moment as admission (zero length)',
   $q$UPDATE Admissions SET discharge_datetime = admission_datetime WHERE admission_id = 990001$q$)),

-- R7 unit exit after entry
 (pg_temp.expect_reject('R7  unit exit before entry',
   $q$INSERT INTO UnitStays (admission_id, unit_type, entry_datetime, exit_datetime, responsible_physician, source_code, source_record_id)
      VALUES (990001, 'ICU', TIMESTAMP '2023-01-12 10:00', TIMESTAMP '2023-01-11 10:00', 'Dr', 'A', 'TEST-BAD')$q$)),
 (pg_temp.expect_reject('R7  unit exit at the same moment as entry (zero length)',
   $q$INSERT INTO UnitStays (admission_id, unit_type, entry_datetime, exit_datetime, responsible_physician, source_code, source_record_id)
      VALUES (990001, 'ICU', TIMESTAMP '2023-01-12 10:00', TIMESTAMP '2023-01-12 10:00', 'Dr', 'A', 'TEST-BAD')$q$)),
 (pg_temp.expect_reject('R7  unit stay ending after the admission ended',
   $q$INSERT INTO UnitStays (admission_id, unit_type, entry_datetime, exit_datetime, responsible_physician, source_code, source_record_id)
      VALUES (990001, 'ICU', TIMESTAMP '2023-01-12 10:00', TIMESTAMP '2023-02-01 10:00', 'Dr', 'A', 'TEST-BAD')$q$)),

-- R8 examinations and procedures inside the admission
 (pg_temp.expect_reject('R8  surgery after discharge',
   $q$INSERT INTO SurgicalProcedures (admission_id, procedure_name, procedure_datetime, surgeon, source_code, source_record_id)
      VALUES (990001, 'Test surgery', TIMESTAMP '2023-03-01 10:00', 'Dr', 'A', 'TEST-BAD')$q$)),
 (pg_temp.expect_reject('R8  radiology exam before admission',
   $q$INSERT INTO RadiologyExaminations (admission_id, order_id, exam_type, exam_datetime, body_area, referring_physician, radiology_technician, exam_status, source_code, source_record_id)
      VALUES (990001, 990001, 'X-ray', TIMESTAMP '2022-12-01 10:00', 'Chest', 'Dr', 'Tech', 'Completed', 'A', 'TEST-BAD')$q$)),
 (pg_temp.expect_reject('R8  diagnostic exam before it was ordered',
   $q$INSERT INTO DiagnosticExaminations (order_id, exam_type, exam_datetime, performed_by, exam_status, source_code, source_record_id)
      VALUES (990001, 'Blood test', TIMESTAMP '2023-01-10 09:00', 'Tech', 'Completed', 'A', 'TEST-BAD')$q$)),
 (pg_temp.expect_reject('R8  clinical note after discharge',
   $q$INSERT INTO ClinicalNotes (admission_id, note_datetime, author_physician, note_type, source_code, source_record_id)
      VALUES (990001, TIMESTAMP '2023-06-01 10:00', 'Dr', 'Progress', 'A', 'TEST-BAD')$q$)),

-- R10 discharge information agrees with admission status
 (pg_temp.expect_reject('R10 discharge record time differs from admission discharge',
   $q$INSERT INTO DischargeRecords (admission_id, discharge_datetime, responsible_physician, source_code, source_record_id)
      VALUES (990001, TIMESTAMP '2023-01-14 12:00', 'Dr', 'A', 'TEST-BAD')$q$)),
 (pg_temp.expect_reject('R10 final status without a discharge time',
   $q$UPDATE Admissions SET discharge_datetime = NULL WHERE admission_id = 990001$q$)),
 (pg_temp.expect_reject('R10 Deceased admission for a living patient',
   $q$UPDATE Admissions SET final_status = 'Deceased' WHERE admission_id = 990001$q$)),
 (pg_temp.expect_reject('R10 Deceased patient without a death time',
   $q$UPDATE Patients SET life_status = 'Deceased' WHERE patient_id = 990001$q$)),

-- R11 required values and categorical domains
 (pg_temp.expect_reject('R11 missing required value (first_name)',
   $q$UPDATE Patients SET first_name = NULL WHERE patient_id = 990001$q$)),
 (pg_temp.expect_reject('R11 admission type outside domain',
   $q$UPDATE Admissions SET admission_type = 'ER' WHERE admission_id = 990001$q$)),
 (pg_temp.expect_reject('R11 triage priority outside domain',
   $q$INSERT INTO TriageAssessments (admission_id, assessment_datetime, triage_nurse, priority_level, source_code, source_record_id)
      VALUES (990001, TIMESTAMP '2023-01-10 08:30', 'Nurse', 'p1', 'A', 'TEST-BAD')$q$)),
 (pg_temp.expect_reject('R11 heart rate outside plausible range',
   $q$INSERT INTO TriageAssessments (admission_id, assessment_datetime, triage_nurse, priority_level, heart_rate, source_code, source_record_id)
      VALUES (990001, TIMESTAMP '2023-01-10 08:30', 'Nurse', 'High', 900, 'A', 'TEST-BAD')$q$)),
 (pg_temp.expect_reject('R11 pain level outside 0-10',
   $q$INSERT INTO TriageAssessments (admission_id, assessment_datetime, triage_nurse, priority_level, pain_level, source_code, source_record_id)
      VALUES (990001, TIMESTAMP '2023-01-10 08:30', 'Nurse', 'High', 14, 'A', 'TEST-BAD')$q$)),

-- Traceability: the same source record cannot be imported twice
 (pg_temp.expect_reject('6.2 same source record imported twice',
   $q$INSERT INTO Admissions (patient_id, admission_datetime, admission_type, source_code, source_record_id)
      VALUES (990001, now(), 'urgent', 'A', 'TEST-A1')$q$))
) AS t(result);


-- R9 (deferred check): a completed admission with no Primary diagnosis
-- is rejected when the transaction commits. SET CONSTRAINTS ... IMMEDIATE
-- forces the deferred check to run now so the test can see it.
CREATE OR REPLACE FUNCTION pg_temp.test_primary_dx() RETURNS TEXT AS $$
BEGIN
    INSERT INTO Admissions (admission_id, patient_id, admission_datetime, admission_type,
                            discharge_datetime, final_status, source_code, source_record_id)
    VALUES (990002, 990001, TIMESTAMP '2023-02-10 08:00', 'urgent',
            TIMESTAMP '2023-02-12 08:00', 'Discharged', 'A', 'TEST-A2');
    SET CONSTRAINTS trg_admission_primary_dx IMMEDIATE;
    RETURN 'FAIL  R9  completed admission without a Primary diagnosis  (accepted)';
EXCEPTION WHEN check_violation THEN
    RETURN 'PASS  R9  completed admission without a Primary diagnosis  -> ' || SQLERRM;
END;
$$ LANGUAGE plpgsql;
SELECT pg_temp.test_primary_dx() AS result;
SET CONSTRAINTS ALL DEFERRED;

CREATE OR REPLACE FUNCTION pg_temp.test_delete_primary() RETURNS TEXT AS $$
BEGIN
    DELETE FROM Diagnosis WHERE diagnosis_id = 990001;
    SET CONSTRAINTS trg_diagnosis_primary_dx IMMEDIATE;
    RETURN 'FAIL  R9  deleting the only Primary diagnosis  (accepted)';
EXCEPTION WHEN check_violation THEN
    RETURN 'PASS  R9  deleting the only Primary diagnosis  -> ' || SQLERRM;
END;
$$ LANGUAGE plpgsql;
SELECT pg_temp.test_delete_primary() AS result;

-- A valid row is still accepted (the rules do not block good data).
INSERT INTO SurgicalProcedures (admission_id, procedure_name, procedure_datetime, surgeon, source_code, source_record_id)
VALUES (990001, 'Valid surgery', TIMESTAMP '2023-01-12 10:00', 'Dr', 'A', 'TEST-OK');
SELECT 'PASS  control: a valid in-admission surgery is accepted' AS result;

ROLLBACK;  -- remove every test row
