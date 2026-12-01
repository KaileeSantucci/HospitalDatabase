-- =====================================================================
-- Task 6: Demonstrate the Integrated Database
-- Run after task4_import.py (run_all.py runs it automatically):
--     psql -d hospital_phase2_db -f task6_queries.sql
--
-- Each result is preceded by a one-row "section" label so the output
-- reads in order. Counts distinguish SOURCE-RECORD counts (rows that came
-- from a source) from DISTINCT INTEGRATED-ENTITY counts (entities after
-- deduplication). No records were merged during integration (no two
-- source patients shared a health insurance number), so the two counts
-- are equal; both are shown so this is visible rather than assumed.
-- The 20 Phase 1 queries are rerun in task6_phase1_queries.sql.
-- =====================================================================


-- =====================================================================
-- 1. Integrated patient and admission counts by source and continent
-- =====================================================================
SELECT '1. Patient and admission counts by source and continent' AS section;

SELECT s.source_code,
       s.continent,
       s.city,
       s.file_format,
       (SELECT COUNT(*) FROM PatientSourceMapping m
         WHERE m.source_code = s.source_code)                       AS patient_source_records,
       (SELECT COUNT(DISTINCT m.patient_id) FROM PatientSourceMapping m
         WHERE m.source_code = s.source_code)                       AS distinct_integrated_patients,
       (SELECT COUNT(*) FROM Admissions a
         WHERE a.source_code = s.source_code)                       AS admission_source_records,
       (SELECT COUNT(DISTINCT a.admission_id) FROM Admissions a
         WHERE a.source_code = s.source_code)                       AS distinct_integrated_admissions
FROM Sources s
ORDER BY s.source_code;

-- Totals across all four sources. If patients had been merged, the
-- distinct count would be lower than the source-record count.
SELECT (SELECT COUNT(*) FROM PatientSourceMapping)                 AS patient_source_records,
       (SELECT COUNT(DISTINCT patient_id) FROM PatientSourceMapping) AS distinct_integrated_patients,
       (SELECT COUNT(*) FROM Admissions)                           AS admission_source_records,
       (SELECT COUNT(DISTINCT admission_id) FROM Admissions)       AS distinct_integrated_admissions;

-- Reconciliation: raw records per source (from synthetic_raw/manifest.json,
-- identical allocation for every source) vs rows in the final database.
-- The difference is what Task 2 removed (duplicates + rejected records).
SELECT '1b. Raw source records vs integrated rows, by entity and source' AS section;

WITH raw(entity, raw_per_source) AS (
    VALUES ('patients', 800), ('admissions', 1300), ('diagnoses', 1500),
           ('triage_assessments', 700), ('unit_stays', 700), ('diagnostic_orders', 450),
           ('diagnostic_examinations', 250), ('radiology_examinations', 150),
           ('radiology_reports', 150), ('surgical_procedures', 100),
           ('clinical_notes', 500), ('discharge_records', 350)
),
integrated AS (
              SELECT 'patients' AS entity, source_code FROM Patients
    UNION ALL SELECT 'admissions', source_code FROM Admissions
    UNION ALL SELECT 'diagnoses', source_code FROM Diagnosis
    UNION ALL SELECT 'triage_assessments', source_code FROM TriageAssessments
    UNION ALL SELECT 'unit_stays', source_code FROM UnitStays
    UNION ALL SELECT 'diagnostic_orders', source_code FROM DiagnosticOrders
    UNION ALL SELECT 'diagnostic_examinations', source_code FROM DiagnosticExaminations
    UNION ALL SELECT 'radiology_examinations', source_code FROM RadiologyExaminations
    UNION ALL SELECT 'radiology_reports', source_code FROM RadiologyReports
    UNION ALL SELECT 'surgical_procedures', source_code FROM SurgicalProcedures
    UNION ALL SELECT 'clinical_notes', source_code FROM ClinicalNotes
    UNION ALL SELECT 'discharge_records', source_code FROM DischargeRecords
)
SELECT r.entity,
       r.raw_per_source * 4                                              AS raw_total,
       COUNT(*) FILTER (WHERE i.source_code = 'A')                       AS in_db_a,
       COUNT(*) FILTER (WHERE i.source_code = 'B')                       AS in_db_b,
       COUNT(*) FILTER (WHERE i.source_code = 'C')                       AS in_db_c,
       COUNT(*) FILTER (WHERE i.source_code = 'D')                       AS in_db_d,
       COUNT(i.source_code)                                              AS in_db_total,
       r.raw_per_source * 4 - COUNT(i.source_code)                       AS removed_by_cleaning
