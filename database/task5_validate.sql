-- Task 5: Enforce and Validate Data Integrity

-- Validation queries 

-- Primary keys are unique and non-null.

-- The two queries should return the same number if the identifiers are unique 
SELECT COUNT(DISTINCT source_code) FROM Sources; 
SELECT COUNT(source_code) FROM Sources;

SELECT COUNT(DISTINCT patient_id) FROM Patients; 
SELECT COUNT(patient_id) FROM Patients;

SELECT COUNT(DISTINCT mapping_id) FROM PatientSourceMapping; 
SELECT COUNT(mapping_id) FROM PatientSourceMapping;

SELECT COUNT(DISTINCT admission_id) FROM Admissions; 
SELECT COUNT(admission_id) FROM Admissions;

SELECT COUNT(DISTINCT icd9_code) FROM ICD9Dictionary; 
SELECT COUNT(icd9_code) FROM ICD9Dictionary;

SELECT COUNT(DISTINCT diagnosis_id) FROM Diagnosis; 
SELECT COUNT(diagnosis_id) FROM Diagnosis; 

SELECT COUNT(DISTINCT triage_id) FROM TriageAssessments; 
SELECT COUNT(triage_id) FROM TriageAssessments; 

SELECT COUNT(DISTINCT note_id) FROM ClinicalNotes; 
SELECT COUNT(note_id) FROM ClinicalNotes; 

SELECT COUNT(DISTINCT unit_stay_id) FROM UnitStays; 
SELECT COUNT(unit_stay_id) FROM UnitStays; 

SELECT COUNT(DISTINCT order_id) FROM DiagnosticOrders; 
SELECT COUNT(order_id) FROM DiagnosticOrders; 

SELECT COUNT(DISTINCT exam_id) FROM DiagnosticExaminations; 
SELECT COUNT(exam_id) FROM DiagnosticExaminations; 

SELECT COUNT(DISTINCT radiology_exam_id) FROM RadiologyExaminations; 
SELECT COUNT(radiology_exam_id) FROM RadiologyExaminations; 

SELECT COUNT(DISTINCT report_id) FROM RadiologyReports; 
SELECT COUNT(report_id) FROM RadiologyReports; 

SELECT COUNT(DISTINCT discharge_id) FROM DischargeRecords; 
SELECT COUNT(discharge_id) FROM DischargeRecords; 

SELECT COUNT(DISTINCT procedure_id) FROM SurgicalProcedures; 
SELECT COUNT(procedure_id) FROM SurgicalProcedures; 

-- Each query should return an empty table as there 
-- should not be any null identifiers in any table. 

SELECT source_code FROM Sources
WHERE source_code IS NULL;


SELECT patient_id FROM Patients
WHERE patient_id IS NULL;

SELECT mapping_id FROM PatientSourceMapping
WHERE mapping_id IS NULL; 

SELECT admission_id FROM Admissions
WHERE admission_id IS NULL; 

SELECT icd9_code FROM ICD9Dictionary
WHERE icd9_code IS NULL;

SELECT diagnosis_id FROM Diagnosis
WHERE diagnosis_id IS NULL;

SELECT triage_id FROM TriageAssessments
WHERE triage_id IS NULL;

SELECT note_id FROM ClinicalNotes
WHERE note_id IS NULL;

SELECT unit_stay_id FROM UnitStays
WHERE unit_stay_id IS NULL;

SELECT order_id FROM DiagnosticOrders
WHERE order_id IS NULL; 

SELECT exam_id FROM DiagnosticExaminations
WHERE exam_id IS NULL; 

SELECT radiology_exam_id FROM RadiologyExaminations
WHERE radiology_exam_id IS NULL; 

SELECT report_id FROM RadiologyReports
WHERE report_id IS NULL; 

SELECT discharge_id FROM DischargeRecords
WHERE discharge_id IS NULL; 

SELECT procedure_id FROM SurgicalProcedures
WHERE procedure_id IS NULL; 

-- Foreign keys reference existing records.

-- Each query should return an empty table if all foreign keys 
-- reference an existing row 
SELECT source_code FROM Patients
WHERE source_code NOT IN (SELECT source_code FROM Sources); 

SELECT source_code FROM PatientSourceMapping
WHERE source_code NOT IN (SELECT source_code FROM Sources); 


SELECT patient_id FROM PatientSourceMapping
WHERE patient_id NOT IN (SELECT patient_id FROM Patients); 

SELECT patient_id FROM Admissions
WHERE patient_id NOT IN (SELECT patient_id FROM Patients);

SELECT source_code FROM Admissions
WHERE source_code NOT IN (SELECT source_code FROM Sources); 

