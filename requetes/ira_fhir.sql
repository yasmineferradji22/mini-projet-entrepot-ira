-- =============================================================================
-- requetes/ira_fhir.sql=> on cherche l'IRA dans la version FHIR officielle de MIMIC, pour comparer avec notre OMOP
-- On a du choisir entre OMOP et FHIR pour justifier ce choix, on montre la différence sur nos propres données
-- FHIR range chaque information dans une « ressource », écrite en JSON donc des boîtes rangées dans des boîtes
-- =>méthode => on transforme d'abord les fichiers FHIR en tables simples puis on fait des requêtes 
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 0. On transforme les fichiers FHIR en tables simples avec des colonnes normales
-- read_json_auto => lit un fichier FHIR, une ressource par ligne
-- le point=> code.coding veut dire « dans la boîte code prends coding »
-- ([1])=> coding est une liste, [1] prend son 1er élément
-- -----------------------------------------------------------------------------
CREATE TEMP TABLE diagnostics_fhir AS  --=>une table temporaire avec une ligne par diagnostic FHIR
SELECT replace(subject.reference, 'Patient/', '') AS patient_fhir,  --=>le numéro FHIR du patient. FHIR écrit « Patient/numéro » on enlève « Patient/ » avec replace 
code.coding[1].code AS code,  --=>le code CIM du diagnostic
code.coding[1].system AS systeme_de_codes,  --=>le système de codes utilisé
code.coding[1].display AS libelle  --=>le nom du diagnostic précis
FROM read_json_auto('donnees/fhir/mimic-iv-clinical-database-demo-on-fhir-2.1.0/fhir/MimicCondition.ndjson.gz');  --=>le fichier FHIR des diagnostics
CREATE TEMP TABLE patients_fhir AS  --=>une table temporaire avec une ligne par patient FHIR
SELECT CAST(id AS VARCHAR) AS patient_fhir,  --=>le numéro FHIR du patient écrit en texte pour pouvoir le comparer
identifier[1].value AS numero_mimic,  --=>le numéro MIMIC d'origine du patient
deceasedDateTime AS date_deces  --=>sa date de décès, si elle est connue
FROM read_json_auto('donnees/fhir/mimic-iv-clinical-database-demo-on-fhir-2.1.0/fhir/MimicPatient.ndjson.gz');  --=>le fichier FHIR des patients
CREATE TEMP TABLE labo_fhir AS  --=>une table temporaire avec une ligne par analyse de labo FHIR
SELECT code.coding[1].code AS code,  --=>le code de l'analyse
code.coding[1].system AS systeme_de_codes,  --=>le système de codes utilisé
code.coding[1].display AS libelle  --=>le nom de l'analyse précis
FROM read_json_auto('donnees/fhir/mimic-iv-clinical-database-demo-on-fhir-2.1.0/fhir/MimicObservationLabevents.ndjson.gz', sample_size=-1);  --=>le fichier FHIR du labo (environ 100 000 analyses)

-- -----------------------------------------------------------------------------
-- 1. Les diagnostics et les patients en IRA dans FHIR
-- =>FHIR ne donne ni concept standard ni hiérarchie =>on ne peut chercher l'IRA qu'avec les codes CIM écrits à la main
-- -----------------------------------------------------------------------------
SELECT COUNT(*) AS nombre_diagnostics_fhir  --=>on compte les diagnostics FHIR
FROM diagnostics_fhir;  --=>On doit trouver 4506, autant que de lignes dans la table diagnoses_icd de MIMIC
SELECT COUNT(DISTINCT patient_fhir) AS patients_ira_fhir  --=>on compte les patients qui ont un code d'IRA, chacun une seule fois
FROM diagnostics_fhir  --=>les diagnostics FHIR
WHERE code LIKE '584%' OR code LIKE 'N17%';  --=>les codes de l'IRA (CIM-9 et CIM-10). On compare avec les 35 patients de notre OMOP
SELECT systeme_de_codes,  --=>le système de codes des diagnostics
COUNT(*) AS diagnostics  --=>combien de diagnostics l'utilisent
FROM diagnostics_fhir  --=>les diagnostics FHIR
GROUP BY systeme_de_codes;  --=>un groupe = un système. On va voir des systèmes propres à MIMIC et pas SNOMED

