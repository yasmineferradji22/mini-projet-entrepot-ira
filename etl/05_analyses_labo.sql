-- =============================================================================
-- etl/05_analyses_labo.sql=> remplit la table OMOP measurement (une ligne = une analyse biologique)
-- =>on utilise les correspondances LOINC validees avec Usagi et ATHENA
-- =>3 parties : les unites, les analyses MIMIC et les analyses eICU
-- =============================================================================

-- =============================================================================
-- 1. Preparation des unites de mesure
-- =============================================================================

CREATE TEMP TABLE unites_labo AS -- => cree une table temporaire contenant les unites utiles pour nos analyses
SELECT CASE WHEN concept_code = '10*-3.eq/L' THEN 'meq/l' ELSE LOWER(TRIM(concept_code)) END AS unite, -- => harmonise le code UCUM des milliequivalents par litre avec l'unite source MIMIC
MIN(concept_id) AS concept_id -- => conserve un seul identifiant par unite normalisee pour eviter de multiplier les analyses lors de la jointure
FROM omop.concept -- => on utilise les concepts ATHENA deja charges dans notre entrepot
WHERE vocabulary_id = 'UCUM' -- => UCUM est le vocabulaire standard des unites de mesure
AND domain_id = 'Unit' -- => on garde uniquement les concepts appartenant au domaine des unites
AND standard_concept = 'S' -- => on garde uniquement les concepts standards
AND invalid_reason IS NULL -- => on garde uniquement les concepts encore valides
AND concept_code IN ('mg/dL', 'mmol/L', '10*-3.eq/L') -- => on selectionne les codes UCUM exacts des unites utiles pour nos analyses
GROUP BY unite; -- => on obtient une seule ligne par unite normalisee
-- =============================================================================
-- 2. Les analyses biologiques de MIMIC
-- ================================================================================================
-- => MIMIC identifie les analyses par un numero local appele  itemid
-- => on traduit ce numero en concept standard LOINC grace aux correspondances Usagi
-- => seules les correspondances validees sont chargees dans source_to_concept_map
-- => on conserve les analyses sans valeur numerique pour ne pas perdre l'information source
-- => on conserve aussi les analyses sans hospitalisation renseignee
-- =================================================================================================

INSERT INTO omop.measurement ( -- => on remplit la table measurement creee par le DDL officiel OMOP)
measurement_id, -- => identifiant unique de l'analyse biologique
person_id, -- => identifiant du patient
measurement_concept_id, -- => concept standard LOINC de l'analyse
measurement_date, -- => date de l'analyse
measurement_datetime, -- => date et heure de l'analyse
measurement_type_concept_id, -- => provenance de l'analyse
value_as_number, -- => resultat numerique
unit_concept_id, -- => concept standard de l'unite
range_low, -- => borne basse de l'intervalle de reference
range_high, -- => borne haute de l'intervalle de reference
visit_occurrence_id, -- => identifiant de l'hospitalisation
measurement_source_value, -- => code biologique original
measurement_source_concept_id, -- => concept du code source
unit_source_value, -- => unite originale
value_source_value -- => resultat original sous forme de texte
) -- => fin de la liste des colonnes à remplir

SELECT 
labevents.labevent_id, -- => measurement_id : on conserve le numero unique de l'analyse MIMIC
labevents.subject_id, -- => person_id : on conserve le numero du patient MIMIC
correspondances.target_concept_id, -- => measurement_concept_id : on recupere le concept LOINC valide dans Usagi 
CAST(labevents.charttime AS DATE), -- => measurement_date : on extrait uniquement la date de l'analyse
CAST(labevents.charttime AS TIMESTAMP), -- => measurement_datetime : on conserve aussi l'heure pour calculer les variations de creatinine
32856, -- => measurement_type_concept_id : concept de provenance des analyses de laboratoire
TRY_CAST(labevents.valuenum AS DOUBLE), -- => HORS COURS A VERIFIER (TRY_CAST) : convertit le resultat en nombre et renvoie NULL si la conversion est impossible
COALESCE(unites_labo.concept_id, 0), -- => unit_concept_id : on recupere le concept UCUM ou 0 si l'unite n'est pas reconnue
TRY_CAST(labevents.ref_range_lower AS DOUBLE), -- => range_low : on conserve la borne basse de reference si elle est convertible en nombre
TRY_CAST(labevents.ref_range_upper AS DOUBLE), -- => range_high : on conserve la borne haute de reference si elle est convertible en nombre
visit_occurrence.visit_occurrence_id, -- => on recupere le numero de sejour correspondant dans OMOP
CAST(labevents.itemid AS VARCHAR), -- => measurement_source_value : on conserve le code biologique MIMIC sous forme de texte
0, -- => measurement_source_concept_id : les codes locaux MIMIC ne disposent pas de concept ATHENA utile dans notre projet
labevents.valueuom, -- => unit_source_value : on conserve l'unite originale sans la modifier
CAST(labevents.value AS VARCHAR) -- => value_source_value : on conserve le resultat original sous forme de texte

