-- =============================================================================
-- qualite/controle_qualite.sql=> on vérifie la qualité de notre entrepôt OMOP avec des critères simples
-- pourquoi ce fichier ? => dans le cours Données massives (Health Data Hub), la dernière étape de la standardisation vers OMOP est la « validation de la qualité de la base standardisée »
-- Avant d'utiliser les données pour une étude, il faut vérifier qu'elles ne contiennent pas d'erreurs, surtout quand un programme les a transformées tout seul
-- On va s'inspirer des outils OHDSI vus en TP section 2 (Achilles et DQD)
-- On range nos contrôles en 3 familles, comme le fait l'outil DQD =>ces 3 familles viennent d'un article de référence sur la qualité des données de santé (Kahn et al., 2016)
--  =>1/ conformité => les données respectent-elles les règles d'OMOP (ex : chaque diagnostic a bien un patient)
--  =>2/ complétude => manque-t-il des informations (ex : des diagnostics sans concept standard)
--  =>3/ plausibilité => les valeurs sont-elles crédibles (ex : pas de patient de 150 ans)
--  Chaque requête vérifie une seule chose et donne un seul nombre, dans la plupart des cas, on veut trouver 0 (0 veut dire qu'on n'a trouvé aucune erreur)
-- =============================================================================

-- =============================================================================
-- VUE D'ENSEMBLE => combien de lignes dans chaque table OMOP qu'on a remplie ?
-- =============================================================================

SELECT COUNT(*) AS nombre_patients  --=>COUNT(*) compte toutes les lignes 
FROM omop.person; --=>on compte dans la table des patients (remplie par le fichier 01). On doit trouver 1934 => 100 patients MIMIC + 1834 patients eICU
SELECT COUNT(*) AS nombre_sejours  --=>on compte les séjours
FROM omop.visit_occurrence;  --=>la table des séjours (remplie par le fichier 02). On doit trouver : 2787 (275 MIMIC + 2512 eICU)
SELECT COUNT(*) AS nombre_periodes_suivi  --=>on compte les périodes de suivi
FROM omop.observation_period;  --=>la table des périodes (remplie par le fichier 03). On doit trouver : 1934, une par patient
SELECT COUNT(*) AS nombre_diagnostics  --=>on compte les diagnostics
FROM omop.condition_occurrence;  --=>la table des diagnostics (fichier 04)
SELECT COUNT(*) AS nombre_correspondances_sarah --=>on compte les correspondances validées par Sarah
FROM omop.source_to_concept_map; --=>on compte dans la table qui relie un code de l'hôpital à son concept standard. Sarah la remplit avec son fichier et on ne garde que les lignes valide. Pour l'instant on doit trouver 6

-- =====================================================================
-- 1. CONFORMITÉ => les données respectent-elles les règles d'OMOP ?
-- =====================================================================

-- -----------------------------------------------------------------------------
-- 1a. Les séjours et diagnostics sans patient
--  =>Théoriquement, un séjour ou un diagnostic appartient toujours à un patient
--  =>si un séjour parle du patient n°555 alors ce patient doit exister dans la table person  sinon c'est une erreur
-- -----------------------------------------------------------------------------

SELECT COUNT(*) AS sejours_sans_patient  --=>on compte les séjours dont le patient n'existe pas dans la table person
FROM omop.visit_occurrence  --=>la table des séjours
WHERE person_id NOT IN (SELECT person_id FROM omop.person);  --=>NOT IN = le numéro du patient n'est pas dans la liste des patients. Attendu = 0
SELECT COUNT(*) AS diagnostics_sans_patient  --=>on compte les diagnostics dont le patient n'existe pas dans la table person
FROM omop.condition_occurrence  --=>la table des diagnostics
WHERE person_id NOT IN (SELECT person_id FROM omop.person);  --=>le patient du diagnostic n'existe pas. Attendu => 0
SELECT COUNT(*) AS diagnostics_sans_sejour  --=>on compte les diagnostics dont le séjour n'existe pas dans la table visit_occurrence
FROM omop.condition_occurrence  --=>la table des diagnostics
WHERE visit_occurrence_id NOT IN (SELECT visit_occurrence_id FROM omop.visit_occurrence);  --=>le séjour du diagnostic n'existe pas. Attendu => 0

-- -----------------------------------------------------------------------------
-- 1b. Les concepts standards
-- =>règle d'OMOP => dans la colonne condition_concept_id, on ne met que des concepts standards donc ceux qui servent à faire les requêtes
-- Pour savoir si un concept est standard, on regarde dans le dictionnaire ATHENA  => un concept standard a la lettre S dans la colonne standard_concept
-- -----------------------------------------------------------------------------

SELECT COUNT(*) AS concepts_non_standards  --=>on compte les diagnostics dont le concept n'est pas standard
FROM omop.condition_occurrence  --=>la table des diagnostics
JOIN omop.concept ON concept.concept_id = condition_occurrence.condition_concept_id  --=>on relie chaque diagnostic à son concept dans le dictionnaire ATHENA 
WHERE condition_occurrence.condition_concept_id <> 0  --=>on laisse de côté les diagnostics qui n'ont pas été traduits (concept 0) car ils n'ont pas de concept à vérifier
AND (concept.standard_concept IS NULL OR concept.standard_concept <> 'S');  --=>le concept n'a pas la lettre S. Attendu => 0, puisque « Maps to » mène toujours à un concept standard

