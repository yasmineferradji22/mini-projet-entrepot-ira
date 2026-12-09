# Mini-projet UE3 : Entrepôt OMOP sur l'insuffisance rénale aiguë (IRA)

Yasmine Ferradji et Sarah Belouzzane, M2 Informatique Biomédicale

## Le projet

OOn a créé un entrepôt de données au format OMOP (version 5.4) avec DuckDB. Il regroupe deux bases publiques de patients hospitalisés, MIMIC-IV demo et eICU demo. On s'en sert ensuite pour étudier l'insuffisance rénale aiguë et comparer plusieurs façons de la repérer (codes CIM, concept standard SNOMED, créatinine avec les critères KDIGO).

## Ce qu'il y a dans le dépôt

```
construire_entrepot.py    reconstruit tout l'entrepôt avec une seule commande
paquets.txt               les bibliothèques Python à installer
explorer_entrepot.ipynb   le notebook pour interroger l'entrepôt et faire des graphiques
journal_ia.md             ce qu'on a fait avec l'IA et comment on l'a vérifié

etl/                      les fichiers SQL qui transforment les données en OMOP, lancés dans l'ordre
  01_patients.sql         les patients (person)
  02_sejours.sql          les séjours (visit_occurrence)
  03_periodes_suivi.sql   les périodes de suivi (observation_period)
  04_diagnostics.sql      les diagnostics CIM traduits en SNOMED (condition_occurrence)
  05_analyses_labo.sql    les analyses de biologie (measurement)
  06_medicaments.sql      les médicaments (drug_exposure)
  07_dialyse.sql          la dialyse

alignement/               la correspondance entre les codes locaux et les concepts standards, faite avec Usagi
  correspondances_codes.csv   les correspondances, seules celles marquées valide sont chargées
  cas_difficiles.csv          les codes difficiles à aligner, avec le choix fait et sa justification
  usagi_vers_csv.py           le script qui transforme les fichiers Usagi en correspondances_codes.csv

requetes/                 les requêtes sur l'IRA (codes, concept, sous-types, description des patients, FHIR)
qualite/                  la vérification de la qualité de l'entrepôt et la comparaison avec l'OMOP officiel de MIMIC
captures/                 les captures d'écran utilisées dans le rapport
```

## Ce qui n'est pas dans le dépôt

Certains fichiers ne sont pas sur GitHub. Ce sont les données des patients, les vocabulaires ATHENA, la base `entrepot.duckdb` et les rapports WhiteRabbit. Les données sont protégées par les règles de PhysioNet et les vocabulaires par celles d'ATHENA. Chacun doit donc les télécharger lui-même. Les dossiers `donnees/` et `vocabulaires/` sont exclus grâce au fichier `.gitignore`, pour qu'ils ne partent jamais sur GitHub par erreur.

## Ce qu'il faut installer

Il faut Python 3.12, puis les bibliothèques de `paquets.txt`.

```bash
python3.12 -m pip install -r paquets.txt
```

On a testé le projet sur macOS avec DuckDB 2.0.1 et sur Ubuntu.

## Où mettre les données

On télécharge les bases sur PhysioNet et on les décompresse dans `donnees/`, en gardant ces noms de dossiers.

```
donnees/mimic/mimic-iv-clinical-database-demo-2.2/
donnees/eicu/eicu-collaborative-research-database-demo-2.0.1/
donnees/fhir/mimic-iv-clinical-database-demo-on-fhir-2.1.0/
donnees/omop_officiel/mimic-iv-demo-data-in-the-omop-common-data-model-0.9/
```

Les deux premiers suffisent pour construire l'entrepôt. Le dossier fhir sert seulement à `requetes/ira_fhir.sql` et le dossier omop_officiel à `qualite/comparaison_omop_officiel.sql`.

## Où mettre les vocabulaires

On télécharge les vocabulaires sur athena.ohdsi.org (SNOMED, ICD9CM, ICD10CM, ICD9Proc, ICD10PCS, LOINC, RxNorm, OMOP Extension) et on met les fichiers CSV directement dans `vocabulaires/`, par exemple `vocabulaires/CONCEPT.csv`.

## Construire l'entrepôt

```bash
python3.12 construire_entrepot.py
```

À chaque lancement, le script supprime l'ancienne base et repart de zéro. Il fait les étapes suivantes dans l'ordre.

1. Il copie les données de MIMIC et d'eICU sans les modifier, dans `src_mimic` et `src_eicu`.
2. Il crée les tables OMOP vides, à partir du fichier officiel d'OHDSI.
3. Il charge les vocabulaires ATHENA.
4. Il charge les correspondances de codes validées.
5. Il lance un par un les fichiers SQL du dossier `etl/`, de 1 à 7.

À la fin, toute la base est dans le fichier `entrepot.duckdb`.

## Lancer une requête

Pour lancer un fichier de `requetes/` ou de `qualite/`, on utilise ce script en remplaçant FICHIER.sql par le chemin du fichier comme par exemple `requetes/ira_codes_sources.sql`).

```bash
python3.12 - << 'FIN'
import duckdb
import pandas as pd
pd.set_option("display.max_columns", None)
pd.set_option("display.width", 250)
con = duckdb.connect("entrepot.duckdb")
for requete in open("FICHIER.sql").read().split(";"):
    lignes = [l for l in requete.split("\n") if not l.strip().startswith("--")]
    texte = "\n".join(lignes).strip()
    if texte.upper().startswith("SELECT"):
        print(con.execute(requete).df())
    elif texte:
        con.execute(requete)
FIN
```

## Utiliser le notebook

```bash
python3.12 -m notebook
```

On ouvre `explorer_entrepot.ipynb` puis Run All Cells. Le notebook ouvre l'entrepôt en lecture seule, il ne peut donc rien modifier. Pour chercher une autre maladie, on change juste le numéro du concept SNOMED dans la case 3, puis on relance la case.

## Nos choix

- Pour MIMIC, on garde les numéros d'origine (subject_id pour les patients, hadm_id pour les séjours).
- Pour eICU, le numéro de patient vaut 100000000 + son premier séjour et le numéro de séjour vaut 200000000 + le numéro eICU. Comme ça, un numéro eICU ne peut jamais être le même qu'un numéro MIMIC.
- On garde seulement les adultes (donc 18 ans et plus).
- Les dates d'eICU n'existent pas dans la base. On les reconstruit à partir de l'année de sortie et du décalage en minutes donc elles sont fictives.
- Les diagnostics CIM-9 et CIM-10 sont traduits en SNOMED avec la relation « Maps to » des vocabulaires ATHENA.

## Sources

- Johnson A, et al. MIMIC-IV Clinical Database Demo (version 2.2). PhysioNet.
- Johnson A, et al. eICU Collaborative Research Database Demo (version 2.0.1). PhysioNet.
- MIMIC-IV Clinical Database Demo on FHIR (version 2.1.0). PhysioNet.
- MIMIC-IV demo data in the OMOP Common Data Model (version 0.9). PhysioNet.
- OHDSI. OMOP Common Data Model 5.4 et vocabulaires standardisés (ATHENA).
