-- =============================================================================
-- etl/03_periodes_suivi.sql=> remplit la table OMOP observation_period (une ligne = la période où on a des données sur un patient)
-- =============================================================================

-- =>pas besoin de faire MIMIC puis eICU ici. Le fichier 02 a déjà mis tous les séjours des deux bases dans la même table visit_occurrence donc on les lit tous en une fois
INSERT INTO omop.observation_period (observation_period_id, person_id, observation_period_start_date, observation_period_end_date, period_type_concept_id)  --=>on remplit ces 5 colonnes de la table OMOP (créée vide par le DDL)
SELECT person_id,  --=>observation_period_id => le numéro de la période. Chaque patient a une seule période donc on reprend son numéro
person_id, --=>person_id => le patient
MIN(visit_start_date),--=>observation_period_start_date => le début de son premier séjour (MIN = la plus petite date)
MAX(visit_end_date),  --=>observation_period_end_date => la fin de son dernier séjour (MAX = la plus grande date)
32817  --=>period_type_concept_id => d'où vient l'info. 32817 = DPI
FROM omop.visit_occurrence --=>on part des séjours qu'on a remplis dans 02_sejours.sql
GROUP BY person_id;  --=>on regroupe les séjours d'un même patient pour avoir une seule ligne par patient