FROM raw r LEFT JOIN integrated i ON i.entity = r.entity
GROUP BY r.entity, r.raw_per_source
ORDER BY removed_by_cleaning DESC, r.entity;
-- The ICD-9 dictionary (50 entries per source, 200 raw) is stored once as a
-- shared reference table: 50 rows. The four copies were identical.


-- =====================================================================
-- 2. Admission counts by standardized admission type across continents
-- =====================================================================
SELECT '2. Admission counts by standardized admission type and continent' AS section;

SELECT a.admission_type,
       COUNT(*) FILTER (WHERE s.continent = 'North America') AS north_america,
       COUNT(*) FILTER (WHERE s.continent = 'Europe')        AS europe,
       COUNT(*) FILTER (WHERE s.continent = 'Asia')          AS asia,
       COUNT(*) FILTER (WHERE s.continent = 'Oceania')       AS oceania,
       COUNT(*)                                              AS all_continents
FROM Admissions a
JOIN Sources s ON s.source_code = a.source_code
GROUP BY a.admission_type
ORDER BY all_continents DESC;


-- =====================================================================
-- 3. Most frequently assigned primary ICD-9 diagnoses by continent
-- One row per continent: the most frequent primary code (ties would all be
-- listed), its share of that continent's primary diagnoses, and how far
-- ahead it is of the next most frequent code(s).
-- =====================================================================
SELECT '3. Most frequent primary ICD-9 diagnosis by continent' AS section;

WITH counts AS (
    SELECT s.continent, d.icd9_code, i.official_title, COUNT(*) AS primary_diagnoses,
           DENSE_RANK() OVER (PARTITION BY s.continent ORDER BY COUNT(*) DESC) AS rnk,
           SUM(COUNT(*)) OVER (PARTITION BY s.continent) AS continent_primaries
    FROM Diagnosis d
    JOIN Sources s        ON s.source_code = d.source_code
    JOIN ICD9Dictionary i ON i.icd9_code   = d.icd9_code
    WHERE d.diagnosis_type = 'Primary'
    GROUP BY s.continent, d.icd9_code, i.official_title
)
SELECT top.continent,
       top.icd9_code,
       top.official_title,
       top.primary_diagnoses,
       ROUND(100.0 * top.primary_diagnoses / top.continent_primaries, 1) AS pct_of_primaries,
       top.continent_primaries                                          AS all_primaries,
       (SELECT MAX(primary_diagnoses) FROM counts c
         WHERE c.continent = top.continent AND c.rnk = 2)               AS next_highest_count,
       (SELECT COUNT(*) FROM counts c
         WHERE c.continent = top.continent AND c.rnk = 2)               AS codes_tied_at_next
FROM counts top
WHERE top.rnk = 1
ORDER BY top.continent, top.icd9_code;

-- Same question across all four continents combined.
SELECT 'All continents' AS scope, d.icd9_code, i.official_title, COUNT(*) AS primary_diagnoses
FROM Diagnosis d JOIN ICD9Dictionary i ON i.icd9_code = d.icd9_code
WHERE d.diagnosis_type = 'Primary'
GROUP BY d.icd9_code, i.official_title
ORDER BY primary_diagnoses DESC, d.icd9_code
LIMIT 5;


-- =====================================================================
-- 4. Average completed admission duration by continent
-- "Completed" = has a discharge time. Durations are computed on UTC
-- timestamps, so time-zone differences between sources cannot distort them.
-- =====================================================================
SELECT '4. Average completed admission duration by continent' AS section;

SELECT * FROM (
    SELECT s.continent,
           COUNT(*)                                                         AS completed_admissions,
           JUSTIFY_HOURS(AVG(a.discharge_datetime - a.admission_datetime))  AS average_duration,
           ROUND(AVG(EXTRACT(EPOCH FROM a.discharge_datetime - a.admission_datetime)) / 86400, 2)
                                                                            AS average_days,
           MIN(a.discharge_datetime - a.admission_datetime)                 AS shortest,
           MAX(a.discharge_datetime - a.admission_datetime)                 AS longest
    FROM Admissions a
    JOIN Sources s ON s.source_code = a.source_code
    WHERE a.discharge_datetime IS NOT NULL
    GROUP BY s.continent
    UNION ALL
    SELECT 'All continents', COUNT(*),
           JUSTIFY_HOURS(AVG(discharge_datetime - admission_datetime)),
           ROUND(AVG(EXTRACT(EPOCH FROM discharge_datetime - admission_datetime)) / 86400, 2),
           MIN(discharge_datetime - admission_datetime),
           MAX(discharge_datetime - admission_datetime)
    FROM Admissions
    WHERE discharge_datetime IS NOT NULL
) durations
ORDER BY continent = 'All continents', continent;


