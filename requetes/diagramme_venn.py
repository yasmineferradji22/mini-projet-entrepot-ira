# =============================================================================
# => generation des diagrammes de Venn MIMIC et eICU
# => comparaison de l'IRA codee et de l'IRA biologique
# =============================================================================

import duckdb  # => connexion a notre entrepot
import matplotlib  # => importation de la bibliotheque graphique
matplotlib.use("Agg")  # => HORS COURS A VERIFIER : generation des images sans affichage graphique
import matplotlib.pyplot as plt  # => creation des graphiques
from matplotlib.patches import Circle  # => creation des cercles

con = duckdb.connect("entrepot.duckdb", read_only=True)  # => connexion en lecture seule

with open("requetes/comparaison_ira.sql", encoding="utf-8") as f:  # => ouverture de la requete SQL
    resultats = con.execute(f.read()).df()  # => recuperation des effectifs

con.close()  # => fermeture de la connexion

for _, ligne in resultats.iterrows():  # => on realise un diagramme pour chaque source

    source = ligne["source"]  # => nom de la source
    codee = int(ligne["codee_seulement"])  # => IRA codee seulement
    bio = int(ligne["biologique_seulement"])  # => IRA biologique seulement
    deux = int(ligne["les_deux"])  # => IRA codee et biologique
    evaluables = int(ligne["patients_evaluables"])  # => patients evaluables
    aucun = int(ligne["aucun_critere"])  # => aucun des deux criteres
    non_eval = int(ligne["non_evaluables"])  # => patients non evaluables
    codee_non_eval = int(ligne["codee_non_evaluable"])  # => IRA codee non evaluable

    fig, ax = plt.subplots(figsize=(8, 6))  # => creation de la figure
    ax.add_patch(Circle((0.4, 0.5), 0.28, alpha=0.3, color="steelblue"))  # => cercle IRA codee
    ax.add_patch(Circle((0.7, 0.5), 0.28, alpha=0.3, color="seagreen"))  # => cercle IRA biologique

    ax.text(0.35, 0.85, "IRA codée", ha="center")  # => titre du premier cercle
    ax.text(0.75, 0.85, "IRA biologique", ha="center")  # => titre du deuxieme cercle

    ax.text(0.29, 0.5, str(codee), ha="center", fontsize=18)  # => IRA codee seulement
    ax.text(0.55, 0.5, str(deux), ha="center", fontsize=18)  # => intersection
    ax.text(0.81, 0.5, str(bio), ha="center", fontsize=18)  # => IRA biologique seulement

    ax.set_title(f"{source} - {evaluables} patients évaluables")  # => titre du diagramme
    ax.text(0.55, 0.15, f"Aucun des deux critères : {aucun}", ha="center")  # => patients hors des cercles
    ax.text(0.55, 0.09, f"Non évaluables : {non_eval}, dont {codee_non_eval} IRA codées", ha="center", fontsize=10)  # => patients exclus
    ax.text(0.55, 0.03, "Surfaces non proportionnelles aux effectifs", ha="center", fontsize=9)  # => precision graphique

    ax.set_xlim(0, 1.1)  # => limites horizontales
    ax.set_ylim(0, 1)  # => limites verticales
    ax.set_aspect("equal")  # => conservation de la forme des cercles
    ax.axis("off")  # => suppression des axes

    plt.savefig(f"captures/venn_{source}.png", dpi=300, bbox_inches="tight")  # => sauvegarde en haute resolution
    plt.close(fig)  # => fermeture de la figure
    print(f"Diagramme {source} genere")  # => confirmation de la creation