FROM src_mimic.labevents -- => on part de la table brute des analyses biologiques MIMIC

JOIN omop.person -- => on relie chaque analyse a un patient present dans notre entrepot
ON person.person_id = labevents.subject_id -- => le numero du patient OMOP correspond au subject_id de MIMIC

JOIN omop.source_to_concept_map AS correspondances -- => on utilise les correspondances terminologiques validees dans Usagi
ON correspondances.source_code = CAST(labevents.itemid AS VARCHAR) -- => on compare le code biologique MIMIC au code source de notre fichier de correspondances
AND correspondances.source_vocabulary_id = 'MIMIC_LAB' -- => on selectionne uniquement les correspondances biologiques de MIMIC
AND correspondances.target_vocabulary_id = 'LOINC' -- => on garde uniquement les correspondances vers le vocabulaire LOINC

LEFT JOIN omop.visit_occurrence -- => LEFT JOIN permet de conserver les analyses meme si aucun sejour correspondant n'est trouve
ON visit_occurrence.visit_occurrence_id = labevents.hadm_id -- => on relie l'analyse a son hospitalisation grace au numero hadm_id
AND visit_occurrence.person_id = labevents.subject_id -- => on verifie que l'hospitalisation appartient bien au patient concerne

LEFT JOIN unites_labo -- => on recherche le concept standard de l'unite sans supprimer les analyses dont l'unite est inconnue
ON unites_labo.unite = LOWER(TRIM(labevents.valueuom)) -- => on compare les unites apres normalisation des majuscules et des espaces

WHERE labevents.charttime IS NOT NULL; -- => on garde uniquement les analyses possedant une date car measurement_date est obligatoire dans OMOP

-- =============================================================================
-- 3. Les analyses biologiques d'eICU
-- ================================================================================================
-- => contrairement a MIMIC, eICU identifie les analyses par leur libelle labname
-- => on utilise les correspondances LOINC validees pour ces libelles
-- => on garde uniquement les sejours d'adultes selectionnes dans 01_patients.sql
-- => eICU ne fournit pas de date exacte mais un decalage en minutes
-- => on reconstruit donc une date fictive a partir de la date de debut du sejour
-- => cette date sert uniquement a conserver la chronologie relative des analyses
-- => La creatinine eICU est alignee vers la creatinine serique ou plasmatique sous hypothese documentee
-- =================================================================================================

INSERT INTO omop.measurement ( -- => on ajoute les analyses eICU dans la meme table OMOP que les analyses MIMIC 
measurement_id, -- => identifiant unique de l'analyse biologique
person_id, -- => identifiant du patient
measurement_concept_id, -- => concept standard LOINC
measurement_date, -- => date fictive de l'analyse
measurement_datetime, -- => date et heure fictives de l'analyse
measurement_type_concept_id, -- => provenance de l'analyse
value_as_number, -- => resultat numerique
unit_concept_id, -- => concept standard de l'unite
range_low, -- => borne basse de l'intervalle de reference
range_high, -- => borne haute de l'intervalle de reference
visit_occurrence_id, -- => identifiant du sejour en reanimation
measurement_source_value, -- => libelle biologique original
measurement_source_concept_id, -- => concept du code source
unit_source_value, -- => unite originale
value_source_value -- => resultat original sous forme de texte
) -- => fin de la liste des colonnes à remplir

