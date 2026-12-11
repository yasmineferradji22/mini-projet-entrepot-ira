-- ===========================================================================
-- qualite/creatinine_avant_apres.sql => comparaison KDIGO brut et OMOP
-- => on applique la meme definition biologique avant et apres standardisation
-- => on verifie les effectifs et les patients identifies individuellement
-- ===========================================================================

WITH creatinines AS (-- => on rassemble les mesures des differents modeles

-- ============================
-- 1. Les donnees brutes MIMIC
-- ============================

SELECT 'BRUT' AS modele, -- => indique le modele utilise
'MIMIC' AS source, -- => indique la source des donnees
CAST(l.subject_id AS VARCHAR) AS patient,-- => identifiant original du patient
CAST(l.hadm_id AS VARCHAR) AS sejour, -- => identifiant original du sejour
CAST(l.charttime AS TIMESTAMP) AS date_mesure, -- => date et heure de la mesure
CAST(l.valuenum AS DECIMAL(18,3)) AS creatinine -- => harmonise la precision numerique avec OMOP
FROM src_mimic.labevents l -- => table brute des analyses MIMIC
JOIN src_mimic.admissions a -- => on relie chaque mesure a son hospitalisation
ON a.hadm_id = l.hadm_id -- => meme numero de sejour
AND a.subject_id = l.subject_id -- => meme patient
WHERE l.itemid = 50912 -- => code source de la creatinine serique ou plasmatique
AND LOWER(TRIM(l.valueuom)) = 'mg/dl' -- => on garde les mesures en mg/dL
AND l.valuenum > 0 -- => on garde les valeurs strictement positives
AND l.charttime IS NOT NULL -- => on garde les mesures datees

UNION ALL -- => on ajoute les mesures eICU

-- ========================================
-- 2. Les donnees brutes eICU
-- ========================================

SELECT 'BRUT' AS modele, -- => indique le modele utilise
'eICU' AS source, -- => indique la source des donnees
p.uniquepid AS patient, -- => identifiant original du patient
CAST(l.patientunitstayid AS VARCHAR) AS sejour, -- => identifiant original du sejour
CAST(MAKE_DATE(p.hospitaldischargeyear, 1, 1) AS TIMESTAMP) + l.labresultoffset * INTERVAL '1 minute' AS date_mesure, -- => HORS COURS A VERIFIER : reconstruction de la chronologie relative
CAST(l.labresult AS DECIMAL(18,3)) AS creatinine -- => harmonise la precision numerique avec OMOP
FROM src_eicu.lab l -- => table brute des analyses eICU
JOIN src_eicu.patient p -- => on retrouve le patient correspondant
ON p.patientunitstayid = l.patientunitstayid -- => meme numero de sejour
WHERE l.labname = 'creatinine' -- => creatinine sanguine sous hypothese documentee
AND LOWER(TRIM(l.labmeasurenamesystem)) = 'mg/dl' -- => on garde les mesures en mg/dL
AND l.labresult  > 0 -- => on garde les valeurs strictement positives
AND l.labresultoffset IS NOT NULL -- => on garde les mesures avec une information temporelle
AND p.uniquepid IS NOT NULL -- => on garde les patients identifiables
AND CASE WHEN p.age = '> 89' THEN 90 ELSE CAST(p.age AS INTEGER) END >= 18 -- => on reproduit le filtre adulte de Yasmine

UNION ALL -- => on ajoute les mesures standardisees

-- ===========================================
-- 3. Les donnees standardisees OMOP
-- ===========================================

SELECT 'OMOP' AS modele, -- => indique le modele utilise
CASE WHEN m.person_id >=  100000000 THEN 'eICU' ELSE 'MIMIC' END AS source, -- => on distingue les deux sources 
p.person_source_value AS patient, -- => on retrouve l'identifiant original du patient
v.visit_source_value AS sejour, -- => on retrouve l'identifiant original du sejour
m.measurement_datetime AS date_mesure, -- => date et heure standardisees
m.value_as_number AS creatinine -- => valeur numerique standardisee
FROM omop.measurement m -- => table commune aux deux sources
JOIN omop.person p -- => on retrouve le patient
ON p.person_id = m.person_id -- => meme identifiant patient
JOIN omop.visit_occurrence v -- => on retrouve le sejour
ON v.visit_occurrence_id = m.visit_occurrence_id -- => meme identifiant du sejour
AND v.person_id = m.person_id -- => meme patient
WHERE m.measurement_concept_id = 3016723 -- => concept LOINC de la creatinine
AND m.unit_concept_id = 8840 -- => concept UCUM du mg/dl
AND m.value_as_number > 0 -- => on garde les valeurs strictement positives
AND m.measurement_datetime IS NOT NULL -- => on garde les mesures datees

), -- => fin du regroupement des mesures