-- =====================================================================
-- 5. Evidence that duplicate source identifiers were resolved correctly
-- =====================================================================
SELECT '5a. Local IDs that occur in more than one source, and how they were resolved' AS section;

-- Every source numbers its records from 1 (P00001, A00001, ...). A local
-- ID that appears in several sources must map to a DIFFERENT integrated ID
-- in each source: distinct_integrated_ids = sources_using_it.
SELECT entity,
       COUNT(*)                                                 AS local_ids_shared_by_sources,
       SUM(sources_using_it)                                    AS source_records_with_those_ids,
       SUM(distinct_integrated_ids)                             AS integrated_ids_assigned,
       COUNT(*) FILTER (WHERE distinct_integrated_ids <> sources_using_it) AS collisions_left
FROM (
              SELECT 'patients' AS entity, source_record_id,
                     COUNT(DISTINCT source_code) AS sources_using_it,
                     COUNT(DISTINCT patient_id)  AS distinct_integrated_ids
              FROM Patients GROUP BY source_record_id HAVING COUNT(DISTINCT source_code) > 1
    UNION ALL SELECT 'admissions', source_record_id, COUNT(DISTINCT source_code), COUNT(DISTINCT admission_id)
              FROM Admissions GROUP BY source_record_id HAVING COUNT(DISTINCT source_code) > 1
    UNION ALL SELECT 'diagnoses', source_record_id, COUNT(DISTINCT source_code), COUNT(DISTINCT diagnosis_id)
              FROM Diagnosis GROUP BY source_record_id HAVING COUNT(DISTINCT source_code) > 1
    UNION ALL SELECT 'unit_stays', source_record_id, COUNT(DISTINCT source_code), COUNT(DISTINCT unit_stay_id)
              FROM UnitStays GROUP BY source_record_id HAVING COUNT(DISTINCT source_code) > 1
    UNION ALL SELECT 'clinical_notes', source_record_id, COUNT(DISTINCT source_code), COUNT(DISTINCT note_id)
              FROM ClinicalNotes GROUP BY source_record_id HAVING COUNT(DISTINCT source_code) > 1
) shared
GROUP BY entity
ORDER BY entity;

SELECT '5b. Example: local patient P00001 and its first admission in each source' AS section;

-- The same local ID P00001 is four different people. Each got its own
-- integrated patient_id, and its admissions follow it (foreign keys were
-- rewritten per source, so source A's admission never points to source B's
-- patient).
SELECT m.source_code,
       s.continent,
       m.source_patient_id,
       m.patient_id               AS integrated_patient_id,
       p.first_name, p.last_name, p.date_of_birth,
       a.source_record_id         AS source_admission_id,
       a.admission_id             AS integrated_admission_id,
       a.patient_id               AS admission_points_to_patient
FROM PatientSourceMapping m
JOIN Sources s  ON s.source_code = m.source_code
JOIN Patients p ON p.patient_id  = m.patient_id
LEFT JOIN Admissions a ON a.patient_id = p.patient_id
     AND a.admission_id = (SELECT MIN(admission_id) FROM Admissions x WHERE x.patient_id = p.patient_id)
WHERE m.source_patient_id = 'P00001'
ORDER BY m.source_code;

SELECT '5c. Identifier mapping checks (every value should be 0)' AS section;

SELECT check_name, violations FROM (
          SELECT 'Integrated patient_id used by more than one source record' AS check_name,
                 COUNT(*) AS violations
          FROM (SELECT patient_id FROM PatientSourceMapping GROUP BY patient_id HAVING COUNT(*) > 1) x
UNION ALL SELECT 'Source patient record mapped to more than one integrated patient',
                 COUNT(*) FROM (SELECT source_code, source_patient_id FROM PatientSourceMapping
                                GROUP BY 1, 2 HAVING COUNT(DISTINCT patient_id) > 1) x
UNION ALL SELECT 'Patients without a mapping row',
                 COUNT(*) FROM Patients p
                 WHERE NOT EXISTS (SELECT 1 FROM PatientSourceMapping m WHERE m.patient_id = p.patient_id)
UNION ALL SELECT 'Admission linked to a patient from another source',
                 COUNT(*) FROM Admissions a JOIN Patients p ON p.patient_id = a.patient_id
                 WHERE a.source_code <> p.source_code
UNION ALL SELECT 'Diagnosis linked to an admission from another source',
                 COUNT(*) FROM Diagnosis d JOIN Admissions a ON a.admission_id = d.admission_id
                 WHERE d.source_code <> a.source_code
UNION ALL SELECT 'Unit stay linked to an admission from another source',
                 COUNT(*) FROM UnitStays u JOIN Admissions a ON a.admission_id = u.admission_id
                 WHERE u.source_code <> a.source_code
UNION ALL SELECT 'Radiology report linked to an exam from another source',
                 COUNT(*) FROM RadiologyReports r JOIN RadiologyExaminations e
                      ON e.radiology_exam_id = r.radiology_exam_id
                 WHERE r.source_code <> e.source_code
UNION ALL SELECT 'Same (source, local ID) imported twice (any table)',
                 (SELECT COUNT(*) - COUNT(DISTINCT (source_code, source_record_id)) FROM Patients)
               + (SELECT COUNT(*) - COUNT(DISTINCT (source_code, source_record_id)) FROM Admissions)
               + (SELECT COUNT(*) - COUNT(DISTINCT (source_code, source_record_id)) FROM Diagnosis)
) checks
ORDER BY check_name;

