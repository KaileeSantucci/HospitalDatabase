-- Task 6: Demonstrate the Integrated Database 

-- 1. Integrated patient and admission counts by source and continent. 
SELECT Sources.source_code, Sources.continent, COUNT(Patients.patient_id) AS patient_count
FROM Patients INNER JOIN Sources 
ON Sources.source_code = Patients.source_code
GROUP BY Sources.source_code, Sources.continent; 

SELECT Sources.source_code, Sources.continent, COUNT(Admissions.admission_id) AS admission_count
FROM Admissions INNER JOIN Sources 
ON Sources.source_code = Admissions.source_code
GROUP BY Sources.source_code, Sources.continent; 

-- 2. Admission counts by standardized admission type across continents.
SELECT Sources.continent AS continent, 
        Admissions.admission_type AS admission_type, 
        COUNT(Admissions.admission_id) AS admission_count 
FROM Admissions INNER JOIN Sources 
ON Sources.source_code = Admissions.source_code
GROUP BY Sources.continent, Admissions.admission_type; 