-- =======================================================
-- 4. Application de la meme definition KDIGO simplifiee
-- =======================================================

patients_ira AS ( -- => on recherche les augmentations de creatinine
SELECT c1.modele, -- => modele brut ou OMOP
c1.source, -- => source MIMIC ou eICU
c1.patient, -- => identifiant original du patient
MAX(CASE WHEN c2.creatinine >= 1.5 * c1.creatinine -- => critere 1 : hausse d'au moins 50 % en 7 jours
OR (c2.creatinine - c1.creatinine >= 0.3 --=> critere 2 : hausse d'au moins 0,3 mg/dL
AND c2.date_mesure <= c1.date_mesure + INTERVAL '48 hours') -- => hausse en 48 heures maximum
THEN 1 ELSE 0 END) AS ira_biologique -- => 1 si au moins un des deux criteres est atteint
FROM creatinines c1 -- => premiere mesure
JOIN creatinines c2 -- => deuxieme mesure
ON c1.modele = c2.modele -- => meme modele
AND c1.source = c2.source -- => meme source
AND c1.patient = c2.patient -- => meme patient
AND c1.sejour = c2.sejour -- => meme sejour
AND c2.date_mesure > c1.date_mesure  -- => la deuxieme mesure doit etre posterieure
AND c2.date_mesure <= c1.date_mesure + INTERVAL '7 days'-- => fenetre maximale de sept jours
GROUP BY c1.modele, c1.source, c1.patient -- => une seule ligne par patient et par modele
), -- => fin du calcul KDIGO simplifie

-- ===========================================================
-- 5. Comparaison individuelle avant et apres standardisation
-- ===========================================================

comparaison AS ( -- => on compare les resultats pour chaque patient
SELECT source, -- => source des donnees 
patient, -- => identifiant original du patient
MAX(CASE WHEN modele = 'BRUT' THEN ira_biologique END) AS ira_brut, -- => resultat sur les donnees brutes
MAX(CASE WHEN modele = 'OMOP' THEN ira_biologique END) AS ira_omop -- => resultat sur les donnees OMOP
FROM patients_ira -- => on utilise les resultats individuels
GROUP BY source, patient -- => une seule ligne par patient
) -- => fin de la comparaison individuelle

SELECT source, -- => source MIMIC ou eICU
COUNT(ira_brut) AS evaluables_brut, -- => patients evaluables avant standardisation
COUNT(ira_omop) AS evaluables_omop, -- => patients evaluables apres standardisation
SUM(CASE WHEN ira_brut = 1 THEN 1 ELSE 0 END) AS ira_brut, -- => patients IRA avant standardisation
SUM(CASE WHEN ira_omop = 1 THEN 1 ELSE 0 END) AS ira_omop, -- => patients IRA apres standardisation
SUM(CASE WHEN comparaison.ira_brut IS DISTINCT FROM comparaison.ira_omop THEN 1 ELSE 0 END) AS discordances -- => HORS COURS A VERIFIER : compte les differences individuelles y compris les valeurs NULL
FROM comparaison -- => on utilise les resultats compares
GROUP BY source -- => on regroupe par source
ORDER BY source; -- => on affiche les resultats