SELECT 
1000000000 + lab.labid, -- => measurement_id : on ajoute un milliard au numero de l'analyse eICU pour distinguer les identifiants des deux sources
correspondance_patients.person_id, -- => person_id : on recupere le numero du patient fabrique dans 01_patients.sql
correspondances.target_concept_id, -- => measurement_concept_id : on recupere le concept standard LOINC valide  dans Usagi
CAST(CAST(visit_occurrence.visit_start_date AS TIMESTAMP) + lab.labresultoffset * INTERVAL '1 minute' AS DATE), -- => HORS COURS A VERIFIER (INTERVAL) : on calcule la date fictive de l'analyse a partir du decalage en minutes
CAST(visit_occurrence.visit_start_date AS TIMESTAMP) + lab.labresultoffset * INTERVAL '1 minute', -- => measurement_datetime : on conserve la precision en minutes pour calculer les variations de creatinine 
32856, -- => measurement_type_concept_id : meme concept de provenance biologique que pour MIMIC
TRY_CAST(lab.labresult AS DOUBLE), -- => value_as_number : on conserve le resultat numerique ou NULL si la conversion est impossible
COALESCE(unites_labo.concept_id, 0), -- => unit_concept_id : on recupere le concept UCUM ou 0 si l'unite n'est pas reconnue
NULL, -- => range_low : eICU ne fournit pas de borne basse de reference dans cette table
NULL, -- => range_high : eICU ne fournit pas de borne haute de reference dans cette table
visit_occurrence.visit_occurrence_id, -- => visit_occurrence_id : on recupere le numero du sejour fabrique dans 02_sejours.sql
lab.labname, -- => measurement_source_value : on conserve le libelle original de l'analyse eICU
0, -- => measurement_source_concept_id : les libelles locaux eICU ne disposent pas de concept source ATHENA utilise dans notre projet
lab.labmeasurenamesystem, -- => unit_source_value : on conserve l'unite du systeme source eICU
CAST(lab.labresulttext AS VARCHAR) -- => value_source_value : on conserve le resultat original sous forme de texte

FROM src_eicu.lab -- => on part de la table brute des analyses biologiques eICU

JOIN src_eicu.sejours_retenus -- => on limite les analyses aux sejours d'adultes selectionnes par Yasmine
ON sejours_retenus.patientunitstayid = lab.patientunitstayid -- => on relie chaque analyse a son sejour en reanimation 

JOIN src_eicu.correspondance_patients -- => on utilise la table de correspondance creee dans 01_patients.sql
ON correspondance_patients.uniquepid = sejours_retenus.uniquepid -- => on retrouve le patient correspondant au sejour

JOIN omop.person -- => on verifie que le patient existe bien dans la table OMOP person
ON person.person_id = correspondance_patients.person_id -- => on utilise l'identifiant patient genere par notre ETL

JOIN omop.visit_occurrence -- => on recupere les informations du sejour deja charge dans OMOP
ON visit_occurrence.visit_occurrence_id = 200000000 + lab.patientunitstayid -- => on applique la meme regle de construction des identifiants que dans 02_sejours.sql
AND visit_occurrence.person_id = correspondance_patients.person_id -- ==> on verifie que le sejour appartient bien au patient correspondant

JOIN omop.source_to_concept_map AS correspondances -- => on utilise les correspondances terminologiques validees dans Usagi
ON correspondances.source_code = lab.labname -- => on compare le libelle original eICU au libelle source de notre fichier de correspondances
AND correspondances.source_vocabulary_id = 'EICU_LAB' -- => on garde uniquement les correspondances biologiques d'eICU
AND correspondances.target_vocabulary_id = 'LOINC' -- => on garde uniquement les correspondances vers le vocabulaire LOINC

LEFT JOIN unites_labo -- => on recherche le concept standard UCUM de l'unite sans supprimer les analyses non alignees sur une unite
ON unites_labo.unite = LOWER(TRIM(lab.labmeasurenamesystem)) -- => on utilise l'unite du systeme eICU comme reference conformement a notre exploration terminologique

WHERE lab.labresultoffset IS NOT NULL; -- => on garde uniquement les analyses possedant un decalage temporel pour pouvoir construire leur date

-- ==========================================
-- 4. Suppression de la table temporaire
-- ==========================================

DROP TABLE unites_labo; -- => on supprime la table temporaire car les concepts d'unites sont maintenant integres dans measurement

-- ===========================================================================
-- Fin de etl/05_analyses_labo.sql
-- ===========================================================================
-- => Les analyses des deux sources sont maintenant integrees dans measurement
-- => Les concepts LOINC permettent d'interroger les deux sources de la meme facon
-- => Les unites originales sont conservees pour les controles de qualite
-- => aucune conversion numerique des unites n'est realisee
-- => Les correspondances terminologiques provisoires ne sont pas integrees
-- => Les decalages temporels negatifs eICU sont conserves
-- => Les variations biologiques eICU devront etre calculees au sein de chaque sejour
-- => Les analyses dont l'unite est inconnue devront etre exclues du calcul KDIGO
-- ===============================================================================