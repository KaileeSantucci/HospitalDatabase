-- Task 5: Enforce and Validate Data Integrity

-- // Primary keys are unique and non-null 
ALTER TABLE Patients
ALTER COLUMN patient_id SET NOT NULL, 
ADD CONSTRAINT unique_patient_id UNIQUE (patient_id); 

ALTER TABLE Admissions
ALTER COLUMN admission_id SET NOT NULL, 
ADD CONSTRAINT unique_admission_id UNIQUE (admission_id); 

ALTER TABLE DiagnosticOrders
ALTER COLUMN order_id SET NOT NULL, 
ADD CONSTRAINT unique_order_id UNIQUE (order_id); 

ALTER TABLE DiagnosticExaminations
ALTER COLUMN exam_id SET NOT NULL, 
ADD CONSTRAINT unique_exam_id UNIQUE (exam_id); 

ALTER TABLE Diagnosis
ALTER COLUMN diagnosis_id SET NOT NULL, 
ADD CONSTRAINT unique_diagnosis_id UNIQUE (diagnosis_id); 

ALTER TABLE SurgicalProcedures
ALTER COLUMN procedure_id SET NOT NULL, 
ADD CONSTRAINT unique_procedure_id UNIQUE (procedure_id); 

ALTER TABLE DischargeRecords
ALTER COLUMN discharge_id SET NOT NULL, 
ADD CONSTRAINT unique_discharge_id UNIQUE (discharge_id); 

ALTER TABLE ICD9Dictionary
ALTER COLUMN icd9_code SET NOT NULL, 
ADD CONSTRAINT unique_icd9_code UNIQUE (icd9_code);  

ALTER TABLE TriageAssessments
ALTER COLUMN triage_id SET NOT NULL, 
ADD CONSTRAINT unique_triage_id UNIQUE (triage_id); 

ALTER TABLE ClinicalNotes
ALTER COLUMN note_id SET NOT NULL, 
ADD CONSTRAINT unique_note_id UNIQUE (note_id); 

ALTER TABLE UnitStays
ALTER COLUMN unit_stay_id SET NOT NULL, 
ADD CONSTRAINT unique_unit_stay_id UNIQUE (unit_stay_id); 

ALTER TABLE RadiologyExaminations
ALTER COLUMN radiology_exam_id SET NOT NULL, 
ADD CONSTRAINT unique_radiology_exam_id UNIQUE (radiology_exam_id);

ALTER TABLE RadiologyReports
ALTER COLUMN report_id SET NOT NULL, 
ADD CONSTRAINT unique_report_id UNIQUE (report_id);

-- // Foreign keys reference existing records 
ALTER TABLE Admissions
ADD CONSTRAINT existing_patient_id FOREIGN KEY (patient_id) REFERENCES Patients(patient_id); 

ALTER TABLE DiagnosticOrders
ADD CONSTRAINT existing_admission_id FOREIGN KEY (admission_id) REFERENCES Admissions(admission_id); 

ALTER TABLE DiagnosticExaminations
ADD CONSTRAINT existing_order_id FOREIGN KEY (order_id) REFERENCES DiagnosticOrders(order_id); 

ALTER TABLE Diagnosis
ADD CONSTRAINT existing_patient_id FOREIGN KEY (patient_id) REFERENCES Patients(patient_id); 
ADD CONSTRAINT existing_admission_id FOREIGN KEY (admission_id) REFERENCES Admissions(admission_id); 
ADD CONSTRAINT existing_icd9_code FOREIGN KEY (icd9_code) REFERENCES ICD9Dictionary(icd9_code); 

ALTER TABLE SurgicalProcedures
ADD CONSTRAINT existing_admission_id FOREIGN KEY (admission_id) REFERENCES Admissions(admission_id); 

ALTER TABLE DischargeRecords
ADD CONSTRAINT existing_admission_id FOREIGN KEY (admission_id) REFERENCES Admissions(admission_id); 

ALTER TABLE TriageAssessments
ADD CONSTRAINT existing_admission_id FOREIGN KEY (admission_id) REFERENCES Admissions(admission_id); 

ALTER TABLE ClinicalNotes
ADD CONSTRAINT existing_admission_id FOREIGN KEY (admission_id) REFERENCES Admissions(admission_id); 

ALTER TABLE UnitStays
ADD CONSTRAINT existing_admission_id FOREIGN KEY (admission_id) REFERENCES Admissions(admission_id); 

ALTER TABLE RadiologyExaminations
ADD CONSTRAINT existing_admission_id FOREIGN KEY (admission_id) REFERENCES Admissions(admission_id); 
ADD CONSTRAINT existing_order_id FOREIGN KEY (order_id) REFERENCES DiagnosticOrders(order_id); 

ALTER TABLE RadiologyReports
ADD CONSTRAINT existing_radiology_exam_id FOREIGN KEY (admission_id) REFERENCES RadiologyExaminations(radiology_exam_id); 

-- // Every admission belongs to an existing patient 

-- This was already checked in the previous point 
ALTER TABLE Admissions
ADD CONSTRAINT existing_patient_id FOREIGN KEY (patient_id) REFERENCES Patients(patient_id); 

-- // Every diagnosis references an existing admission and ICD-9 dictionary entry 

-- This was also already checked in a previous point 
ALTER TABLE Diagnosis
ADD CONSTRAINT existing_admission_id FOREIGN KEY (admission_id) REFERENCES Admissions(admission_id); 
ADD CONSTRAINT existing_icd9_code FOREIGN KEY (icd9_code) REFERENCES ICD9Dictionary(icd9_code); 

-- // Where both patient and admission identifiers are stored, they identify the same patient 

CREATE FUNCTION identify_same_patient() RETURNS trigger AS $identify_same_patient$ 
    BEGIN
        -- Check if the row having that admission_id has the same patient_id 
        -- Delete it if it does not have the same patient_id 
        IF (NEW.patient_id <> (SELECT Admissions.patient_id FROM Admissions WHERE NEW.admission_id = Admissions.admission_id)) THEN 
            DELETE FROM Diagnosis 
            WHERE (diagnosis_id = NEW.diagnosis_id); 
        END IF; 

        RETURN NEW;
    END; 
$identify_same_patient$ LANGUAGE plpgsql;

CREATE TRIGGER identify_same_patient 
AFTER INSERT ON Diagnosis 
FOR EACH ROW 
EXECUTE FUNCTION identify_same_patient(); 
