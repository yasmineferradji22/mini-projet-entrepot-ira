-- ========================================================================
-- requetes/comparaison_ira.sql => comparaison de l'IRA codee et biologique
-- => on utilise le concept SNOMED et ses descendants pour les diagnostics
-- => on utilise la definition KDIGO simplifiee pour la creatinine
-- => on prepare les effectifs necessaires au diagramme de Venn
-- =========================================================================

WITH ira_codee AS ( -- => on identifie les patients ayant un diagnostic d'IRA
SELECT DISTINCT person_id -- => chaque patient est compte une seule fois
FROM omop.condition_occurrence -- => table standardisee des diagnostics
WHERE condition_concept_id IN ( -- ==> on recherche le concept IRA et ses descendants
SELECT descendant_concept_id -- => identifiants des concepts descendants
FROM omop.concept_ancestor -- => table de la hierarchie des concepts
WHERE ancestor_concept_id = 197320 -- => concept standard Acute kidney injury
) -- => fin de la recherche des descendants
), -- => fin de la selection des diagnostics

creatinines AS ( -- => on selectionne les creatinines utiles au calcul KDIGO
SELECT person_id, -- => identifiant du patient
visit_occurrence_id, -- => identifiant du sejour
measurement_datetime, -- => date et heure de la mesure
value_as_number -- => valeur numerique de la creatinine
FROM omop.measurement -- => table standardisee des analyses biologiques
WHERE measurement_concept_id = 3016723 -- => concept LOINC de la creatinine serique ou plasmatique
AND unit_concept_id = 8840 -- => on garde les mesures en mg/dL
AND value_as_number > 0 -- => on garde les valeurs strictement positives
AND measurement_datetime IS NOT NULL -- => on garde les mesures datees
AND visit_occurrence_id IS NOT NULL -- => on garde les mesures rattachees a un sejour
), -- => fin de la selection des creatinines
ira_biologique AS ( -- => on applique la meme definition KDIGO que dans ira_creatinine.sql
SELECT c1.person_id, -- => identifiant du patient
MAX(CASE WHEN c2.value_as_number >= 1.5 * c1.value_as_number -- => critere 1 : hausse d'au moins 50 % en 7 jours
OR (c2.value_as_number - c1.value_as_number >= 0.3 --=> critere 2 : hausse d'au moins 0,3 mg/dL
AND c2.measurement_datetime <= c1.measurement_datetime + INTERVAL '48 hours') -- => hausse en 48 heures maximum
THEN 1 ELSE 0 END) AS ira -- => 1 si au moins un des deux criteres est atteint
FROM creatinines c1 -- => premiere mesure
JOIN creatinines c2 -- => deuxieme mesure
ON c1.person_id = c2.person_id -- => meme patient
AND c1.visit_occurrence_id = c2.visit_occurrence_id -- => meme sejour
AND c2.measurement_datetime > c1.measurement_datetime -- => deuxieme mesure posterieure
AND c2.measurement_datetime <= c1.measurement_datetime + INTERVAL '7 days' -- => HORS COURS : fenetre maximale de sept jours
GROUP BY c1.person_id -- => une seule ligne par patient
) -- => fin du calcul biologique

SELECT CASE WHEN p.person_id >= 100000000 THEN 'eICU' ELSE 'MIMIC' END AS source, -- => on distingue les deux sources 
COUNT(*) AS patients_total, -- => nombre total de patients dans notre entrepot
COUNT(b.person_id)  AS patients_evaluables, -- => patients evaluables biologiquement
COUNT(c.person_id) AS ira_codee_total, -- => patients ayant un diagnostic d'IRA
SUM(CASE WHEN b.ira = 1 THEN 1 ELSE 0 END) AS ira_biologique_total, -- => patients remplissant le critere biologique
SUM(CASE WHEN c.person_id IS NOT NULL AND b.ira = 0 THEN 1 ELSE 0 END) AS codee_seulement, -- => diagnostic IRA mais critere biologique non atteint
SUM(CASE WHEN c.person_id IS NULL AND b.ira = 1 THEN 1 ELSE 0 END) AS biologique_seulement, -- => critere biologique atteint sans diagnostic IRA
SUM(CASE WHEN c.person_id IS NOT NULL AND b.ira = 1 THEN 1 ELSE 0 END) AS les_deux, -- => IRA codee et biologique
SUM(CASE WHEN c.person_id IS NULL AND b.ira = 0 THEN 1 ELSE 0 END) AS aucun_critere, -- => aucun des deux criteres atteint chez les patients evaluables
SUM(CASE WHEN b.person_id IS NULL THEN 1 ELSE 0 END) AS non_evaluables, -- => patients sans mesures biologiques comparables
SUM(CASE WHEN c.person_id IS NOT NULL AND b.person_id IS NULL THEN 1 ELSE 0 END) AS codee_non_evaluable -- => patients avec diagnostic IRA non evaluables biologiquement
FROM omop.person p -- => on part de tous les patients de notre entrepot
LEFT JOIN ira_codee c ON p.person_id = c.person_id -- => on recherche les diagnostics sans exclure les autres patients
LEFT JOIN ira_biologique b ON p.person_id = b.person_id -- => on recherche les resultats biologiques sans exclure les patients non evaluables
GROUP BY source --=> on regroupe les resultats par source
ORDER BY source; -- => on affiche les resultats