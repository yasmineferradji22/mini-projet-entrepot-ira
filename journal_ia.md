# Journal d'utilisation de l'IA

| Date | Qui | Outil | Prompt (résumé) | À quoi il a servi | Comment on a vérifié |
| --- | --- | --- | --- | --- | --- |
| 08/12 | Yasmine | Claude | corriger les erreurs de chargement des CSV (guillemets, certificats) et comprendre certains messages d'erreur, aide code 6bis | construire_entrepot.py | code réalisé par nous , basé sur le TP du prof /testé |
| 08/12 | Yasmine | Claude | debug et corriger quand c'est la mauvaise table | etl/01_patients.sql | code écrit par nous avec les notions du cours de l'an dernier, je mets des commentaires à chaque ligne pour éviter de me perdre, puis testé  |
| 08/12 | Yasmine | chatgpt | aider à gérer l'absence de vraies dates dans eICU | etl/02_sejours.sql | code réalisé par nous et commenté ligne par ligne, testé  |
| 08/12 | Yasmine | Claude | analyser le format des codes eICU ,méthode pour l'alignement des diagnostics CIM vers SNOMED (Maps to d'ATHENA), debug/correction des erreurs | etl/04_diagnostics.sql |  écriture du code en se basant sur le tp de l'an dernier et de cette année avec aussi l'aide de l'ia pour cette partie, commentés et testé 
| 08/12 | Yasmine | Claude | comprendre pourquoi 8 % des diagnostics MIMIC n'étaient pas alignés | vocabulaires ATHENA | piste de l'IA =>vocabulaire OMOP Extension manquant vérifiée par nous en ajoutant le vocabulaire, taux passé de 92 % à 98,9 % |