SELECT '5d. Look-alike patients across sources that were NOT merged' AS section;

-- Task 3 rule: patients are merged only on the same health insurance number,
-- never on name alone. Same first name + birth date across sources is
-- common in this data, but every such patient keeps a separate identity.
SELECT COUNT(*)                                   AS lookalike_groups,
       SUM(patients_in_group)                     AS patients_involved,
       SUM(distinct_insurance_numbers)            AS distinct_insurance_numbers,
       SUM(patients_in_group) - SUM(distinct_ids) AS wrongly_merged
FROM (
    SELECT first_name, date_of_birth,
           COUNT(*)                                AS patients_in_group,
           COUNT(DISTINCT health_insurance_number) AS distinct_insurance_numbers,
           COUNT(DISTINCT patient_id)              AS distinct_ids
    FROM Patients
    GROUP BY first_name, date_of_birth
    HAVING COUNT(DISTINCT source_code) > 1
) g;


-- =====================================================================
-- 6. Integrity checks for orphaned records and invalid chronology
-- (full Task 5 validation is in task5_validate.sql)
-- =====================================================================
SELECT '6a. Orphaned records (every value should be 0)' AS section;

SELECT child_table, parent_table, orphans FROM (
          SELECT 'Admissions' AS child_table, 'Patients' AS parent_table,
                 COUNT(*) AS orphans FROM Admissions c
                 WHERE NOT EXISTS (SELECT 1 FROM Patients p WHERE p.patient_id = c.patient_id)
UNION ALL SELECT 'Diagnosis', 'Admissions', COUNT(*) FROM Diagnosis c
                 WHERE NOT EXISTS (SELECT 1 FROM Admissions p WHERE p.admission_id = c.admission_id)
UNION ALL SELECT 'Diagnosis', 'Patients', COUNT(*) FROM Diagnosis c
                 WHERE NOT EXISTS (SELECT 1 FROM Patients p WHERE p.patient_id = c.patient_id)
UNION ALL SELECT 'Diagnosis', 'ICD9Dictionary', COUNT(*) FROM Diagnosis c
                 WHERE NOT EXISTS (SELECT 1 FROM ICD9Dictionary p WHERE p.icd9_code = c.icd9_code)
UNION ALL SELECT 'TriageAssessments', 'Admissions', COUNT(*) FROM TriageAssessments c
                 WHERE NOT EXISTS (SELECT 1 FROM Admissions p WHERE p.admission_id = c.admission_id)
UNION ALL SELECT 'ClinicalNotes', 'Admissions', COUNT(*) FROM ClinicalNotes c
                 WHERE NOT EXISTS (SELECT 1 FROM Admissions p WHERE p.admission_id = c.admission_id)
UNION ALL SELECT 'UnitStays', 'Admissions', COUNT(*) FROM UnitStays c
                 WHERE NOT EXISTS (SELECT 1 FROM Admissions p WHERE p.admission_id = c.admission_id)
UNION ALL SELECT 'DiagnosticOrders', 'Admissions', COUNT(*) FROM DiagnosticOrders c
                 WHERE NOT EXISTS (SELECT 1 FROM Admissions p WHERE p.admission_id = c.admission_id)
UNION ALL SELECT 'DiagnosticExaminations', 'DiagnosticOrders', COUNT(*) FROM DiagnosticExaminations c
                 WHERE NOT EXISTS (SELECT 1 FROM DiagnosticOrders p WHERE p.order_id = c.order_id)
UNION ALL SELECT 'RadiologyExaminations', 'DiagnosticOrders', COUNT(*) FROM RadiologyExaminations c
                 WHERE NOT EXISTS (SELECT 1 FROM DiagnosticOrders p WHERE p.order_id = c.order_id)
UNION ALL SELECT 'RadiologyReports', 'RadiologyExaminations', COUNT(*) FROM RadiologyReports c
                 WHERE NOT EXISTS (SELECT 1 FROM RadiologyExaminations p WHERE p.radiology_exam_id = c.radiology_exam_id)
UNION ALL SELECT 'SurgicalProcedures', 'Admissions', COUNT(*) FROM SurgicalProcedures c
                 WHERE NOT EXISTS (SELECT 1 FROM Admissions p WHERE p.admission_id = c.admission_id)
UNION ALL SELECT 'DischargeRecords', 'Admissions', COUNT(*) FROM DischargeRecords c
                 WHERE NOT EXISTS (SELECT 1 FROM Admissions p WHERE p.admission_id = c.admission_id)
UNION ALL SELECT 'PatientSourceMapping', 'Patients', COUNT(*) FROM PatientSourceMapping c
                 WHERE NOT EXISTS (SELECT 1 FROM Patients p WHERE p.patient_id = c.patient_id)
) o
ORDER BY child_table, parent_table;

