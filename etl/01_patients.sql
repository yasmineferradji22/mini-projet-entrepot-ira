-- =============================================================================
-- etl/01_patients.sql=> remplit la table OMOP person avec les patients de MIMIC puis d'eICU
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Les séjours eICU qu'on garde =>tous les adultes, sans regarder l'IRA (sinon les fréquences seraient faussées et ca engendrerait des biais)
-- -----------------------------------------------------------------------------
CREATE TABLE src_eicu.sejours_retenus AS  --=>crée une table avec les séjours d'eICU et l'âge en nombre 
SELECT patientunitstayid,  --=>le numéro du séjour en réa
uniquepid,  --=>l'identifiant du patient dans eICU
gender,  --=>le sexe écrit en anglais
hospitaldischargeyear,  --=>l'année de sortie de l'hôpital
CASE WHEN age = '> 89' THEN 90 ELSE CAST(age AS INTEGER) END AS age_annees  --=>(CASE, CAST)=> eICU écrit '> 89' pour les plus de 89 ans, on met 90. Sinon on transforme le texte en nombre
FROM src_eicu.patient; --=>la table des séjours d'eICU
DELETE FROM src_eicu.sejours_retenus  --=>on enlève les séjours qu'on ne garde pas comme Q16 du TP
WHERE age_annees < 18 OR age_annees IS NULL;  --=>oon supp les mineurs et les âges inconnus

-- -----------------------------------------------------------------------------
-- 2. Les patients de MIMIC
-- -----------------------------------------------------------------------------
INSERT INTO omop.person (person_id, gender_concept_id, year_of_birth, race_concept_id, ethnicity_concept_id, person_source_value, gender_source_value)  --=>on remplit person en donnant la liste des colonnes =>INSERT INTO sert à ajouter des lignes dans une table qui existe déjà.
SELECT subject_id,  --=>on garde le numéro du patient de MIMIC
CASE WHEN gender = 'M' THEN 8507 WHEN gender = 'F' THEN 8532 ELSE 0 END,  --=>CASE=> le sexe devient un numéro de concept OMOP (8507 homme, 8532 femme, 0 inconnu)
    anchor_year - anchor_age,  --=>année de naissance = année de référence - l'âge
    0,  --=>origine inconnue mais la colonne est obligatoire
    0,  --=>ethnie inconnue mais la colonne est obligatoire
    CAST(subject_id AS VARCHAR),  --=>le numéro d'origine écrit en texte
    gender  --=>le sexe tel qu'il était écrit dans MIMIC
FROM src_mimic.patients;  --=>la table des patients de MIMIC

-- -----------------------------------------------------------------------------
-- 3. La correspondance entre les identifiants eICU et nos numéros =>comme PATIENT_MAPPING dans i2b2
-- -----------------------------------------------------------------------------
CREATE TABLE src_eicu.correspondance_patients AS  --=>une ligne par patient eICU
SELECT uniquepid,  --=>l'identifiant du patient dans eICU (un texte comme 002-34851)
MIN(patientunitstayid) AS premier_sejour, --=>on garde un seul séjour par patient, celui qui a le plus petit numéro (MIN marche comme COUNT et AVG)
100000000 + MIN(patientunitstayid) AS person_id  --=>nouveau numéro = 100000000 + numéro du premier séjour. Les 100 millions évitent de tomber sur un numéro déjà pris par MIMIC
FROM src_eicu.sejours_retenus  --=>seulement les séjours gardés
GROUP BY uniquepid;  --=>on regroupe les séjours qui ont le même uniquepid pour avoir une seule ligne par patient

-- -----------------------------------------------------------------------------
-- 4. Les patients d'eICU
-- -----------------------------------------------------------------------------
INSERT INTO omop.person (person_id, gender_concept_id, year_of_birth, race_concept_id, ethnicity_concept_id, person_source_value, gender_source_value)  --=>on ajoute les patients d'eICU dans la table OMOP person en remplissant ces 7 colonnes dans cet ordre
SELECT c.person_id,  --=>colonne person_id => le numéro qu'on a fabriqué pour ce patient à l'étape 3 (100000000 + son séjour)
CASE WHEN s.gender = 'Male' THEN 8507 WHEN s.gender = 'Female' THEN 8532 ELSE 0 END,  --=>CASE=> colonne gender_concept_id => 'Male' devient 8507, 'Female' devient 8532, sinon 0 (inconnu)
s.hospitaldischargeyear - s.age_annees,  --=>colonne year_of_birth => année de sortie de l'hôpital moins l'âge ça donne l'année de naissance
0,  --=>colonne race_concept_id => eICU ne donne pas cette info au format OMOP, on met 0 
0,  --=>colonne ethnicity_concept_id => pareil, on met 0 
s.uniquepid,  --=>colonne person_source_value => on garde l'identifiant eICU d'origine pour pouvoir retrouver le patient
s.gender  --=>colonne gender_source_value => on garde le sexe tel qu'il était écrit dans eICU ('Male' ou 'Female')
FROM src_eicu.correspondance_patients c  --=> on part de la table de correspondance surnommée c pour écrire moins
JOIN src_eicu.sejours_retenus s ON s.patientunitstayid = c.premier_sejour;  --=>on relie chaque patient à un seul de ses séjours (étape 3), noté s, pour récupérer son sexe et son âge sans le compter deux fois