SELECT source_code FROM Diagnosis
WHERE source_code NOT IN (SELECT source_code FROM Sources); 

SELECT patient_id FROM Diagnosis
WHERE patient_id NOT IN (SELECT patient_id FROM Patients); 

SELECT icd9_code FROM Diagnosis
WHERE icd9_code NOT IN (SELECT icd9_code FROM ICD9Dictionary); 

SELECT admission_id FROM Diagnosis
WHERE admission_id NOT IN (SELECT admission_id FROM Admissions); 

SELECT source_code FROM TriageAssessments
WHERE source_code NOT IN (SELECT source_code FROM Sources); 

SELECT admission_id FROM TriageAssessments
WHERE admission_id NOT IN (SELECT admission_id FROM Admissions); 

SELECT source_code FROM ClinicalNotes
WHERE source_code NOT IN (SELECT source_code FROM Sources); 

SELECT admission_id FROM ClinicalNotes
WHERE admission_id NOT IN (SELECT admission_id FROM Admissions); 

SELECT admission_id FROM UnitStays
WHERE admission_id NOT IN (SELECT admission_id FROM Admissions); 

SELECT source_code FROM UnitStays
WHERE source_code NOT IN (SELECT source_code FROM Sources); 

SELECT admission_id FROM DiagnosticOrders
WHERE admission_id NOT IN (SELECT admission_id FROM Admissions); 

SELECT source_code FROM DiagnosticOrders
WHERE source_code NOT IN (SELECT source_code FROM Sources); 

SELECT order_id FROM DiagnosticExaminations
WHERE order_id NOT IN (SELECT order_id FROM DiagnosticOrders); 

SELECT source_code FROM DiagnosticExaminations
WHERE source_code NOT IN (SELECT source_code FROM Sources); 

SELECT order_id FROM RadiologyExaminations
WHERE order_id NOT IN (SELECT order_id FROM DiagnosticOrders); 

SELECT source_code FROM RadiologyExaminations
WHERE source_code NOT IN (SELECT source_code FROM Sources); 

SELECT admission_id FROM RadiologyExaminations
WHERE admission_id NOT IN (SELECT admission_id FROM Admissions); 

SELECT radiology_exam_id FROM RadiologyReports
WHERE radiology_exam_id NOT IN (SELECT radiology_exam_id FROM RadiologyExaminations); 

SELECT source_code FROM RadiologyReports
WHERE source_code NOT IN (SELECT source_code FROM Sources); 

SELECT source_code FROM DischargeRecords
WHERE source_code NOT IN (SELECT source_code FROM Sources); 

SELECT admission_id FROM DischargeRecords
WHERE admission_id NOT IN (SELECT admission_id FROM Admissions); 

SELECT source_code FROM SurgicalProcedures
WHERE source_code NOT IN (SELECT source_code FROM Sources); 

SELECT admission_id FROM SurgicalProcedures
WHERE admission_id NOT IN (SELECT admission_id FROM Admissions); 

-- Every admission belongs to an existing patient.

-- The following query should return an empty table 
-- if each admission refers to an existing patient row 
-- An empty table means there is not any admission referring 
-- to an non existing patient row 
SELECT patient_id FROM Admissions
WHERE patient_id NOT IN (SELECT patient_id FROM Patients);

-- Every diagnosis references an existing admission and ICD-9 dictionary entry.

-- The following querie should return an empty table 
-- if each row refers to the existing identifiers 
SELECT admission_id FROM Diagnosis
WHERE admission_id NOT IN (SELECT admission_id FROM Admissions); 

SELECT icd9_code FROM Diagnosis
WHERE icd9_code NOT IN (SELECT icd9_code FROM ICD9Dictionary); 

-- Where both patient and admission identifiers are stored, they identify the same patient.

-- The query shows if there are any admissions not referring to the same patient row 

SELECT * FROM
(SELECT Admissions.admission_id, Admissions.patient_id 
FROM Diagnosis INNER JOIN Admissions 
ON Diagnosis.admission_id = Admissions.admission_id 
AND Diagnosis.patient_id <> Admissions.patient_id); 

-- Validate the composite foreign key between RadiologyExaminations and DiagnosticOrders.
SELECT r.radiology_exam_id, r.order_id, r.admission_id
FROM RadiologyExaminations r
WHERE r.order_id IS NOT NULL
  AND r.admission_id IS NOT NULL
  AND NOT EXISTS (
    SELECT 1
    FROM DiagnosticOrders d
    WHERE d.order_id = r.order_id
      AND d.admission_id = r.admission_id
);
