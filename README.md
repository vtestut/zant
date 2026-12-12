<div align="center">

# L'Échoppe du bon Zantar

**Bricoles et merveilles pour aventuriers**

*zant — un addon pour WoW Forever qui range tout dans une seule fenêtre.*

![WoW Forever](https://img.shields.io/badge/WoW-Forever-c79c3e)
![Interface 16001](https://img.shields.io/badge/interface-16001-555)
![Version](https://img.shields.io/badge/version-0.6.9-2e7d32)
![Langue](https://img.shields.io/badge/langue-fran%C3%A7ais-1565c0)

</div>

---

## En deux mots

Une touche ouvre l'échoppe. Dedans : des outils qui remplacent une poignée de petits addons,
et un tableau de bord pour piloter les autres (Questie, OpenMap, GearQuest…) sans fouiller
dans dix fenêtres d'options.

zant ne change jamais un réglage sans un clic, garde la valeur d'avant, et sait tout annuler.

<div align="center">

![La page Accueil de zant](docs/captures/accueil.jpg)

*L'accueil : ce qu'il y a à faire, ton personnage, tes métiers, tes donjons.*

</div>

## Ce qu'il y a sur les étagères

### Mon personnage

| | |
|---|---|
| **Accueil** | Ce qu'il y a à faire maintenant, expérience, or, durabilité, sacs, métiers, accès aux donjons, traques d'équipement, et ton personnage en 3D. |
| **Chronique** | Ton journal d'aventure, jour par jour : niveaux, boss, morts, découvertes, captures d'écran, et tes propres notes. |
| **Économie** | Ce que chaque session t'a rapporté, en or et en expérience. |
| **Mes personnages** | Tous tes personnages et la fortune du compte sur une page. |

### Outils

| | |
|---|---|
| **Mode cinéma** | Une touche efface l'interface, pose deux bandes noires et place la caméra à ta vue préférée. Tu choisis ce qui reste visible. Tout revient en combat. |
| **Pêche** | Une seule touche : équiper la canne, lancer, relever. Une autre pour reprendre ton arme. |
| **Émotes** | Une petite fenêtre propose l'émote qui convient quand il se passe quelque chose (niveau, échange, arrivée dans un groupe…), et un catalogue complet s'ouvre d'une touche, avec recherche, favoris et émotes personnalisées. |
| **Boutons de minimap** | Tous les boutons des addons rangés dans un tiroir. |
| **Vente et réparation** | Chez le marchand : répare, puis vend les objets gris et ceux de ta liste. |
| **Infobulles et sacs** | Choisis, ligne par ligne, ce que les addons ajoutent aux infobulles. Deux addons qui disent la même chose se voient tout de suite. |
| **Carte et minimap** | Une grille : une ligne par chose affichée (quêtes, marchands par sorte, récolte…), une case par addon. |

### En images

**Le mode cinéma** — une touche, et il ne reste que le paysage.

![Le mode cinéma : l'interface effacée, deux bandes noires](docs/captures/cinema.jpg)

**Carte et minimap** — une ligne par chose affichée, une case par addon.

![La page Carte et minimap](docs/captures/carte.jpg)

**Infobulles et sacs** — tu choisis chaque ligne, et l'aperçu te montre le résultat tout de suite.

![La page Infobulles et sacs avec son aperçu](docs/captures/infobulles.jpg)

**Chronique** — ton journal d'aventure.

![La page Chronique](docs/captures/chronique.jpg)

**Le catalogue d'émotes** — une touche, une recherche, un clic.

<img src="docs/captures/emotes.jpg" alt="Le catalogue d'émotes" width="380">

### Grimoires

Les fenêtres de Dungeon Journal, AtlasLoot, Attune, GearQuest, Forever Goal Tracker,
Forever Companion, Keep or Toss et LFG Forever, logées dans la même fenêtre.

### Réglages

| | |
|---|---|
| **Profils** | Un clic pour passer d'un ensemble de réglages à un autre : balade, donjon, pêche. |
| **Options des addons** | Les options de tous tes addons, affichées au même endroit, avec une recherche. |
| **Raccourcis** | Les touches de zant et des autres addons, modifiables sur place. |

## Installation

1. Ferme le jeu.
2. Télécharge ce dépôt (bouton vert **Code**, puis **Download ZIP**) et copie le dossier `zant` dans
   `World of Warcraft\_forever_\Interface\AddOns`.
3. Relance le jeu, puis tape `/zant`.

La notice complète est dans [INSTALLATION.md](INSTALLATION.md) : addons conseillés, addons à retirer,
premiers pas, que faire si quelque chose tourne mal.

> **WoW Forever uniquement.** zant ne fonctionne ni sur Retail ni sur Classic.

## Commandes utiles

| Commande | Effet |
|---|---|
| `/zant` | Ouvre ou ferme la fenêtre |
| `/zant cinema` | Allume ou éteint le mode cinéma |
| `/zant emotes` | Ouvre le catalogue d'émotes |
| `/zant profil <nom>` | Applique un profil |
| `/zant test` | Vérifie que le jeu fournit tout ce dont zant a besoin |
| `/zant off` | Arrêt d'urgence : tout est coupé, tes réglages du jeu sont rendus |
| `/zant visible` | Fait revenir l'interface si elle est restée cachée |

Chaque action a aussi sa touche : *Échap > Options > Raccourcis*, catégorie **zant**.

## Les autres addons

Aucun n'est obligatoire. zant détecte ceux qui sont installés ; ce qui dépend d'un addon absent
est simplement vide ou grisé.

| Pour… | zant pilote |
|---|---|
| la carte et la minimap | Questie, OpenMap, Books on Map |
| les infobulles et les sacs | Forever Companion, GearQuest, Keep or Toss, Baganator, Syndicator |
| les grimoires | Dungeon Journal, AtlasLoot, Attune, GearQuest, Forever Goal Tracker, Forever Companion, Keep or Toss, LFG Forever |

Ces addons ne sont pas fournis ici : chacun se télécharge à sa source habituelle.

## Bon à savoir

- zant a été mis au point avec un seul personnage, un druide. Il lit la classe du personnage
  (couleurs, fond des pages, icônes, modèle 3D), mais les autres classes n'ont pas encore été essayées.
- Installe **BugSack** et **!BugGrabber** : en cas d'erreur, `/bugsack` montre quoi envoyer.
- Après une mise à jour du jeu ou d'un autre addon, un interrupteur peut ne plus rien faire :
  `/zant test` dit lequel.
- Les textes sont en français.

---

<div align="center">

*Addon personnel, partagé en privé. Écrit avec Claude.*

</div>
