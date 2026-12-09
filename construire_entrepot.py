# =============================================================================
# construire_entrepot.py=> ce script reconstruit tout l'entrepôt à partir des fichiers 
#=>on le lance avec la commande : python3.12 construire_entrepot.py
# =============================================================================

import os     # => sert à lister les fichiers d'un dossier 
import urllib.request # => sert à télécharger le fichier officiel d'OMOP comme dans le TP
import duckdb # => la base de données qu'on utilise depuis le TP

# -----------------------------------------------------------------------------
# 1. Les chemins vers nos fichiers
# -----------------------------------------------------------------------------
BASE = "entrepot.duckdb"  # =>le fichier qui contiendra toute la base
DOSSIER_MIMIC = "donnees/mimic/mimic-iv-clinical-database-demo-2.2" # =>le dossier où on a mis MIMIC
DOSSIER_EICU = "donnees/eicu/eicu-collaborative-research-database-demo-2.0.1" # =>le dossier où on a mis eICU
DOSSIER_VOCAB = "vocabulaires" # =>le dossier des fichiers ATHENA
DOSSIER_ETL = "etl"   # =>le dossier de nos fichiers SQL
OMOP_DDL_URL = "https://raw.githubusercontent.com/OHDSI/CommonDataModel/main/inst/ddl/5.4/duckdb/OMOPCDM_duckdb_5.4_ddl.sql"  # =>l'adresse du plan officiel des tables OMOP comme dans le TP

# -----------------------------------------------------------------------------
# 2. Les fonctions du TP
# -----------------------------------------------------------------------------
def download(url):  # =>télécharge un fichier sur internet et le renvoie en texte
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (mini-projet M2)"})  # => prépare la demande, comme dans le TP
    return urllib.request.urlopen(req, timeout=120).read().decode("utf-8", "replace")  # =>récupère le texte du fichier

def run_omop_ddl(schema):   # => crée toutes les tables OMOP vides dans un schéma
    sql = download(OMOP_DDL_URL).replace("@cdmDatabaseSchema", schema)  # =>remplace le marqueur par le nom de notre schéma
    con.execute(f'CREATE SCHEMA IF NOT EXISTS "{schema}"')   # =>crée le schéma (un dossier dans la base)
    for stmt in [s.strip() for s in sql.split(";") if s.strip()]: # =>découpe le plan en commandes une à une
        con.execute(stmt)  # =>exécute chaque commande CREATE TABLE

def charger_dossier(dossier, schema): # => charge tous les fichiers .csv.gz 
    con.execute(f'CREATE SCHEMA IF NOT EXISTS "{schema}"')                        # =>crée le schéma s'il n'existe pas
    for nom_fichier in sorted(os.listdir(dossier)):  # =>parcourt les fichiers du dossier dans l'ordre
        if nom_fichier.endswith(".csv.gz"):   # =>on ne garde que les fichiers de données
            table = nom_fichier.replace(".csv.gz", "").lower()  # =>le nom de la table=le nom du fichier en minuscules
            chemin = os.path.join(dossier, nom_fichier) # =>le chemin complet du fichier
            con.execute(f"""CREATE TABLE {schema}.{table} AS SELECT * FROM read_csv_auto('{chemin}', quote='"', escape='"', sample_size=-1)""")  #=>lit le fichier et en fait une table (les textes avec une virgule sont entre guillemets)
            n = con.execute(f"SELECT count(*) FROM {schema}.{table}").fetchone()[0]  #=>compte les lignes 
            print(f"  {schema}.{table} : {n} lignes")  #=>affiche le résultat pour vérifier

# -----------------------------------------------------------------------------
# 3. On repart d'une base vide à chaque fois
# -----------------------------------------------------------------------------
if os.path.exists(BASE): #=>si une ancienne base existe déjà
    os.remove(BASE) #=>on la supprime
con = duckdb.connect(BASE) # =>on ouvre une nouvelle base vide

# -----------------------------------------------------------------------------
# 4. On copie les fichiers de MIMIC et d'eICU dans la base
#    =>ils vont dans src_mimic et src_eicu (src = source ->les données d'origine)
#    =>on les transformera ensuite en OMOP avec les fichiers SQL du dossier etl
# -----------------------------------------------------------------------------
print("Chargement de MIMIC-IV demo") # =>message 
charger_dossier(os.path.join(DOSSIER_MIMIC, "hosp"), "src_mimic")  # =>les tables de l'hôpital (patients, diagnostics, labo...)
charger_dossier(os.path.join(DOSSIER_MIMIC, "icu"), "src_mimic")   # =>les tables de la réanimation (séjours en réa...)
print("Chargement d'eICU demo")                                       
charger_dossier(DOSSIER_EICU, "src_eicu")     # =>toutes les tables d'eICU

