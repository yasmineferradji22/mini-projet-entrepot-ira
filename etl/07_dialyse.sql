-- ===========================================================
-- etl/07_dialyse.sql => integration des actes de dialyse
-- => on utilise les correspondances ATHENA et Usagi validees
-- => on conserve les actes pertinents pour notre etude
-- => on alimente la table standardisee procedure_occurrence
-- =============================================================

-- ==============================================================
-- 1. Integration des actes CIM de MIMIC
-- ==============================================================

INSERT INTO omop.procedure_occurrence ( --> table OMOP des actes medicaux
procedure_occurrence_id, -- => identifiant unique de l'acte
person_id, -- => identifiant du patient
procedure_concept_id, -- => concept standard de l'acte
procedure_date, -- => date de realisation de l'acte
procedure_type_concept_id, -- => provenance de la donnee
visit_occurrence_id, -- => identifiant du sejour
procedure_source_value, -- => code original de l'acte
procedure_source_concept_id -- => concept CIM d'origine
) -- => fin de la liste des colonnes OMOP

SELECT 
ROW_NUMBER() OVER (ORDER BY m.subject_id, m.hadm_id, m.seq_num) AS procedure_occurrence_id, -- => on genere un identifiant unique
p.person_id, -- => identifiant du patient dans OMOP
t.concept_id, -- => concept standard verifie dans ATHENA
m.chartdate, --=> on conserve la date originale de l'acte
32817, -- => provenance EHR
v.visit_occurrence_id, -- => identifiant du sejour dans OMOP
m.icd_code, -- => on conserve le code CIM original
c.concept_id -- => on conserve le concept source CIM

FROM src_mimic.procedures_icd m -- => table brute des actes codes en CIM

JOIN omop.person p -- => on retrouve le patient
ON p.person_id = m.subject_id -- => meme identifiant patient

JOIN omop.visit_occurrence v -- => on retrouve le sejour
ON v.visit_occurrence_id = m.hadm_id -- => meme identifiant de sejour
AND v.person_id = p.person_id -- => meme patient

JOIN omop.concept c -- => on retrouve le concept CIM d'origine
ON REPLACE(c.concept_code, '.', '') = REPLACE(m.icd_code, '.', '') -- => on compare les codes sans point
AND c.vocabulary_id = CASE WHEN m.icd_version = 9 THEN 'ICD9Proc' ELSE 'ICD10PCS' END -- => on distingue les deux versions CIM

JOIN omop.concept t -- => on retrouve le concept standard verifie pendant l'alignement
ON t.concept_id = CASE -- => on applique les correspondances retenues
WHEN m.icd_version = 9 AND REPLACE(m.icd_code, '.', '') = '3995' THEN 4120120 -- => hemodialyse CIM9 vers SNOMED 
WHEN m.icd_version = 10 AND m.icd_code = '5A1D00Z' THEN 2788041 -- => dialyse  code historique
WHEN m.icd_version = 10 AND m.icd_code = '5A1D60Z' THEN 2788042 -- => dialyse code historique
WHEN m.icd_version = 10 AND m.icd_code = '5A1D70Z' THEN 43018323 -- => dialyse intermittente
END -- => fin des correspondances CIM

WHERE m.chartdate IS NOT NULL -- => on conserve les actes dates
AND m.icd_version IN (9,10) -- => on conserve les versions CIM retenues
AND t.standard_concept = 'S' -- => on conserve les concepts standards
AND t.invalid_reason IS NULL -- => on conserve les concepts actifs
AND t.domain_id = 'Procedure'; -- => on conserve uniquement les concepts d'actes medicaux

-- ==============================================
-- 2. Integration des actes de reanimation MIMIC
-- ==============================================

INSERT INTO omop.procedure_occurrence ( -- => table OMOP des actes medicaux
procedure_occurrence_id, -- => identifiant unique de l'acte
person_id, -- => identifiant du patient
procedure_concept_id, -- => concept standard de l'acte
procedure_date, -- => date de debut de l'acte
procedure_datetime, -- => date et heure de debut
procedure_end_date, -- => date de fin de l'acte
procedure_end_datetime, -- => date et heure de fin
procedure_type_concept_id, -- => provenance de la donnee
visit_occurrence_id, -- => identifiant du sejour
procedure_source_value, -- => code original de l'acte
procedure_source_concept_id -- => concept source de l'acte
) -- => fin de la liste des colonnes OMOP