-- -----------------------------------------------------------------------------
-- 2. Le même patient en IRA : dans FHIR puis dans notre OMOP
-- =>on prend le patient MIMIC n°10014354, qui a plusieurs diagnostics d'IRA
-- -----------------------------------------------------------------------------
SELECT patients_fhir.numero_mimic,  --=>le numéro MIMIC du patient
diagnostics_fhir.code,  --=>le code CIM
diagnostics_fhir.systeme_de_codes,  --=>le système de codes
diagnostics_fhir.libelle  --=>le nom du diagnostic
FROM diagnostics_fhir  --=>les diagnostics FHIR
JOIN patients_fhir ON patients_fhir.patient_fhir = diagnostics_fhir.patient_fhir  --=>on relie chaque diagnostic à son patient 
WHERE patients_fhir.numero_mimic = '10014354'  --=>seulement notre patient d'exemple
AND (diagnostics_fhir.code LIKE '584%' OR diagnostics_fhir.code LIKE 'N17%');  --=>seulement ses diagnostics d'IRA

SELECT condition_occurrence.condition_source_value AS code,  --=>le même code CIM, mais dans notre OMOP
condition_occurrence.condition_concept_id,  --=>le concept standard SNOMED ajouté par notre ETL (Maps to)
concept.concept_name,  --=>le nom de ce concept
condition_occurrence.condition_start_date  --=>la date qu'on a mise =>le jour d'entrée du séjour car MIMIC ne date pas les diagnostics
FROM omop.condition_occurrence  --=>notre table des diagnostics
JOIN omop.concept ON concept.concept_id = condition_occurrence.condition_concept_id  --=>on relie au dictionnaire ATHENA pour avoir le nom du concept
WHERE condition_occurrence.person_id = 10014354  --=>le même patient=>dans MIMIC on a gardé son numéro
AND condition_occurrence.condition_concept_id IN (SELECT descendant_concept_id FROM omop.concept_ancestor WHERE ancestor_concept_id = 197320);  --=>ses diagnostics d'IRA trouvés grâce au concept standard et à ses enfants

-- -----------------------------------------------------------------------------
-- 3. Le labo dans FHIR => les analyses ont-elles un code standard (LOINC) ?
-- =>pour trouver l'IRA par la créatinine il faut savoir comment la créatinine est codée dans chaque base
-- =>si elle a un code standard, une seule requête suffit pour toutes les bases
-- =>si chaque base a son propre code, il faut écrire une requête différente pour chaque base
-- -----------------------------------------------------------------------------
SELECT systeme_de_codes, --=>le système de codes des analyses
COUNT(*) AS analyses  --=>combien d'analyses l'utilisent
FROM labo_fhir  --=>les analyses de labo FHIR
GROUP BY systeme_de_codes;  --=>un groupe = un système. Si on ne voit que mimic-d-labitems alors aucune analyse n'est codée en LOINC

SELECT code,  --=>le code de l'analyse dans FHIR
libelle,  --=>son nom
COUNT(*) AS analyses  --=>combien de fois elle a été faite
FROM labo_fhir  --=>les analyses de labo FHIR
WHERE libelle LIKE '%Creatinine%'  --=>toutes les analyses dont le nom contient Creatinine
GROUP BY code, libelle  --=>un groupe = une analyse
ORDER BY analyses DESC;  --=>de la plus fréquente à la moins fréquente. La créatinine du sang devrait avoir un numéro que seul MIMIC utilise et pas un code LOINC

-- -----------------------------------------------------------------------------
-- 4. Ce que FHIR garde et que notre OMOP a perdu
--    =>exemple => la date de décès présente dans FHIR mais pas dans notre table person
-- -----------------------------------------------------------------------------
SELECT COUNT(*) AS patients_avec_date_de_deces_fhir  --=>on compte les patients FHIR dont la date de décès est connue
FROM patients_fhir  --=>les patients FHIR
WHERE date_deces IS NOT NULL;  --=>la date de décès est remplie. FHIR garde plus de détails sur le patient que notre table person