# -----------------------------------------------------------------------------
# 5. On crée l'entrepôt OMOP vide comme la partie 4 du TP section 1
# -----------------------------------------------------------------------------
print("Création des tables OMOP")  # =>message 
run_omop_ddl("omop")   # =>crée les 39 tables OMOP dans le schéma omop

# -----------------------------------------------------------------------------
# 6. On charge les vocabulaires ATHENA s'ils sont déjà téléchargés
# -----------------------------------------------------------------------------
print("Chargement des vocabulaires")                             
for nom in ["concept", "concept_relationship", "concept_ancestor", "vocabulary", "domain", "concept_class", "relationship"]:  # =>les tables de vocabulaire utiles
    chemin = os.path.join(DOSSIER_VOCAB, nom.upper() + ".csv")  # =>ATHENA écrit les noms de fichiers en majuscules
    if os.path.exists(chemin):  # =>seulement si le fichier est là
        con.execute(f"""INSERT INTO omop.{nom} BY NAME
                        SELECT * FROM read_csv('{chemin}', delim='\t', quote='', header=true, dateformat='%Y%m%d')""")  # => ATHENA sépare les colonnes par des tabulations et écrit les dates en AAAAMMJJ
        print(f"  {nom} chargé")                                     
    else:    # =>si le fichier n'est pas encore là
        print(f"  {nom} absent, ignoré pour l'instant")  # =>on le signale sans bloquer le script

# -----------------------------------------------------------------------------
# 6 bis. On charge le fichier d'alignement de Sarah s'il n'est pas vide =>il remplit la table OMOP source_to_concept_map (code source vers concept standard)
# -----------------------------------------------------------------------------
print("Chargement de l'alignement")  # =>message
FICHIER_ALIGNEMENT = "alignement/correspondances_codes.csv" # =>le fichier rempli par Sarah
if os.path.exists(FICHIER_ALIGNEMENT) and os.path.getsize(FICHIER_ALIGNEMENT) > 0:  # =>seulement s'il existe et qu'il n'est pas vide
    con.execute(f"""INSERT INTO omop.source_to_concept_map (source_code, source_concept_id, source_vocabulary_id, source_code_description, target_concept_id, target_vocabulary_id, valid_start_date, valid_end_date)
                    SELECT source_code, 0, source_vocabulary_id, source_code_description, CAST(target_concept_id AS INTEGER), target_vocabulary_id, DATE '1970-01-01', DATE '2099-12-31'
                    FROM read_csv('{FICHIER_ALIGNEMENT}', header=true, all_varchar=true)
                    WHERE statut = 'valide'""")  # =>all_varchar garde les codes en texte (sinon 0389 deviendrait 389). Les dates sont obligatoires dans OMOP. On ne charge que les correspondances validées à la main, celles marquées a_verifier restent dans le fichier mais n'entrent pas dans l'entrepôt
    n = con.execute("SELECT count(*) FROM omop.source_to_concept_map").fetchone()[0]  # =>compte les correspondances chargées
    print(f"  {n} correspondances chargées")  # =>affiche le résultat
else:  # =>si Sarah n'a pas encore rempli le fichier
    print("  fichier vide, ignoré pour l'instant")  # =>on le signale sans bloquer le script

# -----------------------------------------------------------------------------
# 7. On lance nos fichiers d'ETL dans l'ordre (01, 02, 03...)
# -----------------------------------------------------------------------------
print("Lancement de l'ETL")                                          
for nom_fichier in sorted(os.listdir(DOSSIER_ETL)):  # =>les fichiers sont triés grâce à leur numéro
    if nom_fichier.endswith(".sql"):  # =>on ne garde que les fichiers SQL
        with open(os.path.join(DOSSIER_ETL, nom_fichier)) as f: # =>on ouvre le fichier
            sql = f.read().strip()   # =>on lit son contenu
        if sql == "":    # =>si le fichier est encore vide
            print(f"  {nom_fichier} vide, ignoré")  # =>on le signale
            continue   # =>et on passe au fichier suivant
        for stmt in [s.strip() for s in sql.split(";") if s.strip()]: # => on découpe en commandes, comme pour le DDL
            con.execute(stmt) # => on exécute chaque commande
        print(f"  {nom_fichier} exécuté")                            

con.close()   # => on ferme la base 
print("Entrepôt construit dans", BASE)