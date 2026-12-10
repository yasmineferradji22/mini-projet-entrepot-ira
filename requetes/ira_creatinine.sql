-- ============================================================================
-- requetes/ira_creatinine.sql ==> identification biologique de l'IRA dans OMOP
-- => definition KDIGO simplifiee : hausse de creatinine d'au moins 0,3 mg/dL en 48 h ou d'au moins 50 % en 7 jours (sans le critere de diurese)
-- => on compare deux mesures du meme sejour sur une periode maximale de 7 jours
-- => une seule requete pour MIMIC et eICU
-- ============================================================================

WITH creatinines AS ( -- => on selectionne les mesures pour notre requete
SELECT person_id, -- => identifiant du patient
visit_occurrence_id, -- => identifiant du sejour
measurement_datetime, -- => date et heure de la mesure
value_as_number -- => valeur numerique de la creatinine
FROM omop.measurement -- => on utilise la table standardisee pour notre ETL 05
WHERE measurement_concept_id = 3016723 -- => concept LOINC de la creatinine serique ou plasmatique
AND unit_concept_id = 8840 -- => on garde uniquement les  mesures en mg/dL
AND value_as_number > 0 -- => on exclut les valeurs nulles, negatives ou egales a zero
AND measurement_datetime IS NOT NULL -- => on garde les mesures datees
AND visit_occurrence_id IS NOT NULL -- => on garde les mesures rattachees a un sejour
), -- => fin de la selection de creatinines

patients_ira AS ( -- => on recherche les augmentations de creatinine
SELECT c1.person_id, -- => identifiant du patient
MAX(CASE WHEN c2.value_as_number >= 1.5 * c1.value_as_number -- => critere 1 : creatinine multipliee par au moins 1,5 en 7 jours
OR (c2.value_as_number - c1.value_as_number >= 0.3 -- => critere 2 : hausse d'au moins 0,3 mg/dL...
AND c2.measurement_datetime <= c1.measurement_datetime + INTERVAL '48 hours') -- => ... en 48 heures au plus
THEN 1 ELSE 0 END) AS ira_biologique -- => 1 si au moins un des deux criteres est rempli, sinon 0
FROM creatinines c1 -- => premiere mesure de creatinine
JOIN creatinines c2 -- => deuxieme mesure de creatinine
ON c1.person_id = c2.person_id -- => Les deux mesures appartiennent au meme patient
AND c1.visit_occurrence_id = c2.visit_occurrence_id -- => Les deux mesures appartiennent au meme sejour
AND c2.measurement_datetime > c1.measurement_datetime -- => la deuxieme mesure doit etre posterieure a la premiere
AND c2.measurement_datetime <= c1.measurement_datetime + INTERVAL '7 days' -- => HORS COURS A VERIFIER (INTERVAL) : Les mesures sont espacees de 7 jours maximum
GROUP BY c1.person_id -- => une seule ligne par patient pour eviter les doubles comptages
) -- => fin de l'identification des patients

SELECT CASE WHEN person_id >= 100000000 THEN 'eICU' ELSE 'MIMIC' END AS source, -- => on distingue les deux sources grace aux identifiants patients
COUNT(*) AS patients_evaluables, -- => nombre de patients ayant au moins deux mesures comparables
SUM(ira_biologique) AS patients_ira, -- => nombre de patients remplissant le critere biologique
COUNT(*) - SUM(ira_biologique) AS patients_sans_critere_ira, -- => nombre de patients evaluables ne remplissant pas le critere
ROUND(100.0 * SUM(ira_biologique) / COUNT(*), 2) AS pourcentage_ira -- => pourcentage d'IRA parmi les patients evaluables
FROM patients_ira -- => on utilise les resultats individuels
GROUP BY source -- => on regroupe les resultats par source
ORDER BY source; -- => on affiche les resultats par source