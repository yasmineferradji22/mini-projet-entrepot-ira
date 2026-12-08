# Mini-projet UE3 · Entrepôt OMOP sur l'insuffisance rénale aiguë

Yasmine Ferradji et Sarah Belouzzane, M2 Informatique Biomédicale

## Objectif
Construire un entrepôt OMOP CDM 5.4 dans DuckDB à partir de MIMIC-IV demo 2.2
et d'un sous-ensemble d'eICU-CRD demo 2.0.1, pour étudier l'insuffisance rénale aiguë.

## Reconstruire l'entrepôt
1. Installer les paquets avec `pip install -r paquets.txt`
2. Télécharger MIMIC-IV demo et eICU demo dans le dossier `donnees/`
3. Télécharger les vocabulaires ATHENA dans le dossier `vocabulaires/`
4. Lancer `python construire_entrepot.py`

## Sources
- MIMIC-IV Clinical Database Demo 2.2 (PhysioNet)
- eICU Collaborative Research Database Demo 2.0.1 (PhysioNet)
- Vocabulaires standardisés OHDSI (ATHENA)
