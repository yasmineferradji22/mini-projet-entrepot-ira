-- =============================================================================
-- etl/02_sejours.sql=> remplit la table OMOP visit_occurrence (une ligne=un séjour)
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Les séjours de MIMIC =>dans MIMIC un séjour = une hospitalisation, rangée dans la table admissions
-- -----------------------------------------------------------------------------
INSERT INTO omop.visit_occurrence (visit_occurrence_id, person_id, visit_concept_id, visit_start_date, visit_start_datetime, visit_end_date, visit_end_datetime, visit_type_concept_id, visit_source_value)  --=>on ajoute des lignes dans la table OMOP des séjours. Les colonnes entre parenthèses existent déjà (le DDL les a créées vides), on remplit seulement ces 9 colonnes dans cet ordre, les autres restent vides
SELECT hadm_id, --=>visit_occurrence_id => le numéro du séjour. On garde celui de MIMIC
subject_id, --=>person_id =>le numéro du patient. C'est le même que dans la table person, ce qui relie le séjour à son patient
9201,  --=>visit_concept_id => le type de séjour. 9201 veut dire hospitalisation dans OMOP
CAST(admittime AS DATE),  --=>CAST=> visit_start_date => le jour d'entrée. admittime contient le jour et l'heure, CAST garde seulement le jour
admittime,  --=>visit_start_datetime => le jour et l'heure d'entrée
CAST(dischtime AS DATE),  --=>visit_end_date => le jour de sortie, sans l'heure
dischtime,--=>visit_end_datetime => le jour et l'heure de sortie
32817, --=>visit_type_concept_id => d'où vient l'info. 32817 veut dire dossier patient informatisé
CAST(hadm_id AS VARCHAR)  --=>visit_source_value => le numéro d'origine transformé en texte pour retrouver le séjour dans MIMIC
FROM src_mimic.admissions;  --=>on lit la table des hospitalisations de MIMIC

-- -----------------------------------------------------------------------------
-- 2. Les séjours d'eICU
--    =>dans eICU un séjour = un passage en réa
--    =>eICU ne donne pas de vraies dates (pour l'anonymat) seulement l'année de sortie et la durée en minutes on fabrique donc des dates fictives, mais la durée du séjour reste vraie
-- -----------------------------------------------------------------------------
INSERT INTO omop.visit_occurrence (visit_occurrence_id, person_id, visit_concept_id, visit_start_date, visit_end_date, visit_type_concept_id, visit_source_value)  --=>on ajoute les séjours eICU, en remplissant ces 7 colonnes (pas d'heures car eICU n'en donne pas)
SELECT 200000000 + sejours_retenus.patientunitstayid,  --=>visit_occurrence_id => nouveau numéro = 200000000 + numéro du séjour eICU. Les 200 millions évitent de tomber sur un numéro de MIMIC
correspondance_patients.person_id, --=>person_id => le numéro du patient qu'on a fabriqué dans 01_patients.sql
32037, --=>visit_concept_id => le type de séjour. 32037 veut dire réanimation dans OMOP
MAKE_DATE(sejours_retenus.hospitaldischargeyear, 1, 1),  --=>MAKE_DATE=> visit_start_date => date fictive. On prend le 1er janvier de l'année de sortie
MAKE_DATE(sejours_retenus.hospitaldischargeyear, 1, 1) + CAST(patient.unitdischargeoffset / 1440 AS INTEGER),  --=>date + nombre=> visit_end_date => le 1er janvier + la durée du séjour en jours. unitdischargeoffset est en minutes, on divise par 1440 (minutes dans une journée)
32817, --=>visit_type_concept_id =>DPI
CAST(sejours_retenus.patientunitstayid AS VARCHAR)  --=>visit_source_value => le numéro du séjour eICU en texte
FROM src_eicu.sejours_retenus  --=>on part de nos séjours d'adultes (fabriqués dans 01_patients.sql)
JOIN src_eicu.correspondance_patients ON correspondance_patients.uniquepid = sejours_retenus.uniquepid  --=>on relie chaque séjour à son patient pour avoir le person_id
JOIN src_eicu.patient ON patient.patientunitstayid = sejours_retenus.patientunitstayid;  --=>on relie aussi à la table patient d'eICU pour avoir la durée du séjour (unitdischargeoffset)