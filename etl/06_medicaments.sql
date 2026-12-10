-- =======================================================================
-- etl/06_medicaments.sql => integration des prescriptions medicamenteuses
-- => on utilise les correspondances RxNorm validees dans Usagi
-- => on conserve les prescriptions pertinentes pour notre etude de l'IRA
-- => on alimente la table standardisee drug_exposure
-- =========================================================================

-- ====================================================
-- 1. Integration des prescriptions MIMIC
-- ====================================================

INSERT INTO omop.drug_exposure ( -- => table OMOP des expositions medicamenteuses
drug_exposure_id, -- => identifiant unique de la prescription
person_id, -- => identifiant du patient
drug_concept_id, -- => concept standard du medicament
drug_exposure_start_date, -- => date de debut de prescription
drug_exposure_start_datetime, -- => date et heure de debut
drug_exposure_end_date, -- => date de fin de prescription
drug_exposure_end_datetime, -- => date et heure de fin
drug_type_concept_id, -- => type de donnee medicamenteuse
sig, -- => informations de posologie
route_concept_id, -- => concept standard de la voie d'administration
visit_occurrence_id, -- => identifiant du sejour
drug_source_value, -- => libelle original du medicament
drug_source_concept_id, -- => concept source du medicament
route_source_value, -- => voie d'administration originale
dose_unit_source_value -- => unite originale de la dose
) -- => fin de la liste des colonnes OMOP

SELECT
ROW_NUMBER() OVER (ORDER BY m.subject_id, m.hadm_id, m.starttime, m.pharmacy_id, m.drug) AS drug_exposure_id, -- => on genere un identifiant unique
p.person_id, -- => identifiant du patient dans OMOP
s.target_concept_id, -- => concept RxNorm valide dans Usagi
CAST(m.starttime AS DATE), -- => on conserve la date de debut
m.starttime, -- => on conserve la date et heure de debut 
CAST(COALESCE(m.stoptime, m.starttime) AS DATE), -- => on utilise la date de debut si la date de fin est absente 
m.stoptime, -- => on conserve la date et heure de fin si disponible
32838, -- => concept EHR prescription
CONCAT_WS(' ', m.dose_val_rx, m.dose_unit_rx), -- => HORS COURS : on rassemble la dose et son unite
0, -- => la voie d'administration n'est pas alignee
v.visit_occurrence_id, -- => identifiant du sejour dans OMOP
m.drug, -- => on conserve le nom original du medicament
0, -- => absence du concept standardise
m.route, -- => on conserve la voie d'administration originale
m.dose_unit_rx -- => on conserve l'unite originale de la base

FROM src_mimic.prescriptions m -- => table brute des prescriptions MIMIC

JOIN omop.person p -- => on retrouve le patient dans OMOP
ON p.person_id = m.subject_id -- => meme identifiant patient

JOIN omop.visit_occurrence v -- => on retrouve le sejour correspondant
ON v.visit_occurrence_id = m.hadm_id -- => meme identifiant de sejour
AND v.person_id = p.person_id -- => meme patient

JOIN omop.source_to_concept_map s -- => table des correspondances validees
ON m.drug = s.source_code -- => correspondance exacte du nom du medicament
AND s.source_vocabulary_id = 'MIMIC_DRUG' -- => correspondances medicamenteuses MIMIC
AND s.target_vocabulary_id = 'RxNorm' -- => vocabulaire standard des medicaments

WHERE m.starttime IS NOT NULL -- => on conserve les prescriptions datees
AND (m.stoptime IS NULL OR m.stoptime >= m.starttime); -- => on exclut les dates incoherentes

-- ==========================================
-- 2. Integration des prescriptions eICU
-- ==========================================

INSERT INTO omop.drug_exposure ( -- => table OMOP des expositions medicamenteuses
drug_exposure_id, -- => identifiant unique de la prescription
person_id, -- => identifiant du patient
drug_concept_id, -- => concept standard du medicament
drug_exposure_start_date, -- => date de debut de prescription
drug_exposure_start_datetime, -- => date et heure de debut
drug_exposure_end_date, -- => date de fin de prescription
drug_exposure_end_datetime, -- => date et heure de fin
drug_type_concept_id, -- => type de donnee medicamenteuse
sig, -- => informations de posologie
route_concept_id, -- => concept standard de la voie d'administration
visit_occurrence_id, -- => identifiant du sejour
drug_source_value, -- => libelle original du medicament
drug_source_concept_id, -- => concept source du medicament
route_source_value, -- => voie d'administration originale
dose_unit_source_value -- => unite originale de la dose
) -- => fin de la liste des colonnes OMOP

SELECT 
100000000 + ROW_NUMBER () OVER (ORDER BY m.medicationid) AS drug_exposure_id, -- => on genere des identifiants distincts de MIMIC
p.person_id, -- => identifiant du patient dans OMOP
s.target_concept_id, -- => concept RxNorm dans Usagi
CAST(CAST(v.visit_start_date AS TIMESTAMP) + m.drugstartoffset * INTERVAL '1 minute' AS DATE), -- => on reconstruit la date relative de debut
CAST(v.visit_start_date AS TIMESTAMP) + m.drugstartoffset * INTERVAL '1 minute', -- => on reconstruit la date et heure relatives de debut
CAST(CAST(v.visit_start_date AS TIMESTAMP) + COALESCE(m.drugstopoffset, m.drugstartoffset) * INTERVAL '1 minute' AS DATE), -- => on reconstruit la date relative de fin
CAST(v.visit_start_date AS TIMESTAMP) + m.drugstopoffset * INTERVAL '1 minute', -- => on reconstruit la date et heure relatives de fin
32838, -- => concept EHR prescription
CONCAT_WS(' ', m.dosage, m.frequency), -- => HORS COURS : on rassemble le dosage et la frequence
0, -- => la voie d'administration n'est pas alignee
v.visit_occurrence_id, -- => identifiant du sejour dans OMOP
m.drugname, -- => on conserve le nom original du medicament
0, -- => absence de concept source standardise
m.routeadmin, -- => on conserve la voie d'administration originale
NULL -- => aucune colonne distincte pour l'unite de dose dans eICU

FROM src_eicu.medication m -- => table brute des prescriptions eICU

JOIN omop.visit_occurrence v -- => on retrouve les sejours retenus dans OMOP
ON v.visit_occurrence_id = 200000000 + m.patientunitstayid -- => on retrouve l'identifiant transforme du sejour 

JOIN omop.person p -- => on retrouve le patient correspondant
ON p.person_id = v.person_id -- => meme identifiant patient

JOIN omop.source_to_concept_map s -- => table des correspondances validees
ON m.drugname = s.source_code -- => correspondance exacte du nom du medicament
AND s.source_vocabulary_id = 'EICU_DRUG' -- => on utilise les libelles valides et non les codes HICL
AND s.target_vocabulary_id =  'RxNorm' -- => vocabulaire standard des medicaments

WHERE m.drugordercancelled = FALSE -- => on exclut les prescriptions annulees
AND m.drugstartoffset IS NOT NULL -- => on conserve les prescriptions datees
AND (m.drugstopoffset IS NULL OR m.drugstopoffset >= m.drugstartoffset); -- => on exclut les dates incoherentes 