-- -----------------------------------------------------------------------------
-- 1c. Le domaine des concepts
-- =>dans OMOP, chaque concept appartient à une grande famille appelée domaine (ex Condition = maladie, Observation = antécédent ou info sur le patient, Procedure = acte médical)
-- =>Théoriquement, la table des diagnostics (condition_occurrence) ne devrait contenir que des maladies (domaine Condition)
-- =>ex « antécédent de tabagisme » est du domaine Observation, il devrait donc aller dans la table OMOP observation et pas ici
-- -----------------------------------------------------------------------------

SELECT concept.domain_id,--=>le domaine du concept
COUNT(*) AS diagnostics --=>combien de diagnostics ont un concept de ce domaine
FROM omop.condition_occurrence  --=>la table des diagnostics
JOIN omop.concept ON concept.concept_id = condition_occurrence.condition_concept_id  --=>on relie au dictionnaire pour avoir le domaine
WHERE condition_occurrence.condition_concept_id <> 0  --=>seulement les diagnostics alignés
GROUP BY concept.domain_id  --=>un groupe = un domaine 
ORDER BY diagnostics DESC;  --=>du domaine le plus fréquent au moins fréquent. Attendu => surtout Condition et un peu d'autres domaines

-- =============================================================================
-- 2. COMPLÉTUDE => manque-t-il des informations ?
-- =============================================================================

SELECT COUNT(*) AS diagnostics_mimic_non_alignes  --=>on compte les diagnostics MIMIC sans concept standard
FROM omop.condition_occurrence  --=>la table des diagnostics
WHERE condition_concept_id = 0  --=>0 = aucun concept standard trouvé
AND person_id < 100000000;  --=>seulement les patients MIMIC (numéro < 100 millions). On doit trouver environ 54 (4774 diagnostics dont 4720 alignés)

SELECT COUNT(*) AS diagnostics_eicu_non_alignes  --=>on compte les diagnostics eICU sans concept standard
FROM omop.condition_occurrence  --=>la table des diagnostics
WHERE condition_concept_id = 0  --=>aucun concept standard trouvé
AND person_id >= 100000000;  --=>seulement les patients eICU. Attendu => environ 226 sur 43241

SELECT COUNT(*) AS patients_sexe_inconnu  --=>on compte les patients dont le sexe est inconnu
FROM omop.person  --=>la table des patients
WHERE gender_concept_id = 0;  --=>0 = sexe inconnu. Attendu => 0 

SELECT COUNT(*) AS patients_sans_sejour  --=>on compte les patients qui n'ont aucun séjour
FROM omop.person  --=>la table des patients
WHERE person_id NOT IN (SELECT person_id FROM omop.visit_occurrence);  --=>le patient n'apparaît dans aucun séjour. Attendu => 0

SELECT COUNT(*) AS patients_sans_diagnostic  --=>on compte les patients qui n'ont aucun diagnostic
FROM omop.person  --=>la table des patients
WHERE person_id NOT IN (SELECT person_id FROM omop.condition_occurrence);  -- le patient n'a aucun diagnostic dans l'entrepôt. Ici on ne s'attend pas forcément à 0 => dans eICU certains diagnostics n'ont que du texte sans code, on ne les a pas chargés. Ce nombre montre ce qu'on a perdu


-- =============================================================================
-- 3. PLAUSIBILITÉ => les valeurs sont-elles crédibles ?
-- =============================================================================

SELECT COUNT(*) AS sejours_a_l_envers  --=>on compte les séjours qui finissent avant de commencer
FROM omop.visit_occurrence  --=>la table des séjours
WHERE visit_end_date < visit_start_date;  --=>la date de sortie est avant la date d'entrée. Attendu => 0

SELECT COUNT(*) AS patients_age_impossible  --=>on compte les patients dont l'âge n'est pas crédible
FROM omop.person  --=>la table des patients
JOIN omop.observation_period ON observation_period.person_id = person.person_id  --=>on relie à la période de suivi pour avoir la date du 1er séjour
WHERE year(observation_period.observation_period_start_date) - person.year_of_birth < 18  --=> year prend l'année d'une date. Âge = année du 1er séjour - année de naissance (ex 2015-1950 = 65 ans). On cherche les patients de moins de 18 ans, il ne devrait pas y en avoir car on n'a gardé que des adultes
OR year(observation_period.observation_period_start_date) - person.year_of_birth > 120;  --=>ou plus de 120 ans. Attendu => 0

SELECT COUNT(*) AS diagnostics_hors_suivi  --=>on compte les diagnostics datés en dehors de la période de suivi du patient
FROM omop.condition_occurrence  --=>la table des diagnostics
JOIN omop.observation_period ON observation_period.person_id = condition_occurrence.person_id  --=>on relie chaque diagnostic à la période de suivi de son patient
WHERE condition_occurrence.condition_start_date < observation_period.observation_period_start_date  --=>daté avant le début du suivi
OR condition_occurrence.condition_start_date > observation_period.observation_period_end_date;  --=>ou après la fin du suivi. Attendu => quelques-uns dans eICU qui date certains diagnostics avant l'entrée en réa

-- =============================================================================
-- Contrôles sur la table measurement (analyses de biologie, fichier 05)
-- =============================================================================

SELECT COUNT(*) AS analyses_sans_patient --=> conformité, une analyse doit appartenir à un patient de l'entrepôt
FROM omop.measurement
WHERE person_id NOT IN (SELECT person_id FROM omop.person);
SELECT COUNT(*) AS analyses_sans_valeur --=> complétude, analyses chargées sans résultat en nombre
FROM omop.measurement
WHERE value_as_number IS NULL;
SELECT COUNT(*) AS creatinines_impossibles --=> plausibilité, créatinine du sang à 0 ou au-dessus de 30 mg/dL
FROM omop.measurement
WHERE measurement_concept_id = 3016723
AND (value_as_number <= 0 OR value_as_number > 30);