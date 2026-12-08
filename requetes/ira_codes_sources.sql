-- =============================================================================
-- requetes/ira_codes_sources.sql=> on cherche combien de patients ont une IRA en regardant les codes de diagnostic d'origine
-- =>ce qu'on cherche à faire => compter les patients en IRA dans MIMIC et dans eICU
-- =>comment faire ?=> on regarde le code CIM que l'hôpital a écrit pour chaque diagnostic (colonne condition_source_value)
-- =>les codes de l'IRA => en CIM-9 ils commencent tous par 584 (584.5 à 584.9), en CIM-10 ils commencent tous par N17 (N17.0 à N17.9)
-- =>défaut méthode => c'est nous qui devons lister tous les codes de l'IRA, dans la CIM-9 et dans la CIM-10
-- =>si on en oublie un, on rate des patients sans le savoir =>c'est notre 1re façon de trouver l'IRA. On en a 3 au total
-- =>1/ les codes CIM écrits à la main (ce fichier)
-- =>2/ le concept standard 197320 « Acute kidney injury » (fichier ira_concept_standard.sql). ATHENA a déjà relié tous les codes IRA à ce concept on n'a plus besoin de les lister
-- =>3/ la créatinine dans le sang 
-- =>à la fin on compare les 3 nombres
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Combien de patients de MIMIC ont un code d'IRA
-- -----------------------------------------------------------------------------
SELECT COUNT(DISTINCT person_id) AS patients_ira_mimic  --=>on compte les patients et pas les diagnostics. DISTINCT compte chaque patient une seule fois même s'il a plusieurs codes d'IRA
FROM omop.condition_occurrence  --=>la table OMOP où on a rangé tous les diagnostics des deux bases (fichier 04)
WHERE (condition_source_value LIKE '584%' OR condition_source_value LIKE 'N17%')  --=>les codes qui commencent par 584 (CIM-9) ou N17 (CIM-10). Le % veut dire « n'importe quoi après ». Les parenthèses sont obligatoires pour que le OR soit vérifié avant le AND(priorité)
AND person_id < 100000000;  --=>seulement les patients de MIMIC =>leur numéro est inférieur à 100 millions

-- --------------------------------------------------------
-- 2. Combien de patients d'eICU ont un code d'IRA
-- --------------------------------------------------------
SELECT COUNT(DISTINCT person_id) AS patients_ira_eicu  --=>pareil chaque patient compté une seule fois
FROM omop.condition_occurrence --=>la même table des diagnostics
WHERE (condition_source_value LIKE '584%' OR condition_source_value LIKE 'N17%') --=>les mêmes codes d'IRA
AND person_id >= 100000000;  --=>seulement les patients d'eICU =>leur numéro est à partir de 100 millions

-- -----------------------------------------------------------------------------
-- 3. Le détail, code par code=>on veut voir quels codes d'IRA les hôpitaux utilisent le plus, et vérifier qu'on n'en a oublié aucun
-- -----------------------------------------------------------------------------
SELECT condition_source_value AS code,  --=>le code CIM comme l'hôpital l'a écrit =>sans point dans MIMIC, avec point dans eICU<=
COUNT(DISTINCT person_id) AS patients  --=>combien de patients différents ont reçu ce code
FROM omop.condition_occurrence  --=>la même table des diagnostics
WHERE condition_source_value LIKE '584%' OR condition_source_value LIKE 'N17%'  --=>les mêmes codes d'IRA
GROUP BY condition_source_value  --=>un groupe = un code pour compter les patients de chaque code
ORDER BY patients DESC;  --=>du code le plus fréquent au moins fréquent =>DESC = ordre décroissant