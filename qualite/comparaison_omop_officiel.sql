-- =============================================================================
-- qualite/comparaison_omop_officiel.sql=> on compare notre OMOP de MIMIC avec la version OMOP officielle pour vérifier la robustesse de notre étude
-- =>Notre travail = notre OMOP de MIMIC. Le corrigé = l'OMOP de MIMIC fait par les experts OHDSI =>on veut regarder ce qui est similaire/diff et on explique pourquoi
-- Selon Kahn, c'est le concept de validation =>comparer à une référence extérieure alors que fichier controle_qualite.sql était la vérification de nos règmes
-- =>on compare seulement MIMIC, car il n'existe pas d'OMOP officiel pour eICU
-- =>chaque comparaison donne 2 nombres => le nôtre, puis celui de l'officiel
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 0. On charge les tables officielles qui sont dans donnees/omop_officiel. On les met dans des tables temporaires pour pouvoir les interroger comme les nôtres
-- -----------------------------------------------------------------------------
CREATE TEMP TABLE officiel_person AS  --TEMP=> une table temporaire qui disparaît quand on ferme la base
SELECT * FROM read_csv('donnees/omop_officiel/mimic-iv-demo-data-in-the-omop-common-data-model-0.9/1_omop_data_csv/person.csv', header=true, sample_size=-1);  --=>les patients officiels. read_csv lit lit le fichier,sample_size=-1 => DuckDB lit tout le fichier pour bien deviner si chaque colonne contient des nombres ou du texte
CREATE TEMP TABLE officiel_visit AS  --=>les séjours officiels
SELECT * FROM read_csv('donnees/omop_officiel/mimic-iv-demo-data-in-the-omop-common-data-model-0.9/1_omop_data_csv/visit_occurrence.csv', header=true, sample_size=-1);
CREATE TEMP TABLE officiel_condition AS  --=>les diagnostics officiels
SELECT * FROM read_csv('donnees/omop_officiel/mimic-iv-demo-data-in-the-omop-common-data-model-0.9/1_omop_data_csv/condition_occurrence.csv', header=true, sample_size=-1);

-- -----------------------------------------------------------------------------
-- 1. Les patients
-- -----------------------------------------------------------------------------
SELECT COUNT(*) AS nos_patients_mimic  --=>on compte nos patients MIMIC
FROM omop.person  --=>notre table des patients
WHERE person_id < 100000000;  --=>on garde seulement les patients MIMIC (numéro < 100 millions). On doit trouver 100 car MIMIC-IV demo contient exactement 100 patients
SELECT COUNT(*) AS patients_officiels  --=>on compte les patients officiels
FROM officiel_person;  --=>On doit trouver 100 car l'officiel part des mêmes 100 patients de MIMIC-IV demo
SELECT COUNT(*) AS patients_en_commun  --=>on compte les patients qu'on retrouve des deux côtés
FROM omop.person  --=>notre table des patients
JOIN officiel_person ON officiel_person.person_source_value = person.person_id;  --=>l'officiel a donné d'autres numéros aux patients, mais il garde le numéro MIMIC d'origine dans person_source_value. On relie les deux par ce numéro. On doit trouver 100

SELECT COUNT(*) AS meme_sexe_meme_naissance  --=>on compte les patients qui ont le même sexe et la même année de naissance des deux côtés
FROM omop.person  --=>notre table des patients
JOIN officiel_person ON officiel_person.person_source_value = person.person_id  --=>on relie chaque patient à son double officiel
WHERE officiel_person.gender_concept_id = person.gender_concept_id  --=>même sexe
AND officiel_person.year_of_birth = person.year_of_birth;  --=>même année de naissance. Si on trouve 100=> on a fait le même calcul que les experts

-- -----------------------------------------------------------------------------
-- 2. Les séjours
-- =>nous, un séjour = une hospitalisation. 
-- -----------------------------------------------------------------------------
SELECT COUNT(*) AS nos_sejours_mimic  --=>on compte nos séjours MIMIC
FROM omop.visit_occurrence  --=>notre table des séjours
WHERE person_id < 100000000; --=>seulement MIMIC. On doit trouver 275

SELECT COUNT(*) AS sejours_officiels --=>on compte tous les séjours officiels
FROM officiel_visit; --=>on compte tous les séjours officiels. On doit trouver 852 car l'officiel découpe les séjours autrement :6 types de séjours dont les passages aux urgences

SELECT visit_concept_id,  --=>le type de séjour (un numéro de concept OMOP)
COUNT(*) AS sejours  --=>combien de séjours de ce type
FROM officiel_visit  --=>les séjours officiels
GROUP BY visit_concept_id  --=>un groupe = un type de séjour
ORDER BY sejours DESC;  --=>du type le plus fréquent au moins fréquent

SELECT COUNT(DISTINCT visit_occurrence_id) AS sejours_officiels_avec_diagnostic  --=>on compte les séjours officiels qui ont au moins un diagnostic (DISTINCT = chaque séjour une seule fois)
FROM officiel_condition;  --=>On doit trouver 275 exactement le nombre de nos hospitalisations