SELECT 
100000000 +ROW_NUMBER() OVER (ORDER BY m.subject_id, m.stay_id, m.starttime, m.orderid) AS procedure_occurrence_id, -- => identifiants distincts des actes CIM
p.person_id, -- => identifiant du patient dans OMOP
s.target_concept_id, -- => concept SNOMED valide dans Usagi
CAST(m.starttime AS DATE), -- => on conserve la date de debut
m.starttime, -- => on conserve la date et heure de debut
CAST(m.endtime AS DATE), -- => on conserve la date de fin
m.endtime, -- => on conserve la date et heure de fin
32817, -- => provenance EHR
v.visit_occurrence_id, -- => identifiant de l'hospitalisation
CAST(m.itemid AS VARCHAR), -- => on conserve le code original de l'acte
0 -- => absence de concept source dans les vocabulaires OMOP

FROM src_mimic.procedureevents m -- => table brute des actes de reanimation

JOIN omop.person p -- => on retrouve le patient
ON p.person_id = m.subject_id -- => meme identifiant patient

JOIN omop.visit_occurrence v -- => on retrouve l'hospitalisation
ON v.visit_occurrence_id = m.hadm_id -- => meme identifiant de sejour
AND v.person_id = p.person_id -- => meme patient

JOIN omop.source_to_concept_map s -- => table des correspondances validees
ON CAST(m.itemid AS VARCHAR) = s.source_code -- => correspondance exacte du code de l'acte
AND s.source_vocabulary_id = 'MIMIC_PROC' -- => correspondances des actes MIMIC
AND s.target_vocabulary_id = 'SNOMED' -- => vocabulaire standard des actes

WHERE m.statusdescription = 'FinishedRunning' -- => on conserve les actes enregistres comme termines
AND m.starttime IS NOT NULL -- => on conserve les actes dates
AND (m.endtime IS NULL OR m.endtime >= m.starttime); -- => on exclut les dates incoherentes

-- =========================================
-- 3. Integration des actes de dialyse eICU
-- =========================================

INSERT INTO omop.procedure_occurrence ( -- => table OMOP des actes medicaux
procedure_occurrence_id, -- => identifiant unique de l'acte
person_id, -- => identifiant du patient
procedure_concept_id, -- => concept standard de l'acte
procedure_date, -- => date relative de l'acte
procedure_datetime, -- => date et heure relatives de l'acte
procedure_type_concept_id, -- => provenance de la donnee
visit_occurrence_id, -- => identifiant du sejour
procedure_source_value, -- => libelle original de l'acte
procedure_source_concept_id -- => concept source de l'acte
) -- => fin de la liste des colonnes OMOP

SELECT 
200000000 + ROW_NUMBER() OVER (ORDER BY m.treatmentid) AS procedure_occurrence_id, -- => identifiants distincts des actes MIMIC
p.person_id, -- => identifiant du patient dans OMOP
s.target_concept_id, -- => concept SNOMED valide dans Usagi
CAST(CAST(v.visit_start_date AS TIMESTAMP) + m.treatmentoffset * INTERVAL '1 minute' AS DATE), -- => HORS COURS : on reconstruit la date relative
CAST(v.visit_start_date AS TIMESTAMP) + m.treatmentoffset * INTERVAL '1 minute', -- => HORS COURS : on reconstruit la date relative
32817, -- => provenance EHR
v.visit_occurrence_id, -- => identifiant du sejour dans OMOP
m.treatmentstring, -- => on conserve le libelle original de l'acte
0 -- => absence de concept source dans les vocabulaires OMOP

FROM src_eicu.treatment m -- => table brute des traitements eICU
JOIN omop.visit_occurrence v -- => on retrouve les sejours retenus
ON v.visit_occurrence_id = 200000000 + m.patientunitstayid -- => on retrouve l'identifiant transforme du sejour

JOIN omop.person p -- => on retrouve le patient
ON p.person_id = v.person_id -- => meme identifiant patient

JOIN omop.source_to_concept_map s -- => table des correspondances validees
ON m.treatmentstring = s.source_code -- => correspondance exacte du libelle
AND s.source_vocabulary_id = 'EICU_PROC' -- => correspondances des actes eICU
AND s.target_vocabulary_id = 'SNOMED' -- => vocabulaire standard des actes

WHERE m.treatmentoffset IS NOT NULL; -- => on conserve les actes avec une information temporelle