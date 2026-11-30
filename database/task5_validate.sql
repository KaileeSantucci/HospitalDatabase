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



-- Every admission belongs to an existing patient.

-- Every diagnosis references an existing admission and ICD-9 dictionary entry.

-- Where both patient and admission identifiers are stored, they identify the same patient.

