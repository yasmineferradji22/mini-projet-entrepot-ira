
# ============================================================
# GENERATION AUTOMATIQUE DES CORRESPONDANCES TERMINOLOGIQUES
# => Transformation des fichiers Usagi vers le format commun
# => Alignements biologiques, medicamenteux et actes de dialyse
# => APPROVED devient valide
# => Les autres statuts deviennent a_verifier
# => Relancer ce script apres chaque modification dans Usagi
# ============================================================

import duckdb  # => utilisation de DuckDB comme dans le script principal
from pathlib import Path  # => gestion des chemins des fichiers
import shutil  # => sauvegarde du fichier precedent

# => liste des fichiers Usagi et des vocabulaires sources
FICHIERS_USAGI = [
    ("alignement/usagi_mimic_biologie_mapping.csv", "MIMIC_LAB"),  # => biologie MIMIC
    ("alignement/usagi_eicu_biologie_mapping.csv", "EICU_LAB"),  # => biologie eICU
    ("alignement/usagi_mimic_medicaments_mapping.csv", "MIMIC_DRUG"),  # => medicaments MIMIC
    ("alignement/usagi_eicu_medicaments_hicl_mapping.csv", "EICU_HICL"),  # => medicaments eICU avec HICL
    ("alignement/usagi_eicu_medicaments_sans_hicl_mapping.csv", "EICU_DRUG"),  # => medicaments eICU sans HICL
    ("alignement/usagi_mimic_dialyse_mapping.csv", "MIMIC_PROC"),  # => actes de dialyse MIMIC
    ("alignement/usagi_eicu_dialyse_mapping.csv", "EICU_PROC"),  # => actes de dialyse eICU
]

SORTIE = "alignement/correspondances_codes.csv"  # => fichier utilise par construire_entrepot.py
CONCEPT = "vocabulaires/CONCEPT.csv"  # => dictionnaire ATHENA

con = duckdb.connect()  # => creation d'une base temporaire en memoire

# ============================================================
# 1. CHARGEMENT DU DICTIONNAIRE ATHENA
# ============================================================

# => chargement des colonnes utiles du dictionnaire
con.execute(f"""
    CREATE TABLE concept AS
    SELECT concept_id,
           vocabulary_id,
           standard_concept,
           invalid_reason
    FROM read_csv(
        '{CONCEPT}',
        delim='\t',
        quote='',
        header=true,
        all_varchar=true
    )
""")

# ============================================================
# 2. TRANSFORMATION DES FICHIERS USAGI
# ============================================================

morceaux = []  # => stockage des requetes de transformation

for fichier, vocabulaire in FICHIERS_USAGI:  # => parcours des sept fichiers Usagi

    if not Path(fichier).is_file():  # => verification de la presence du fichier
        raise FileNotFoundError(fichier)  # => arret si le fichier est absent

    # => transformation des colonnes Usagi vers le format commun
    # => jointure avec ATHENA pour retrouver le vocabulaire cible
    # => conversion des statuts Usagi
    morceaux.append(f"""
        SELECT
            usagi.sourceCode AS source_code,
            '{vocabulaire}' AS source_vocabulary_id,
            usagi.sourceName AS source_code_description,
            usagi.conceptId AS target_concept_id,
            concept.vocabulary_id AS target_vocabulary_id,
            CASE
                WHEN UPPER(TRIM(usagi.mappingStatus)) = 'APPROVED'
                THEN 'valide'
                ELSE 'a_verifier'
            END AS statut
        FROM read_csv(
            '{fichier}',
            header=true,
            all_varchar=true
        ) AS usagi
        LEFT JOIN concept
            ON concept.concept_id = usagi.conceptId
        WHERE usagi.conceptId IS NOT NULL
            AND usagi.conceptId <> '0'
            AND usagi.conceptId <> ''
    """)

requete = " UNION ALL ".join(morceaux)  # => regroupement des sept fichiers

# => creation de la table contenant toutes les correspondances
con.execute(f"""
    CREATE TABLE correspondances AS
    {requete}
""")

# ============================================================
# 3. CONTROLES DE QUALITE
# ============================================================

# => recherche des codes sources possedant plusieurs correspondances
doublons = con.execute("""
    SELECT source_vocabulary_id,
           source_code,
           COUNT(*) AS n
    FROM correspondances
    GROUP BY source_vocabulary_id, source_code
    HAVING COUNT(*) > 1
""").fetchall()

if doublons:  # => verification du resultat
    raise ValueError(f"Correspondances multiples : {doublons}")  # => arret en cas de doublons

# => verification de la presence et de la validite des concepts cibles
concepts_invalides = con.execute("""
    SELECT c.source_code,
           c.target_concept_id
    FROM correspondances c
    LEFT JOIN concept v
        ON c.target_concept_id = v.concept_id
    WHERE v.concept_id IS NULL
       OR COALESCE(v.standard_concept, '') <> 'S'
       OR COALESCE(v.invalid_reason, '') <> ''
""").fetchall()

if concepts_invalides:  # => verification du resultat
    raise ValueError(f"Concepts invalides : {concepts_invalides}")  # => arret si un concept est invalide

# ============================================================
# 4. GENERATION AUTOMATIQUE DU FICHIER CSV
# ============================================================

# => conservation d'une copie du fichier initial
if Path(SORTIE).exists() and not Path("alignement/ancien.csv").exists():
    shutil.copy2(SORTIE, "alignement/ancien.csv")  # => sauvegarde de l'ancien CSV

# => export des correspondances au format attendu par l'ETL
con.execute(f"""
    COPY correspondances TO '{SORTIE}'
    (HEADER, DELIMITER ',')
""")

# ============================================================
# 5. AFFICHAGE DU BILAN
# ============================================================

# => nombre de correspondances par vocabulaire source et statut
print(con.execute("""
    SELECT source_vocabulary_id,
           statut,
           COUNT(*) AS n
    FROM correspondances
    GROUP BY ALL
    ORDER BY ALL
""").df())

# => nombre total de correspondances
print("Nombre total :", con.execute("""
    SELECT COUNT(*)
    FROM correspondances
""").fetchone()[0])

con.close()  # => fermeture de la connexion DuckDB

print("Generation du CSV terminee.")  # => confirmation de la generation
