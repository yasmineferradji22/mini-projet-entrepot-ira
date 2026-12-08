-- =============================================================================
-- requetes/description_patients.sql=> le « tableau 1 » => on décrit les patients de chaque base avec ou sans IRA
-- =>ce qu'on cherche à faire => comparer les patients avec IRA et sans IRA, dans MIMIC et dans eICU, comme au début des articles médicaux
-- on présente comme dans les articles =>les effectifs en n (%), l'âge en moyenne (écart-type) et en médiane, la durée de séjour en médiane [Q1-Q3]
-- =>IRA ici = définition 2 (le concept 197320 et ses enfants)
-- =>on ajoute 3 comorbidités soit d'autres maladies que le patient a en plus liées à l'IRA => le sepsis (1re cause d'IRA en réa), le diabète et l'hypertension (qui abîment les reins avec le temps)
-- =>on les trouve avec la même méthode que l'IRA => leur concept SNOMED et tous ses enfants dans concept_ancestor (ex le diabète attrape aussi le diabète de type 1 et de type 2)
-- méthode => on fabrique une petite table avec une ligne par patient, on y ajoute ce qu'il faut avec ALTER TABLE et UPDATE puis on calcule par groupe avec GROUP BY 
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Une table avec une ligne par patient
-- -----------------------------------------------------------------------------
CREATE TEMP TABLE tableau_patients AS  -- TEMP TABLE = une table temporaire=> elle disparaît quand on ferme la base et elle ne reste pas dans l'entrepôt
SELECT person.person_id,  --=>le patient
year(observation_period.observation_period_start_date) - person.year_of_birth AS age,  --=>year=> âge = année du 1er séjour moins année de naissance. year prend juste l'année d'une date
person.gender_concept_id  --=>le sexe (8507 homme, 8532 femme)
FROM omop.person  --=>la table OMOP des patients (fichier1)
JOIN omop.observation_period ON observation_period.person_id = person.person_id;  --=>on relie au suivi du patient (fichier3) pour avoir la date de son 1er séjour

-- -----------------------------------------------------------------------------
-- 2. On ajoute la base d'origine de chaque patient
-- -----------------------------------------------------------------------------
ALTER TABLE tableau_patients ADD COLUMN source VARCHAR;  --=>une nouvelle colonne pour écrire MIMIC ou eICU 
UPDATE tableau_patients SET source = 'eICU';  --=>on met d'abord eICU partout
UPDATE tableau_patients SET source = 'MIMIC'  --=>puis on corrige en MIMIC 
WHERE person_id < 100000000;  --=>les patients MIMIC ont un numéro <100 millions 

-- -----------------------------------------------------------------------------
-- 3. On ajoute si le patient a eu une IRA
-- -----------------------------------------------------------------------------
ALTER TABLE tableau_patients ADD COLUMN ira VARCHAR;  --=>une nouvelle colonne pour écrire oui ou non
UPDATE tableau_patients SET ira = 'non';  --=>on met d'abord non partout
UPDATE tableau_patients SET ira = 'oui'  --=>puis on met oui pour les patients en IRA
WHERE person_id IN (SELECT person_id FROM omop.condition_occurrence WHERE condition_concept_id IN (SELECT descendant_concept_id FROM omop.concept_ancestor WHERE ancestor_concept_id = 197320));  --=>les patients qui ont au moins un diagnostic d'IRA ou d'un de ses enfants

-- -----------------------------------------------------------------------------
-- 4. On ajoute des colonnes qui valent 1 (oui) ou 0 (non)=>la somme de ces colonnes donne le nombre de patients (n) et leur moyenne donne la part (ex 3 hommes sur 5 : moyenne de 1,1,1,0,0 = 0,6 donc 60 %)
-- -----------------------------------------------------------------------------
ALTER TABLE tableau_patients ADD COLUMN homme INTEGER;  --=>1 si homme, 0 sinon
UPDATE tableau_patients SET homme = 0;  --=>on met d'abord 0 partout
UPDATE tableau_patients SET homme = 1 WHERE gender_concept_id = 8507;  --=>puis 1 pour les hommes (8507 = homme dans OMOP)

ALTER TABLE tableau_patients ADD COLUMN sepsis INTEGER;  --=>1 si le patient a eu un sepsis, 0 sinon
UPDATE tableau_patients SET sepsis = 0;  --=>on met d'abord 0 partout
UPDATE tableau_patients SET sepsis = 1  --=>puis 1 pour les patients avec un sepsis
WHERE person_id IN (SELECT person_id FROM omop.condition_occurrence WHERE condition_concept_id IN (SELECT descendant_concept_id FROM omop.concept_ancestor WHERE ancestor_concept_id = 132797));  --=>132797 = Sepsis dans SNOMED avec tous ses enfants (même méthode que pour l'IRA)

ALTER TABLE tableau_patients ADD COLUMN diabete INTEGER;  --=>1 si le patient est diabétique, 0 sinon
UPDATE tableau_patients SET diabete = 0;  --=>on met d'abord 0 partout
UPDATE tableau_patients SET diabete = 1  --=>puis 1 pour les patients diabétiques
WHERE person_id IN (SELECT person_id FROM omop.condition_occurrence WHERE condition_concept_id IN (SELECT descendant_concept_id FROM omop.concept_ancestor WHERE ancestor_concept_id = 201820));  --=>201820 = Diabetes mellitus avec tous ses enfants (type 1, type 2...)

ALTER TABLE tableau_patients ADD COLUMN hypertension INTEGER;  --=>1 si le patient a une hypertension, 0 sinon
UPDATE tableau_patients SET hypertension = 0;  --=>on met d'abord 0 partout
UPDATE tableau_patients SET hypertension = 1  --=>puis 1 pour les patients hypertendus
WHERE person_id IN (SELECT person_id FROM omop.condition_occurrence WHERE condition_concept_id IN (SELECT descendant_concept_id FROM omop.concept_ancestor WHERE ancestor_concept_id = 316866));  --=>316866 = Hypertensive disorder avec tous ses enfants

-- -----------------------------------------------------------------------------
-- 5. Le tableau des patients
-- -----------------------------------------------------------------------------
SELECT source,  --=>MIMIC ou eICU
ira,  --=>oui ou non
COUNT(*) AS patients, --=>le nb de patients du groupe
SUM(homme) AS hommes_n,  --=>le nb d'hommes (la somme des 1)
ROUND(AVG(homme) * 100, 1) AS hommes_pourcent,  --(ROUND)=> le % d'hommes. ROUND arrondit à 1 chiffre après la virgule
ROUND(AVG(age), 1) AS age_moyenne,  --=>l'âge moyen avec AVG
ROUND(STDDEV(age), 1) AS age_ecart_type,  -- (STDDEV)=> l'écart-type => dispersion=> il dit si les âges sont proches de la moyenne ou très étalés
MEDIAN(age) AS age_mediane,  -- (MEDIAN)=> l'âge du milieu quand on range les patients du plus jeune au plus vieux
quantile_cont(age, 0.25) AS age_q1,  --(quantile_cont)=> le 1er quartile=> 25 % des patients sont plus jeunes
quantile_cont(age, 0.75) AS age_q3,  --=>le 3e quartile=>75 % des patients sont plus jeunes
SUM(sepsis) AS sepsis_n,  --=>le nb de patients avec un sepsis
ROUND(AVG(sepsis) * 100, 1) AS sepsis_pourcent,  --=>le % de patients avec un sepsis
SUM(diabete) AS diabete_n,  --=>le nb de diabétiques
ROUND(AVG(diabete) * 100, 1) AS diabete_pourcent,  --=>le % de diabétiques
SUM(hypertension) AS hypertension_n,  --=>le nb d'hypertendus
ROUND(AVG(hypertension) * 100, 1) AS hypertension_pourcent  --=>le % d'hypertendus
FROM tableau_patients  --=>notre table
GROUP BY source, ira  --=>4 groupes => MIMIC avec IRA, MIMIC sans IRA, eICU avec IRA, eICU sans IRA
ORDER BY source, ira;  --=>on trie pour avoir les groupes dans un ordre 

-- -----------------------------------------------------------------------------
-- 6. Le tableau des séjours =>pour les durées de séjour, on donne surtout la médiane car quelques séjours très longs tirent la moyenne vers le haut-> biaise le résultat
-- -----------------------------------------------------------------------------
SELECT tableau_patients.source,  --=>MIMIC ou eICU
tableau_patients.ira,  --=>oui ou non
COUNT(*) AS sejours,  --=>le nombre de séjours du groupe
MEDIAN(visit_occurrence.visit_end_date - visit_occurrence.visit_start_date) AS duree_mediane_jours,  --=>la durée du milieu. Durée d'un séjour = date de sortie moins date d'entrée en jours
quantile_cont(visit_occurrence.visit_end_date - visit_occurrence.visit_start_date, 0.25) AS duree_q1, --=>25 % des séjours sont plus courts
quantile_cont(visit_occurrence.visit_end_date - visit_occurrence.visit_start_date, 0.75) AS duree_q3,  --=>75 % des séjours sont plus courts
ROUND(AVG(visit_occurrence.visit_end_date - visit_occurrence.visit_start_date), 1) AS duree_moyenne_jours  --=>la durée moyenne pour comparer avec la médiane
FROM omop.visit_occurrence  --=>la table OMOP des séjours (fichier2)
JOIN tableau_patients ON tableau_patients.person_id = visit_occurrence.person_id  --=>on relie chaque séjour à son patient pour avoir sa source et son IRA
GROUP BY tableau_patients.source, tableau_patients.ira  --=>les mêmes 4 groupes
ORDER BY tableau_patients.source, tableau_patients.ira;  --=>même ordre