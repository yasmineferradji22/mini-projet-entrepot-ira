-- =============================================================================
-- requetes/ira_concept_standard.sql=> on cherche combien de patients ont une IRA, en utilisant le concept standard au lieu des codes
-- =>ce qu'on cherche à faire => compter les mêmes patients que dans ira_codes_sources.sql mais sans écrire un seul code CIM
-- =>comment faire ? => dans le fichier 04, chaque code de diagnostic a été traduit en un numéro commun grâce à ATHENA. Tous les codes de l'IRA (584.9, 5849, N17.9, N179...) ont reçu le même numéro 197320 « Acute kidney injury ». On cherche donc juste ce numéro
-- =>en plus on prend ses enfants grâce à la table concept_ancestor => concept de la hiérarchie comme dans la partie 5d du TP OMOP
--=>ex « nécrose tubulaire aiguë » est un sous-type de l'IRA donc elle est comptée aussi
-- =>c'est notre 2e façon de trouver l'IRA. On compare avec la 1e (les codes écrits à la main)
-- =>si on trouve plus de patients alors la hiérarchie a trouvé des IRA que notre liste de codes avait ratées
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Combien de patients de MIMIC ont une IRA (concept 197320 ou un de ses enfants) ?
-- -----------------------------------------------------------------------------
SELECT COUNT(DISTINCT person_id) AS patients_ira_mimic  --=>on compte chaque patient une seule fois
FROM omop.condition_occurrence  --=>provient de la table OMOP des diagnostics (fichier 04)
WHERE condition_concept_id IN (SELECT descendant_concept_id FROM omop.concept_ancestor WHERE ancestor_concept_id = 197320)  --=>la sous-requête donne la liste de l'IRA et de tous ses enfants (dans concept_ancestor, l'IRA est aussi rangée comme descendante d'elle-même). On garde les diagnostics dont le concept est dans cette liste 
AND person_id < 100000000; --=>seulement les patients de MIMIC (numéro <100 millions)

-- -----------------------------------------------------------------------------
-- 2. Combien de patients d'eICU ont une IRA (concept 197320 ou un de ses enfants) ?
-- -----------------------------------------------------------------------------
SELECT COUNT(DISTINCT person_id) AS patients_ira_eicu  --=>pareil, chaque patient compté une seule fois
FROM omop.condition_occurrence  --=>la même table des diagnostics
WHERE condition_concept_id IN (SELECT descendant_concept_id FROM omop.concept_ancestor WHERE ancestor_concept_id = 197320)  --=>la même liste, l'IRA et ses enfants
AND person_id >= 100000000;  --=>seulement les patients d'eICU (numéro > ou = 100 millions)

-- -----------------------------------------------------------------------------
-- 3. Les codes d'origine qu'on a trouvés grâce au concept standard =>on regarde quels codes CIM se cachent derrière, pour les comparer avec notre liste 584% et N17%
-- -----------------------------------------------------------------------------
SELECT condition_source_value AS code,  --=>le code CIM tel que l'hôpital l'a écrit
COUNT(DISTINCT person_id) AS patients  --=>combien de patients ont ce code
FROM omop.condition_occurrence  --=>la même table des diagnostics
WHERE condition_concept_id IN (SELECT descendant_concept_id FROM omop.concept_ancestor WHERE ancestor_concept_id = 197320)  --=>l'IRA et ses enfants
GROUP BY condition_source_value  --=>un groupe = un code
ORDER BY patients DESC;  --=>du plus fréquent au moins fréquent