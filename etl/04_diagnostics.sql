-- =============================================================================
-- etl/04_diagnostics.sql=> remplit la table OMOP condition_occurrence (une ligne = un diagnostic)
--    =>on traduit automatiquement chaque code CIM en concept standard SNOMED grâce aux fichiers ATHENA
--    =>2 parties => 1 les diagnostics de MIMIC, 2 les diagnostics d'eICU (on coupe les cases puis on traduit)
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Les diagnostics de MIMIC
--    =>le chemin => code CIM -> on le trouve dans la table concept -> on suit la flèche « Maps to » de concept_relationship -> concept SNOMED
-- -----------------------------------------------------------------------------
INSERT INTO omop.condition_occurrence (condition_occurrence_id, person_id, condition_concept_id, condition_start_date, condition_type_concept_id, visit_occurrence_id, condition_source_value, condition_source_concept_id)  --=>on remplit ces 8 colonnes de la table OMOP (créée vide par le DDL)
SELECT row_number() OVER (),  --=>condition_occurrence_id => un numéro 1, 2,... pour chaque ligne
diagnoses_icd.subject_id,  --=>person_id => le patient
COALESCE(concept_relationship.concept_id_2, 0),  --=>(COALESCE)=> condition_concept_id => le concept standard SNOMED. COALESCE prend la première valeur qui n'est pas vide, donc 0 si pas trouvé
visit_occurrence.visit_start_date,  --=>MIMIC ne donne pas la date du diagnostic on prend le jour d'entrée du séjour
32821,  --=>condition_type_concept_id => d'où vient l'info. 32821 = DPI
diagnoses_icd.hadm_id,  --=>le numéro du séjour (le même que dans 02_sejours.sql)
diagnoses_icd.icd_code,  --=>condition_source_value => le code CIM écrit sans point par MIMIC (ex 5849), pour pouvoir toujours le retrouver
COALESCE(concept.concept_id, 0)  --=>condition_source_concept_id => le numéro du code CIM d'origine dans ATHENA
FROM src_mimic.diagnoses_icd  --=>la table des diagnostics de MIMIC
JOIN omop.visit_occurrence ON visit_occurrence.visit_occurrence_id = diagnoses_icd.hadm_id  --=>on relie chaque diagnostic à son séjour pour récupérer la date
LEFT JOIN omop.concept ON replace(concept.concept_code, '.', '') = diagnoses_icd.icd_code  --=>on cherche le code dans ATHENA. ATHENA écrit 584.9, on enlève son point pour comparer avec 5849. LEFT JOIN garde la ligne même si le code n'est pas trouvé,un JOIN normal la supprimerait
AND concept.vocabulary_id = CASE WHEN diagnoses_icd.icd_version = 9 THEN 'ICD9CM' ELSE 'ICD10CM' END  --=>si la version est 9 on écrit ICD9CM, sinon ICD10CM c'est comme ça qu'ATHENA appelle la CIM-9 et la CIM-10
LEFT JOIN omop.concept_relationship ON concept_relationship.concept_id_1 = concept.concept_id  --=>on suit la flèche « Maps to » qui part du code CIM vers son concept standard
AND concept_relationship.relationship_id = 'Maps to' AND concept_relationship.invalid_reason IS NULL;  --=>seulement la flèche « Maps to », et seulement si elle est encore valide

-- -----------------------------------------------------------------------------
-- 2. Les diagnostics d'eICU
--    =>problème => eICU met parfois plusieurs codes dans une seule case=>CIM-9 et CIM-10 mélangés (ex '584.9, N17.9')
--    =>on coupe donc la case pour avoir un code par ligne
-- -----------------------------------------------------------------------------
CREATE TABLE src_eicu.codes_diagnostics AS  --=>crée une table de brouillon avec une ligne par code eICU
SELECT DISTINCT diagnosisid, --=>le numéro du diagnostic dans eICU (DISTINCT enlève un code écrit deux fois dans la même case, ex '486, 486')
patientunitstayid,--=>le numéro du séjour en réa
diagnosisoffset,  --=>quand le diagnostic a été posé, en minutes après l'entrée en réa
trim(unnest(string_split(icd9code, ','))) AS code_cim  --=>(string_split, unnest, trim)=> string_split coupe la case à chaque virgule, unnest met chaque morceau sur sa propre ligne, trim enlève les espaces. Ex '584.9, N17.9' donne 2 lignes => '584.9' et 'N17.9'
FROM src_eicu.diagnosis  --=>la table des diagnostics d'eICU
WHERE icd9code IS NOT NULL  --=>on enlève les diagnostics sans code 
AND patientunitstayid IN (SELECT patientunitstayid FROM src_eicu.sejours_retenus);  --=>on garde seulement les séjours d'adultes choisis dans 01_patients.sql

