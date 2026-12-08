-- =============================================================================
-- requetes/ira_sous_types.sql=> on regarde quelles formes précises de l'IRA ont nos patients
--=>on sait que dans SNOMED les maladies sont rangées comme un arbre généalogique
-- =>l'IRA (197320) est le parent, ses enfants sont des formes plus précises (ex : nécrose tubulaire aiguë)
-- =>ce qu'on cherche à faire => 1 savoir combien de formes précises de l'IRA existent dans SNOMED
-- =>2 savoir lesquelles nos patients ont vraiment, avec leur nom précis et le nombre de patients pour chacune
-- => ça nous permet de montrer ce que la standardisation apporte =>avec un seul numéro (197320) on retrouve toute la famille de l'IRA, sans connaître les codes de chaque forme
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Combien de formes de l'IRA existent dans SNOMED =>on compte tous les enfants de l'IRA dans l'arbre même ceux qu'aucun de nos patients n'a
-- -----------------------------------------------------------------------------
SELECT COUNT(*) AS nombre_de_sous_types --=>on compte les lignes trouvées
FROM omop.concept_ancestor --=>la table ATHENA de l'arbre généalogique (une ligne = un parent et un de ses descendants)
WHERE ancestor_concept_id = 197320;  --=>on garde les lignes où le parent est l'IRA. Chaque ligne est donc une forme de l'IRA et l'IRA est comptée aussi

-- -----------------------------------------------------------------------------
-- 2. Les formes de l'IRA que nos patients ont vraiment=>dans condition_occurrence on a que des numéros de concept (ex 197320). Pour avoir le nom précis on va le chercher dans la table concept
-- -----------------------------------------------------------------------------
SELECT concept.concept_id,  --=>le numéro du concept SNOMED (ex 197320)
concept.concept_name,  --=>son nom précis en anglais (ex =>Acute kidney injury)
COUNT(DISTINCT condition_occurrence.person_id) AS patients  --=>combien de patients différents ont cette forme d'IRA avec chaque patient compté une seule fois d'où le distinct
FROM omop.condition_occurrence  --=>la table OMOP de tous nos diagnostics (fichier 04)
JOIN omop.concept ON concept.concept_id = condition_occurrence.condition_concept_id  --=>on relie chaque diagnostic à la table concept (le dictionnaire ATHENA) pour récupérer son nom
WHERE condition_occurrence.condition_concept_id IN (SELECT descendant_concept_id FROM omop.concept_ancestor WHERE ancestor_concept_id = 197320)  --=>on garde seulement les diagnostics qui sont l'IRA ou un de ses enfants =>même liste que dans ira_concept_standard.sql
GROUP BY concept.concept_id, concept.concept_name  --=>on fait un groupe par forme d'IRA, pour compter les patients de chacune
ORDER BY patients DESC;  --=>on trie de la forme la plus fréquente à la moins fréquente