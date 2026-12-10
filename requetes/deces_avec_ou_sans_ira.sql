-- ================================================================================
-- requetes/deces_avec_ou_sans_ira.sql => comparaison de la mortalite hospitaliere
-- => on distingue les patients avec et sans diagnostic d'IRA
-- => on utilise les diagnostics OMOP et les statuts de deces des sources
-- => on exclut du calcul du taux les patients dont le statut reste inconnu
-- =================================================================================

WITH ira_codee AS ( -- => on identifie les patients ayant un diagnostic d'IRA
SELECT DISTINCT person_id -- => chaque patient est compte une seule fois
FROM omop.condition_occurrence -- => table standardisee des diagnostics
WHERE condition_concept_id IN ( -- => on recherche le concept IRA et ses descendants
SELECT descendant_concept_id -- => identifiants des concepts descendants
FROM omop.concept_ancestor -- => table de la hierarchie des concepts
WHERE ancestor_concept_id = 197320 -- => concept standard Acute kidney injury
) -- => fin de la recherche des descendants
), -- => fin de la selection des patients IRA

-- =======================================
-- 1. Mortalite hospitaliere MIMIC et eICU
-- =======================================

statuts AS ( -- => on rassemble les statuts hospitaliers des deux sources
SELECT v.person_id, -- => identifiant du patient dans OMOP
CASE WHEN a.hospital_expire_flag = 1 THEN 1 -- => patient decede
WHEN a.hospital_expire_flag = 0 THEN 0 -- => patient vivant
ELSE NULL END AS deces -- => statut inconnu
FROM src_mimic.admissions a -- => table brute des hospitalisations MIMIC
JOIN omop.visit_occurrence v -- => on retrouve le sejour dans OMOP
ON v.visit_occurrence_id = a.hadm_id -- => meme identifiant de sejour
AND v.person_id = a.subject_id -- => meme patient

UNION ALL -- => on ajoute les statuts hospitaliers eICU

SELECT v.person_id, -- => identifiant du patient dans OMOP
CASE WHEN p.hospitaldischargestatus = 'Expired' THEN 1 -- => patient decede
WHEN p.hospitaldischargestatus = 'Alive' THEN 0 -- => patient vivant
ELSE NULL END AS deces -- => statut inconnu
FROM src_eicu.patient p -- => table brute des sejours eICU
JOIN omop.visit_occurrence v -- => on retrouve le sejour dans OMOP
ON v.visit_occurrence_id = 200000000 + p.patientunitstayid -- => identifiant transforme du sejour
), -- => fin du regroupement des statuts

mortalite AS ( -- => on determine le statut de chaque patient
SELECT person_id, -- => identifiant du patient
CASE WHEN MAX(deces) = 1 THEN 1 -- => au moins un deces hospitalier enregistre
WHEN COUNT(deces) = COUNT(*) THEN MAX(deces) -- => vivant si tous les statuts sont connus et sans deces
ELSE NULL END AS deces -- => statut indetermine si aucun deces connu et au moins un statut manquant
FROM statuts -- => statuts hospitaliers des deux sources
GROUP BY person_id -- => une seule ligne par patient
) -- => fin du calcul individuel

-- ================================
-- 2. Comparaison avec et sans IRA
-- ================================

SELECT CASE WHEN p.person_id >= 100000000 THEN 'eICU' ELSE 'MIMIC' END AS source, -- => on distingue les deux sources
CASE WHEN i.person_id IS NOT NULL THEN 'Avec IRA' ELSE 'Sans IRA codee' END AS groupe, -- => on distingue les groupes
COUNT(*) AS patients_total, -- => nombre total de patients
COUNT(m.deces) AS patients_evaluables, -- => patients dont le statut est determine
SUM(CASE WHEN m.deces = 1 THEN 1 ELSE 0 END) AS patients_decedes, -- => nombre de patients decedes
SUM(CASE WHEN m.deces = 0 THEN 1 ELSE 0 END) AS patients_vivants, -- => nombre de patients vivants
SUM(CASE WHEN m.deces IS NULL THEN 1 ELSE 0 END) AS statut_inconnu, -- => nombre de patients non evaluables
ROUND(100.0 * SUM(CASE WHEN m.deces = 1 THEN 1 ELSE 0 END) / NULLIF(COUNT(m.deces), 0), 2) AS taux_mortalite -- => pourcentage de deces parmi les patients evaluables
FROM omop.person p -- => on part de tous les patients integres
LEFT JOIN ira_codee i ON p.person_id = i.person_id -- => on identifie les patients avec IRA
LEFT JOIN mortalite m ON p.person_id = m.person_id -- => on retrouve leur statut hospitalier
GROUP BY source, groupe -- => on regroupe par source et statut IRA
ORDER BY source, groupe; -- => on affiche les resultats