-- -----------------------------------------------------------------------------
-- 3. Les diagnostics
-- =>l'officiel range aussi dans cette table les rythmes cardiaques notés en réa (ex Sinus Rhythm) et pas seulement les codes CIM
-- -----------------------------------------------------------------------------
SELECT COUNT(*) AS nos_diagnostics_mimic  --=>on compte nos diagnostics MIMIC
FROM omop.condition_occurrence  --=>notre table des diagnostics
WHERE person_id < 100000000;  --=>On doit trouver 4774
SELECT COUNT(*) AS diagnostics_officiels  --=>on compte tous les diagnostics officiels
FROM officiel_condition;  --=>On doit trouver 16441
SELECT condition_type_concept_id,  --=>l'étiquette qui dit d'où vient le diagnostic => 32821 = un code CIM, 32817 = une note du dossier patient (surtout des rythmes cardiaques dans l'officiel)
COUNT(*) AS diagnostics  --=>combien de diagnostics de chaque origine
FROM officiel_condition  --=>les diagnostics officiels
GROUP BY condition_type_concept_id;  --=>un groupe = une origine. 

SELECT condition_source_value,  --=>le code ou le texte d'origine
COUNT(*) AS diagnostics  --=>combien de fois il apparaît
FROM officiel_condition  --=>les diagnostics officiels
GROUP BY condition_source_value  --=>un groupe = un code
ORDER BY diagnostics DESC  --=>du plus fréquent au moins fréquent
LIMIT 5;  --LIMIT=> on affiche seulement les 5 codes les plus fréquents. On doit voir surtout des rythmes cardiaques (ex Sinus Rhythm = rythme normal du cœur) ce qui montre que l'officiel range aussi ces informations dans la table des diagnostics

SELECT COUNT(*) AS nos_diagnostics_non_alignes  --=>on compte nos diagnostics MIMIC sans concept standard
FROM omop.condition_occurrence  --=>notre table des diagnostics
WHERE condition_concept_id = 0 AND person_id < 100000000;  --=>concept 0 et patient MIMIC. On doit trouver 54

SELECT COUNT(*) AS diagnostics_officiels_non_alignes  --=>on compte les diagnostics officiels sans concept
FROM officiel_condition  --=>les diagnostics officiels
WHERE condition_concept_id = 0;  --=>On doit trouver 0 car les experts ont créé leurs propres concepts pour les codes qui n'avaient pas d'équivalent

-- -----------------------------------------------------------------------------
-- 4. L'IRA => on lance les mêmes requêtes que dans nos fichiers requetes sur nous et sur l'officiel
-- -----------------------------------------------------------------------------
SELECT COUNT(DISTINCT person_id) AS nos_patients_ira_codes  --=>1re définition chez nous => les codes 584 et N17
FROM omop.condition_occurrence  --=>notre table des diagnostics
WHERE (condition_source_value LIKE '584%' OR condition_source_value LIKE 'N17%')  --=>les codes de l'IRA
AND person_id < 100000000;  --=>seulement MIMIC. On doit trouver 35

SELECT COUNT(DISTINCT person_id) AS patients_ira_codes_officiel  --=>1re définition dans l'officiel
FROM officiel_condition  --=>les diagnostics officiels
WHERE condition_source_value LIKE '584%' OR condition_source_value LIKE 'N17%';  --=>les mêmes codes. On doit trouver 35

SELECT COUNT(DISTINCT person_id) AS nos_patients_ira_concept  --=>2e définition chez nous => le concept 197320 et ses enfants
FROM omop.condition_occurrence  --=>notre table des diagnostics
WHERE condition_concept_id IN (SELECT descendant_concept_id FROM omop.concept_ancestor WHERE ancestor_concept_id = 197320)  --=>l'IRA et tous ses enfants
AND person_id < 100000000;  --=>seulement MIMIC. On doit trouver 35

SELECT COUNT(DISTINCT person_id) AS patients_ira_concept_officiel  --=>2e définition dans l'officiel, avec le même arbre SNOMED
FROM officiel_condition  --=>les diagnostics officiels
WHERE condition_concept_id IN (SELECT descendant_concept_id FROM omop.concept_ancestor WHERE ancestor_concept_id = 197320);  --=>l'IRA et ses enfants. On doit trouver 32, la partie 5 explique pourquoi

-- -----------------------------------------------------------------------------
-- 5. Pourquoi on trouve 35 patients IRA chez nous et seulement 32 dans l'officiel ?
-- =>les deux entrepôts ont les mêmes codes d'IRA mais ils ne les ont pas traduits pareil ->on affiche pour chaque code d'IRA le concept choisi par l'officiel
-- -----------------------------------------------------------------------------
SELECT condition_source_value,  --=>le code d'IRA écrit par l'hôpital (ex N170)
condition_concept_id,  --=>le concept standard en lequel l'officiel l'a traduit
COUNT(DISTINCT person_id) AS patients  --=>combien de patients ont ce code traduit de cette façon
FROM officiel_condition  --=>les diagnostics officiels
WHERE condition_source_value LIKE '584%' OR condition_source_value LIKE 'N17%'  --=>seulement les codes de l'IRA
GROUP BY condition_source_value, condition_concept_id  --=>un groupe = un code et sa traduction
ORDER BY condition_source_value;  --=>on range par code pour lire plus facilement

-- résultat obtenu (09/12) => dans l'officiel, le code N170 est traduit en 444044 « Acute tubular necrosis »
-- =>dans l'arbre SNOMED, ce concept n'est pas un enfant de l'IRA (197320). La requête « IRA et ses enfants » ne le trouve donc pas et 3 patients ne sont pas comptés
-- =>chez nous, le même code N170 est traduit en 45757466 « Acute renal failure due to tubular necrosis », qui est bien un enfant de l'IRA. Tous les patients sont donc trouvés
-- explication => l'officiel date de 2021 et notre dictionnaire ATHENA de 2026. Entre temps, la traduction de N170 a changé
-- DONC la version du dictionnaire ATHENA peut changer le résultat d'une étude