SELECT '6b. Invalid chronology (every value should be 0)' AS section;

SELECT rule, violations FROM (
          SELECT 'Discharge not after admission (earlier or equal)' AS rule, COUNT(*) AS violations
          FROM Admissions WHERE discharge_datetime <= admission_datetime
UNION ALL SELECT 'Unit exit not after unit entry (earlier or equal)', COUNT(*)
          FROM UnitStays WHERE exit_datetime <= entry_datetime
UNION ALL SELECT 'Unit stay outside its admission', COUNT(*)
          FROM UnitStays u JOIN Admissions a USING (admission_id)
          WHERE u.entry_datetime < a.admission_datetime
             OR (a.discharge_datetime IS NOT NULL AND COALESCE(u.exit_datetime, u.entry_datetime) > a.discharge_datetime)
UNION ALL SELECT 'Surgery outside its admission', COUNT(*)
          FROM SurgicalProcedures s JOIN Admissions a USING (admission_id)
          WHERE s.procedure_datetime < a.admission_datetime
             OR (a.discharge_datetime IS NOT NULL AND s.procedure_datetime > a.discharge_datetime)
UNION ALL SELECT 'Radiology exam outside its admission', COUNT(*)
          FROM RadiologyExaminations r JOIN Admissions a USING (admission_id)
          WHERE r.exam_datetime < a.admission_datetime
             OR (a.discharge_datetime IS NOT NULL AND r.exam_datetime > a.discharge_datetime)
UNION ALL SELECT 'Diagnostic exam outside its admission', COUNT(*)
          FROM DiagnosticExaminations e JOIN DiagnosticOrders o USING (order_id)
          JOIN Admissions a ON a.admission_id = o.admission_id
          WHERE e.exam_datetime < a.admission_datetime
             OR (a.discharge_datetime IS NOT NULL AND e.exam_datetime > a.discharge_datetime)
UNION ALL SELECT 'Diagnostic exam before its order', COUNT(*)
          FROM DiagnosticExaminations e JOIN DiagnosticOrders o USING (order_id)
          WHERE e.exam_datetime < o.request_datetime
UNION ALL SELECT 'Radiology report before its exam', COUNT(*)
          FROM RadiologyReports rr JOIN RadiologyExaminations r USING (radiology_exam_id)
          WHERE rr.report_datetime < r.exam_datetime
UNION ALL SELECT 'Clinical note outside its admission', COUNT(*)
          FROM ClinicalNotes n JOIN Admissions a USING (admission_id)
          WHERE n.note_datetime < a.admission_datetime
             OR (a.discharge_datetime IS NOT NULL AND n.note_datetime > a.discharge_datetime)
UNION ALL SELECT 'Triage outside its admission', COUNT(*)
          FROM TriageAssessments t JOIN Admissions a USING (admission_id)
          WHERE t.assessment_datetime < a.admission_datetime
             OR (a.discharge_datetime IS NOT NULL AND t.assessment_datetime > a.discharge_datetime)
UNION ALL SELECT 'Discharge record time differs from admission', COUNT(*)
          FROM DischargeRecords d JOIN Admissions a USING (admission_id)
          WHERE d.discharge_datetime <> a.discharge_datetime
UNION ALL SELECT 'Admission after the patient''s death', COUNT(*)
          FROM Admissions a JOIN Patients p USING (patient_id)
          WHERE p.death_datetime IS NOT NULL AND a.admission_datetime > p.death_datetime
) c
ORDER BY rule;