ALTER TABLE src_eicu.codes_diagnostics ADD COLUMN vocabulaire VARCHAR;  --=>on ajoute une colonne pour noter si le code est en CIM-9 ou en CIM-10 (comme Q9 du TP)

UPDATE src_eicu.codes_diagnostics SET vocabulaire = 'ICD10CM';  --=>on met d'abord CIM-10 partout

UPDATE src_eicu.codes_diagnostics SET vocabulaire = 'ICD9CM'  --=>puis on met CIM-9 pour les codes qui en sont (comme Q13 du TP)
WHERE substring(code_cim, 1, 1) IN ('0','1','2','3','4','5','6','7','8','9')  --=>(substring)=> eICU ne dit pas si le code est en CIM-9 ou en CIM-10, on le devine. substring prend la 1re lettre du code. S'il commence par un chiffre, c'est la CIM-9 (ex 584.9)
OR code_cim LIKE 'V%'  --=>s'il commence par V, c'est la CIM-9 dans eICU (ex V08)
OR code_cim LIKE 'E___.%' OR code_cim LIKE 'E___';  --=>s'il y a 3 chiffres après le E, c'est la CIM-9 (ex E980.2). Avec 2 chiffres, c'est la CIM-10 (ex E87.2)

INSERT INTO omop.condition_occurrence (condition_occurrence_id, person_id, condition_concept_id, condition_start_date, condition_type_concept_id, visit_occurrence_id, condition_source_value, condition_source_concept_id)  --=>on remplit ces 8 colonnes de la table OMOP (créée vide par le DDL)
SELECT 100000000 + row_number() OVER (),  --=>condition_occurrence_id => un numéro à partir de 100000001, pour ne pas tomber sur ceux de MIMIC
correspondance_patients.person_id,  --=>person_id => le numéro du patient fabriqué dans 01_patients.sql
COALESCE(concept_relationship.concept_id_2, 0),  --=>condition_concept_id => le concept standard SNOMED (0 si pas trouvé)
MAKE_DATE(sejours_retenus.hospitaldischargeyear, 1, 1) + CAST(codes_diagnostics.diagnosisoffset / 1440 AS INTEGER),  --=>HORS COURS (MAKE_DATE, CAST)=> date_diagnostic => date fictive = 1er janvier de l'année de sortie + le nombre de jours (minutes divisées par 1440), comme dans 02_sejours.sql
32821,  --=>condition_type_concept_id => d'où vient l'info. 32821 = DPI
200000000 + codes_diagnostics.patientunitstayid,  --=>visit_occurrence_id => le numéro du séjour, même règle que dans 02_sejours.sql
codes_diagnostics.code_cim,  --=>condition_source_value => le code CIM écrit avec point par eICU (ex 584.9), pour pouvoir toujours le retrouver
COALESCE(concept.concept_id, 0)  --=>condition_source_concept_id => le numéro du code CIM d'origine dans ATHENA
FROM src_eicu.codes_diagnostics  --=>les codes coupés juste au-dessus
JOIN src_eicu.sejours_retenus ON sejours_retenus.patientunitstayid = codes_diagnostics.patientunitstayid  --=>on relie au séjour pour avoir l'année de sortie
JOIN src_eicu.correspondance_patients ON correspondance_patients.uniquepid = sejours_retenus.uniquepid  --=>on relie au patient pour avoir son person_id
LEFT JOIN omop.concept ON concept.concept_code = codes_diagnostics.code_cim  --=>on cherche le code dans ATHENA. eICU écrit déjà le point comme ATHENA, pas besoin de l'enlever
AND concept.vocabulary_id = codes_diagnostics.vocabulaire  --=>dans la bonne CIM (celle trouvée juste au-dessus)
LEFT JOIN omop.concept_relationship ON concept_relationship.concept_id_1 = concept.concept_id  --=>on suit la flèche « Maps to » qui part du code CIM vers son concept standard
AND concept_relationship.relationship_id = 'Maps to' AND concept_relationship.invalid_reason IS NULL;  --=>seulement la flèche « Maps to », et seulement si elle est encore valide