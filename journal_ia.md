# Journal d'utilisation de l'IA

| Date | Qui | Outil | Prompt (résumé) | À quoi il a servi | Comment on a vérifié |
| --- | --- | --- | --- | --- | --- |
| 08/12 | Yasmine | Claude | corriger les erreurs de chargement des CSV (guillemets, certificats) et comprendre certains messages d'erreur, aide code 6bis | construire_entrepot.py | code réalisé par nous , basé sur le TP du prof /testé |
| 08/12 | Yasmine | Claude | debug et corriger quand c'est la mauvaise table | etl/01_patients.sql | code écrit par nous avec les notions du cours de l'an dernier, je mets des commentaires à chaque ligne pour éviter de me perdre, puis testé  |
| 08/12 | Yasmine | chatgpt | aider à gérer l'absence de vraies dates dans eICU | etl/02_sejours.sql | code réalisé par nous et commenté ligne par ligne, testé  |
| 08/12 | Yasmine | Claude | analyser le format des codes eICU ,méthode pour l'alignement des diagnostics CIM vers SNOMED (Maps to d'ATHENA), debug/correction des erreurs | etl/04_diagnostics.sql |  écriture du code en se basant sur le tp de l'an dernier et de cette année avec aussi l'aide de l'ia pour cette partie, commentés et testé 
| 08/12 | Yasmine | Claude | comprendre pourquoi 8 % des diagnostics MIMIC n'étaient pas alignés | vocabulaires ATHENA | piste de l'IA =>vocabulaire OMOP Extension manquant vérifiée par nous en ajoutant le vocabulaire, taux passé de 92 % à 98,9 % |
| 08/12 | Sarah | ChatGPT | aide à l'installation et à la configuration de Java, Usagi, WhiteRabbit et Rabbit-in-a-Hat | préparation de l'environnement de travail | installation et lancement des outils sur mon ordinateur |
| 08/12 | Sarah | ChatGPT | résoudre les erreurs d'installation des bibliothèques Python sous Ubuntu et configurer un environnement virtuel | configuration de Python et Jupyter Notebook | vérification des versions et des imports des bibliothèques |
| 08/12 |  Sarah | ChatGPT | comprendre et résoudre l'erreur Illegal Instruction lors de l'import de DuckDB | installation d'une version compatible de DuckDB | import de DuckDB et exécution d'une requête SQL de test dans Jupyter |
| 08/12 | Sarah | ChatGPT | aide à la configuration de GitHub Desktop et résolution des problèmes liés à OneDrive | configuration du dépôt GitHub local | vérification du chemin du dépôt et de la synchronisation |
| 08/12 | Sarah | ChatGPT | résoudre les problèmes de lancement d'Usagi et de reconstruction de l'index des vocabulaires | configuration et mise à jour des vocabulaires ATHENA | reconstruction de l'index et vérification du fonctionnement d'Usagi |
| 08/12 | Sarah | ChatGPT | aide à l'installation de VS Code et à l'ouverture du dépôt local | environnement de développement | vérification de l'arborescence et de la détection des modifications par GitHub Desktop |
| 08/12 | Sarah | ChatGPT | vérifier la compatibilité des colonnes CSV avec le script commun et comprendre le chargement des statuts | construire_entrepot.py, section 6 bis | lecture du script et identification de l'absence de filtrage des statuts, problème signalé à Yasmine |
| 08/12 et 09/12 | Sarah | ChatGPT | aide à l'utilisation de GitHub desktop et aide à la configuration de VS Code | organisation du travail collaboratif | vérification du dépôt local, sauvegarde des fichiers, commit et push sur GitHub |
| 09/12 | Sarah | ChatGPT | extraire et renommer les captures d'écran depuis un document LibreOffice | organisation des illustrations dans le dossier captures | vérification visuelle des images extraites, des noms des fichiers et de leur emplacement dans le dépôt local |
| 09/12 | Yasmine | Claude | corriger le chargement de l'alignement pour ne charger que les correspondances valide, après la remarque de Sarah, compréhension message erreur | construire_entrepot.py, journal_ia.md | statut confirmé avec Sarah (valide / a_verifier), script réecrit, conflit résolu en gardant nos deux versions du journal |
| 09/12 | Sarah | ChatGPT | Adapter le script de conversion des fichiers Usagi | Generation de usagi_vers_csv.py et ajout de controles de qualite | Execution du script et verification des 43 correspondances et de leurs statuts |
| 09/12 | Sarah | ChatGPT | Identifier la cause de l'echec de la jointure avec ATHENA | Diagnostic du dictionnaire incomplet | Verification des 13 concepts cibles et execution reussie apres remplacement des fichiers ATHENA |
| 09/12 | Yasmine | Claude | expliquer le message d'erreur sur ma requete   | qualite/comparaison_omop_officiel.sql | correction de ma requete il manquait 2 variables |
| 09/12 | Sarah | ChatGPT | Generer un notebook de verification des diagnostics IRA | Exploration des codes CIM et controle des relations Maps to | Execution du Notebook et verification des concepts SNOMED et des correspondances multiples | 
| 09/12 | Sarah | ChatGPT | Generer un notebook d'exploration de la dialyse | Exploration des actes MIMIC et eIUC et recherche des concepts standards | Execution du notebook et verification des frequences et des concepts ATHENA |
| 09/12 | Sarah | ChatGPT | Corriger une erreur de compatibilite entre pandas et DuckDB | Conversion des types de colonnes | Execution reussie des sections 4 et 5 du notebook |
| 09/12 | Sarah | ChatGPT | Adapter le script automatique aux actes de dialyse | Ajout des deux fichiers Usagi dans usagi_vers_csv.py | Execution reussie et verification des 51 correspondances dont 41 validees |

