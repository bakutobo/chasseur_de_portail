# Architecture du projet

Ce document explique comment le jeu est rangé et pourquoi. À relire avant d'ajouter un fichier : si tout le monde range pareil, on retrouve tout sans chercher.

La V33 tenait dans un seul fichier de 9 345 lignes. Ici, c'est l'inverse : **beaucoup de petits fichiers, chacun avec un seul rôle**.

## 1. La carte des dossiers

```
chasseur_de_portail/
├── autoload/            Scripts toujours chargés, appelables de partout
│   ├── evenements.gd      Les annonces du jeu (signaux)
│   ├── partie.gd          La mémoire de la partie, le changement de zone
│   ├── sauvegarde.gd      Écrit la partie dans un fichier, et la relit
│   ├── rythme.gd          Arrêt sur image, ralenti, tremblement de caméra
│   └── sons.gd            Bruitages et musique
├── scenes/              Tout ce qui existe dans le monde du jeu
│   ├── titre/             L'écran titre, lancé au démarrage
│   ├── principal/         Le jeu : le héros, l'interface et la zone en cours
│   ├── zones/             Un sous-dossier par zone (ville_accueil, chateau, salle_test, arene_test, donjon_ville) et portail_zone
│   ├── heros/             Le héros (heros.gd), ses coups (combat_heros.gd), ses animations (animation_heros.gd)
│   ├── ennemis/           ennemi.gd (encaisser), creature.gd (attaquer), boss.gd (phases), un sous-dossier par créature ou boss, portail_creatures
│   ├── objets/            Les objets du monde : fruits de pouvoir, marchands (`marchand/`)
│   └── effets/            Traînées de coup, étincelles, onde de lame, zone de danger, chiffres et mots volants, image du portail, flammes
├── ui/                  Tout ce qui s'affiche par-dessus le jeu (barre de vie, compteur de coups, menus, bandes de cinéma)
├── scripts/             Les scripts qui n'appartiennent à aucune scène
│   └── combat/            Les fiches du combat : coups, armes, zones de touche
├── assets/              Modèles 3D, textures, sons, musiques
└── ancienne-version/    La V33, pour vérifier une règle (Godot l'ignore)
```

**Règle n° 1 : un script se range à côté de sa scène.** Le héros, c'est `scenes/heros/heros.tscn` et `scenes/heros/heros.gd`, dans le même dossier.

Pourquoi : quand on travaille sur le héros, tout ce qui le concerne est au même endroit. Et si on supprime une créature, on supprime un dossier, sans rien oublier ailleurs.

Le dossier `scripts/` sert seulement aux scripts sans scène, par exemple un calcul utilisé par plusieurs personnages.

**Règle n° 2 : on crée un dossier le jour où on a un fichier à mettre dedans.** Pas de dossiers vides « au cas où ».

## 2. La scène principale et les zones

Quand on lance le jeu, Godot ouvre l'écran titre (`scenes/titre/titre.tscn`, voir la section 20), qui laisse ensuite la place à `scenes/principal/principal.tscn`. Celle-ci reste ouverte pendant toute la partie :

```
Principal
├── ZoneActuelle     Vide au départ. On y accroche la zone où l'on joue.
├── Heros            (étape 2) Le héros, toujours présent.
└── Interface        Les barres et les menus, toujours présents.
```

Changer de zone, c'est vider `ZoneActuelle` et y accrocher une autre scène. Le héros et l'interface ne sont pas touchés.

Pourquoi : le héros garde sa vie, son arme et son niveau en passant du QG à un donjon, sans rien avoir à recopier.

**Ce que chaque zone doit contenir :**

- Sa racine est un `Node3D`.
- Un `Marker3D` nommé `DepartHeros` : l'endroit où le héros apparaît, tourné dans le bon sens.

Pour changer de zone depuis n'importe quel script :

```gdscript
Partie.changer_zone("res://scenes/zones/qg/qg.tscn")
```

`ville_accueil` est le bourg fortifié où l'on arrive au lancement (`Partie.ZONE_DE_DEPART`, voir la section 15). On en part par la séquence « le portail surgit », qui mène au `chateau` abandonné (section 16) ; le portail du retour, ouvert après le boss, y ramène.

**D'une ville à l'autre**, on passe par la porte : le nœud `PorteDeVille` (`scenes/zones/porte_de_ville/`), posé dans la porte de `ville_accueil` et de `brumefer`. Quand le héros s'en approche, G ouvre la liste des villes (`ui/choix_de_ville/`) ; il part, l'écran devient noir (`VoileDeVoyage`) et il arrive à la porte de l'autre ville. Toutes les villes sont ouvertes dès le début. Ajouter une ville : une ligne dans `Sauvegarde.VILLES`, une dans `ChoixDeVille.FICHES`, et un `PorteDeVille` dans sa porte. Contrôle : `scenes/outils/controle_portes`.

`salle_test` est la salle grise pour essayer le héros. On n'y arrive plus en jouant : pour y aller, remettre son chemin dans `Partie.ZONE_DE_DEPART` le temps d'un essai. Elle n'a plus de caméra : celle du héros (`Heros/PivotCamera/BrasCamera/Camera`) prend le relais.

`arene_test` est l'arène où les créatures sortent d'un portail, vague après vague. On y entre par le portail bleu de `salle_test`.

**Passer d'une zone à l'autre en marchant :** on pose un `PortailZone` (`scenes/zones/portail_zone/`) dans la zone, et on choisit la zone d'arrivée dans l'inspecteur. Quand le héros entre dedans, il appelle `Partie.changer_zone`.

## 3. Les autoloads

Un autoload est un script que Godot charge tout seul au lancement et qui reste là toute la partie. On l'appelle par son nom depuis n'importe où. On les règle dans Projet > Paramètres du projet > Globaux.

| Nom | Rôle |
| --- | --- |
| `Evenements` | Les annonces du jeu. Il ne contient que des signaux. |
| `Partie` | Sait dans quelle zone on est et sait en changer. |
| `Sauvegarde` | Écrit la partie dans un fichier et la relit (section 20). |
| `Rythme` | Règle la vitesse du temps (arrêt sur image, ralenti) et fait trembler la caméra. |
| `Sons` | Joue les bruitages (`Sons.jouer("epee")`) et la musique de la zone. |

**Attention :** Godot lit la liste des autoloads à l'ouverture du projet. Si un autoload est ajouté pendant que Godot est ouvert (par un `git pull`, par exemple), il affiche « Identifier not declared ». Il suffit de recharger : Projet > Recharger le projet actuel.

**On en garde le moins possible.** Un autoload est pratique parce que tout le monde peut y toucher, et c'est aussi son danger : si une valeur est fausse, n'importe quel script peut être le coupable. Avant d'en créer un, on se demande : est-ce que ça doit vraiment exister pendant toute la partie et être connu de tout le jeu ?

Celui qu'on ajoutera le moment venu : `Audio` (étape 8).

## 4. Comment les morceaux se parlent

Trois façons, de la plus proche à la plus lointaine :

1. **Un parent parle à son enfant : il appelle une fonction.** Le héros dit à son arme `arme.frapper()`.
2. **Un enfant parle à son parent : il émet un signal.** L'arme annonce `cible_touchee`, le héros écoute. L'enfant ne sait pas qui l'écoute, donc on peut le réutiliser ailleurs.
3. **Deux morceaux éloignés : ils passent par `Evenements`.** Un ennemi meurt, il annonce `Evenements.ennemi_tue`. L'or, l'XP et les quêtes écoutent, chacun de son côté.

À retenir : **on appelle vers le bas, on signale vers le haut**.

Pourquoi : si un script va chercher un autre nœud avec un long chemin (`get_node("../../Interface/BarreVie")`), il casse dès qu'on déplace quelque chose. Avec un signal, on peut tout réorganiser sans rien casser.

## 5. Règles de nommage

Les noms qu'on invente sont **en français, sans accents**. Les mots de Godot restent en anglais (`func`, `_ready`, `Node3D`).

| Quoi | Comment | Exemple |
| --- | --- | --- |
| Fichiers et dossiers | minuscules avec `_` | `boss_golem.tscn`, `salle_test/` |
| Nœuds dans une scène | Majuscule à chaque mot | `Heros`, `ZoneActuelle`, `BarreVie` |
| Classes (`class_name`) | Majuscule à chaque mot | `class_name Ennemi` |
| Variables et fonctions | minuscules avec `_` | `points_de_vie`, `prendre_degats()` |
| Fonctions : un verbe | à l'infinitif | `sauter()`, `changer_zone()` |
| Variable vrai ou faux | commence par `est_` ou `peut_` | `est_mort`, `peut_attaquer` |
| Constantes | MAJUSCULES avec `_` | `VITESSE_MARCHE` |
| Privé (réservé au script) | commence par `_` | `_temps_restant`, `_calculer()` |
| Signaux | ce qui vient de se passer | `zone_changee`, `ennemi_tue` |
| Réponse à un signal | `_on_` + nœud + signal | `_on_zone_changee()` |
| Actions de commande | verbe à l'infinitif | `attaquer`, `esquiver` |

Une scène et son script portent le même nom : `heros.tscn` et `heros.gd`, racine nommée `Heros`.

On garde `_on_` en anglais parce que Godot écrit ce nom tout seul quand on connecte un signal dans l'éditeur.

**On écrit toujours le type** des variables et des fonctions :

```gdscript
var points_de_vie: int = 100

func prendre_degats(quantite: int) -> void:
	points_de_vie -= quantite
```

Pourquoi : Godot signale l'erreur avant même de lancer le jeu si on met un texte à la place d'un nombre, et il propose les bons noms quand on tape.

**L'ordre dans un script**, toujours le même :

1. `extends`, puis `class_name` s'il y en a un
2. le commentaire `##` qui dit à quoi sert le script
3. les signaux
4. les constantes
5. les variables `@export` (réglables dans l'éditeur)
6. les autres variables
7. les variables `@onready` (les nœuds enfants)
8. `_ready()`, `_process()`, `_physics_process()`
9. les fonctions publiques
10. les fonctions privées (`_...`)

**Pas de chiffre perdu dans le code.** On écrit `const VITESSE_MARCHE: float = 7.0` en haut du script, pas `7.0` au milieu d'un calcul. Les valeurs viennent du cahier des charges.

## 6. Les noms des commandes

On ne teste jamais une touche directement dans le code. On teste une **action**, et l'action est reliée aux touches et à la manette dans Projet > Paramètres du projet > Contrôles.

Pourquoi : le même code marche au clavier et à la manette, et on peut changer une touche sans toucher au code.

Les premières actions : `interagir` (G, manette : haut de la croix ; parler à un marchand), `boire_potion` (C, manette : bas de la croix), `bouger_gauche`, `bouger_droite`, `bouger_avant`, `bouger_arriere`, `regarder_gauche`, `regarder_droite`, `regarder_haut`, `regarder_bas` (caméra à la manette ; à la souris, la caméra suit le mouvement directement), `sauter`, `esquiver`, `sprinter`, `attaquer`, `contrer`, `equiper_poings`, `equiper_dague`, `equiper_katana`, `equiper_lance`, `equiper_arme_precedente`, `equiper_arme_suivante`.

Pour ZQSD, on choisit des touches « physiques » : c'est la position de la touche qui compte, donc ça marche aussi sur un clavier QWERTY.

## 7. Les couches de collision

Une couche dit « qui je suis », un masque dit « qui je peux toucher ». Les couches ont un nom dans Projet > Paramètres du projet > Noms des couches > Physique 3D.

| N° | Nom | Qui est dessus |
| --- | --- | --- |
| 1 | `monde` | Sols, murs, obstacles |
| 2 | `heros` | Le corps du héros |
| 3 | `ennemis` | Le corps des créatures et des boss |
| 4 | `ombres` | Le corps des ombres alliées |
| 5 | `coups_heros` | Les zones de frappe du héros et des ombres |
| 6 | `coups_ennemis` | Les zones de frappe des ennemis |
| 7 | `interactions` | Marchands, portails, objets à ramasser |

Pourquoi : un coup du héros regarde seulement la couche `ennemis`. Il ne peut pas toucher le héros lui-même ni un mur, sans une seule ligne de code.

## 8. Les groupes

Un groupe est une étiquette collée sur un nœud (onglet Nœud > Groupes).

| Groupe | Qui |
| --- | --- |
| `heros` | Le héros (un seul) |
| `ennemis` | Toutes les créatures et les boss |
| `ombres` | Toutes les ombres alliées |

Exemple : `get_tree().get_first_node_in_group("heros")` trouve le héros où qu'il soit.

## 9. Mesures et directions

- **1 unité = 1 mètre.** Le héros mesure environ 2 unités, comme dans la V33. Dans Blender aussi, on modélise en mètres.
- **L'origine d'un personnage est à ses pieds**, au niveau du sol. Comme ça, le poser à la hauteur 0 le pose sur le sol.
- **Un personnage regarde vers −Z**, c'est le sens « devant » de Godot.
- Le moteur physique est Jolt Physics, celui que Godot conseille pour la 3D.
- L'interface est dessinée pour un écran de 1920 × 1080 et s'adapte toute seule aux autres tailles.

## 10. Le combat

Un coup, c'est une fiche qui voyage de celui qui frappe à celui qui est touché.

1. **La touche.** Pour le héros, c'est la lame de l'arme qui touche : pendant la partie active du geste, `Lame` (`scripts/combat/lame.gd`) regarde à chaque image ce que la lame traverse. Si la lame ne passe pas dans une créature, elle n'a rien. Les créatures, elles, posent encore une zone devant elles avec `ZonesTouche` (`cercle`, `cone` ou `ligne`).
2. **La fiche.** Pour chacun, il remplit une fiche `Coup` : dégâts, direction du recul, critique, étourdissement.
3. **L'envoi.** Il appelle `cible.recevoir_coup(coup)`. La cible décide de ce qu'elle en fait.
4. **Les effets.** Il demande à `Rythme` l'arrêt sur image et le tremblement, et annonce `Evenements.coup_porte`.

| Fichier | Rôle |
| --- | --- |
| `scripts/combat/coup.gd` | La fiche d'un coup qui vient de toucher |
| `scripts/combat/arme.gd`, `coup_arme.gd` | Les fiches de réglages d'une arme et de ses 3 coups |
| `scripts/combat/armes.gd` | **Tous les chiffres des 4 armes.** C'est ici qu'on équilibre. |
| `scripts/combat/zones_touche.gd` | Les trois formes de zone |
| `scripts/animation/garde_de_lame.gd` | Sort la lame du corps de celui qui la tient, en tournant le poignet. Coincée entre deux parties du corps (la roulade), elle les écoute toutes à la fois. Elle repart de la correction de l'image d'avant : le poignet ne claque pas |
| `scripts/animation/tissu_souple.gd` | Donne sa physique à ce qui pend (cape, tabard, barbe, corde...) : chaque os retombe, se balance et reste hors du corps |
| `scripts/animation/pendants.gd` | Regarde ce qui pend sur une créature ou un habitant (os « Barbe », « Corde », « Lanterne ») et y met un `TissuSouple` |
| `scripts/animation/tenir_objet.gd` | Referme la main d'un habitant sur ce qu'il porte (marteau, panier, fourche...), quel que soit le geste qu'il joue |
| `scripts/animation/corps_inerte.gd` | La chute d'une créature morte, avec la physique. `GardeLaTaille` lui garde sa taille : sans elle, un colosse agrandi rétrécissait en tombant |
| `scripts/combat/lame.gd` | La lame d'une arme : ce qu'elle traverse pendant la frappe |
| `scenes/heros/combat_heros.gd` | Combos, contre, coups spéciaux du héros |
| `autoload/sons.gd` | Bruitages et musique : `Sons.jouer("epee")`, musique selon la zone |
| `assets/sons/fabrication/fabriquer_sons.py` | Fabrique tous les sons et les musiques par le calcul (voir le LISEZMOI à côté) |
| `ui/style_jeu.gd` | Les couleurs et les formes communes à toute l'interface (barres, cases, textes) |
| `scenes/heros/pouvoirs_heros.gd` | Les pouvoirs du fruit mangé : touches R (pouvoir), A (compétence), V (ultime), jauge, maîtrise |
| `scenes/heros/pouvoirs/` | Un script par fruit (`fruit_seuil.gd`, `fruit_echo.gd`, `fruit_ronce.gd`, `fruit_braise.gd`, `fruit_serment.gd`, `fruit_givre.gd`), tous `extends PouvoirFruit` |
| `scenes/objets/fruit/fruit.gd` | Un fruit de pouvoir, sur un autel ou sorti d'un coffre : le héros s'approche et le mange |
| `scenes/zones/ville_accueil/autels_des_fruits/` | En ville, les autels des fruits déjà trouvés : on y change de fruit |
| `scenes/heros/ciblage.gd` | Cibler un ennemi (touche Tab ou clic molette) : choix de la cible et marque au-dessus d'elle |
| `scenes/ennemis/ennemi.gd` | La base de toute créature : PV, recul, étourdissement, projection |

**Tout ce qui se fait frapper commence par `extends Ennemi`.** Il hérite de `recevoir_coup` et n'écrit que ce qui lui est propre, dans `_agir`, `_quand_blesse` et `_quand_mort`. Le mannequin (`scenes/ennemis/mannequin/`) est l'exemple le plus court. Les vraies créatures écrivent `extends Creature`, qui ajoute l'attaque (voir « Les créatures » plus bas).

Le héros aussi a une fonction `recevoir_coup` : une créature le frappe exactement de la même façon.

### Les retours du combat : vie, chiffres, compteur

Trois morceaux écoutent `Evenements` et ne connaissent ni le héros ni les ennemis :

| Morceau | Rôle |
| --- | --- |
| `scenes/effets/retours_combat/` (nœud `RetoursCombat` de la scène principale) | À chaque `coup_porte`, fait apparaître le chiffre de dégâts et un mot (« POW ! ») au-dessus de la cible. Les mots sont dans ses constantes. |
| `ui/barre_vie/` | La barre de PV, en haut à gauche. Écoute `heros_vie_changee`. |
| `ui/compteur_coups/` | Le compteur de coups à droite (BIEN à 5, SUPER à 15, INCROYABLE à 30, LÉGENDAIRE à 50). Retombe à 0 après 2,5 s ou quand le héros est blessé. |

La vie du héros est dans `heros.gd` (`points_de_vie`, `recevoir_coup`, `soigner`). À 0 PV il tombe (`heros_mort`) et reste à terre jusqu'à `renaitre()` (`heros_renait`), appelé par l'écran de défaite (voir juste après). Les outils d'essai mettent `Heros.renait_tout_seul = true` pour qu'il se relève seul.

Le mannequin affiche sous ses PV le dernier coup, le total de la série et les dégâts par seconde (DPS).

### Tomber et recommencer

| Morceau | Rôle |
| --- | --- |
| `ui/ecran_defaite/` (nœud `EcranDefaite` de la scène principale) | Il lance le ralenti de la chute (`ChuteAuRalenti`), puis met le jeu en pause et montre le coup mortel, la vie qui restait au boss, un conseil, et deux choix : « Recommencer » ou « Rentrer en ville ». Si le boss tombe en même temps que le héros, le héros se relève sans cet écran. |
| `ui/ecran_defaite/chute_au_ralenti.gd` (`ChuteAuRalenti`) | 3,7 s de ralenti sur le coup mortel et la chute, vus par une caméra de cinéma. Elle essaie des dizaines de places et garde celle d'où l'on voit le mieux le héros et celui qui l'a frappé, sans mur entre eux ; dans un recoin, elle ne filme que le héros, ou laisse la caméra du joueur. Espace ou Échap le passe. Les signes de jeu (zones rouges, arcs des coups, textes du décor) sont sur le calque d'affichage 3, qu'elle ne regarde pas. |
| `scripts/combat/noms_des_coups.gd` (`NomsDesCoups`) | Le nom et le conseil de chaque coup. La clé est `Coup.nom`, remplie par celui qui frappe (`Creature.nom_du_coup`). **Nouvelle attaque = une ligne ici**, et une dans `essai_conseils`. |
| `Partie.etapes_des_donjons` | Pour chaque donjon commencé, la porte d'où l'on repart. Le donjon l'écrit (`noter_l_etape`) à chaque salle nettoyée et devant le boss ; il l'oublie quand il est fini. Elle est sauvegardée. |
| `Partie.recommencer()` | Refait le lieu à neuf. Le donjon rouvre les salles déjà nettoyées et pose le héros à la porte (`preparer_le_retour`, `lieu_de_reprise` dans `chateau.gd` et `mine.gd`, tableaux `PORTES`). L'or, l'expérience et les victoires des fruits sont gardés ; les potions et les flèches redeviennent celles de la porte. |

En arrivant à la porte, le héros sort de sa couche de collision pendant 3 images (`_se_cacher_des_seuils`) : la physique le croyait encore à l'endroit de sa chute, et la salle se refermait toute seule.

Deux outils vérifient tout cela, et `film_defaite` le filme : `scenes/outils/essai_defaite/` (des chutes à répétition, n'importe où dans la salle avec `--partout`, puis un donjon entier avec `--essai=parcours`) et `scenes/outils/essai_conseils/` (il suit chaque conseil à la lettre et vérifie que le héros n'est plus touché).

### Les animations du héros

Les gestes du héros ne sont plus écrits par script. Ils viennent de deux packs d'animations faites par un animateur (Quaternius, licence CC0), rangés dans `assets/animations/quaternius/` (voir son `LISEZMOI.md`). Le héros est un chevalier en armure (`assets/modeles/chevalier/`), fabriqué par le script Blender `assets/modeles/scripts_blender/chevalier.py`. Il garde le squelette des packs : c'est pour ça que tous les gestes marchent sur lui. Pour changer son armure, on modifie le script et on le relance (la commande est en haut du fichier).

| Morceau | Rôle |
| --- | --- |
| `scenes/heros/heros.gd` | Dit ce qui se passe : vitesse, saut, esquive, coup reçu, chute. Il appelle `Modele/Animation`. |
| `scenes/heros/animation_heros.gd` (nœud `Modele/Animation`) | Choisit le geste à jouer et fait les fondus. Quatre états : DEPLACEMENT, GESTE, RETOUR, KO. |
| `scripts/combat/armes.gd` | Pour chaque coup : le nom du geste, son retour en garde, et les moments où la lame peut toucher. |
| `scenes/heros/elan_du_corps.gd` | Fait participer tout le corps à un coup de poing : le pas, la rotation des hanches et du buste, la flexion des jambes, et l'uppercut (réglages `pas`, `rotation_du_corps`, `flexion` de chaque coup dans `armes.gd`). |
| `scenes/ennemis/cape.gd` | Fait flotter la cape d'une créature comme du tissu (os « Cape.x.y » du modèle, noeud SpringBoneSimulator3D). |
| `scenes/heros/tenue_de_lame.gd` | Tourne la main droite pour que la lame pointe où on veut (vers le sol au repos, le long du fourreau quand on dégaine). |

**Le fourreau et le bouclier.** La touche X range ou sort l'épée. Ce geste n'existe pas dans les packs : `animation_heros.gd` le fait par calcul (voir « LE FOURREAU » dans le script). La main droite va à la poignée, tire l'épée le long du fourreau, puis le bras se replace. Il y a deux épées et deux boucliers dans la scène du héros : épée en main ou au fourreau, bouclier au bras ou dans le dos. Un seul de chaque est visible à la fois. Le bouclier reste dans le dos. Tant qu'on garde le bouton `contrer` enfoncé, le héros lève son bouclier : un coup qui arrive de face est arrêté (`recevoir_coup` dans `heros.gd`).

**Le bouclier fatigue le bras** (`scenes/heros/fatigue_bouclier.gd`, `FatigueBouclier`). Chaque coup arrêté le charge selon ses dégâts. À bout (environ trois gros coups à la suite), le bras cède : la moitié de ce coup passe et le héros reste ouvert une seconde, sans bouclier, ni attaque, ni pouvoir (l'esquive revient après 0,4 s). Bouclier baissé, le bras est reposé en deux secondes ; levé, presque pas. Une parade ne fatigue pas, la Charge du Serment non plus. On le voit venir : le bras descend puis tremble (`BrasBouclier`), le bruit du choc change (`bouclier_fatigue`, puis `bouclier_cede`), et une fine ligne sous la vie (`LigneBouclier`), visible seulement bouclier levé, se vide et rougit. `scenes/outils/essai_bouclier/` vérifie ces règles, et mesure contre les vraies créatures ce que coûte un bouclier toujours levé.

Trois règles à connaître :

- **Un coup = un geste + un retour.** Le geste de frappe ne peut pas être coupé. Le retour en garde peut l'être, en se déplaçant ou en enchaînant le coup suivant.
- **L'avancée.** Dans un coup d'épée, l'animateur fait avancer le corps. Godot nous donne ce déplacement (`root_motion_track`) et c'est `heros.gd` qui déplace le héros en entier. Le héros n'avance pas si une créature est juste devant lui.
- **Les pieds ne glissent pas.** Chaque geste de déplacement est joué plus ou moins vite selon la vitesse réelle du héros (`VITESSE_DU_GESTE_...` dans `animation_heros.gd`).

Les armes en main sont accrochées à l'os de la main (`Armes/MainDroite`, un `BoneAttachment3D` sur l'os `RightHand`). Pour utiliser un autre geste des packs : écrire son nom dans `armes.gd` (les gestes du second pack commencent par `ual2/`) et régler `debut_frappe` et `fin_frappe` sur le moment où la lame passe devant le héros.

Il y a trois armes : les poings (touche 1), l'épée (touche 2) et l'arc (touche 3, une fois acheté). La dague et la lance reviendront quand elles auront leurs propres gestes.

### L'arc

On maintient `attaquer` pour bander (la caméra se rapproche, le héros marche lentement), on relâche pour tirer. Esquiver ou lever le bouclier annule le tir. Plus l'arc est bandé, plus la flèche part vite et fait mal ; à la tête, c'est un critique.

**Viser, c'est le travail du joueur.** La flèche part tout droit vers le viseur, puis elle retombe en courbe : à 20 m, elle descend d'environ 2,7 m (`ArcHeros.chute`). Rien ne corrige le tir, même sur un ennemi ciblé : la caméra met le viseur sur lui et le suit, mais il faut viser plus haut, et devant lui s'il court. Lâcher juste quand l'arc arrive à fond donne un tir parfait (dégâts × 1,3). Après 2 s bandé à fond, le bras tremble de plus en plus. Pour une courbe plus ou moins forte : `VITESSE_FAIBLE`, `VITESSE_FORTE` (`arc_heros.gd`) et `GRAVITE` (`fleche.gd`).

| Morceau | Rôle |
| --- | --- |
| `scenes/heros/arc_heros.gd` (nœud `Modele/Arc`) | Les états de l'arc : REPOS, ENCOCHE, BANDE, RELACHE. **Les réglages de l'arc sont ici** (dégâts, vitesses, temps). |
| `scenes/heros/geste_de_l_arc.gd` | Pose le corps par le calcul (`SkeletonModifier3D`) : les packs n'ont aucun geste d'arc. Les jambes se campent, le dos s'ouvre, l'arc se lève en bandant, et le corps encaisse le tir. Il dit aussi où sont l'arc, la flèche et le carquois (pendu à l'os des hanches, il se balance). |
| `assets/modeles/arc/` | L'arc, la flèche et le carquois, dans le style de l'armure du héros. Fabriqués par `assets/modeles/scripts_blender/arc.py` : pour les changer, modifier le script et le relancer. |
| `scenes/effets/fleche/fleche.gd` | La flèche : elle vole, retombe, se plante, et se ramasse si elle n'est pas cassée. |
| `ui/viseur_arc/viseur_arc.gd` | La courbe de la flèche si on lâche maintenant (`Fleche.prevoir`, mêmes calculs que le vrai vol) : rouge, verte quand elle arrive sur un ennemi, plus claire au moment parfait. Il n'y a pas de point au milieu de l'écran. |
| `scenes/outils/essai_arc/essai_arc.tscn` | L'essai automatique de l'arc ; `-- --jouer` pour essayer soi-même, `-- --film` pour filmer. |

Le bon côté de l'épée reste le combat de près. Un ennemi touché de loin vient vers le héros.

### Les créatures

Trois étages, du plus général au plus précis :

| Fichier | Rôle |
| --- | --- |
| `scenes/ennemis/ennemi.gd` | **Encaisser** : PV, recul, étourdissement, projection. |
| `scenes/ennemis/creature.gd` | **Attaquer** : choisir une cible, la rejoindre, prévenir, frapper, mourir. |
| `scenes/ennemis/rodeur/`, `ombre_rapide/`, `colosse/`, `mage_neant/` | Ce qu'une créature a de particulier. Quelques lignes chacune. |

`creature.gd` est une **machine à états** : la créature est toujours dans un seul état, et chaque état a sa petite fonction.

```
APPARITION → POURSUITE → PREPARATION → ATTAQUE → POURSUITE ...
                 ETOURDIE (si elle est sonnée)     MORTE (à 0 PV)
```

- **POURSUITE.** Toutes les 0,6 s, elle choisit la cible la plus proche (le héros, plus tard les ombres). Elle la rejoint en contournant les obstacles.
- **PREPARATION.** La cible est à portée : elle s'arrête, devient rouge et affiche « ! ». C'est le moment de contrer ou d'esquiver. Elle ne tourne plus : on peut passer dans son dos ou s'éloigner.
- **ATTAQUE.** Le coup part. Elle pose une zone avec `ZonesTouche` et envoie une fiche `Coup` au héros, exactement comme le héros le fait pour elle. Puis elle attend 1,5 à 2,5 s avant de recommencer.

Un coup du héros ne casse pas l'attaque d'une créature. Pour l'arrêter, il faut l'étourdir (contre, crochet, uppercut) ou la tuer.

**Les chiffres d'une créature** (PV, dégâts, vitesse, portée, avertissement) se règlent dans sa scène, panneau Inspecteur. Ils viennent du cahier des charges.

**Ajouter une créature :** copier le dossier `rodeur/`, renommer la scène et le script, changer le modèle sous `Modele/Glb`, régler les chiffres. Pour un comportement à part, on réécrit `_frapper` (le Colosse touche tout autour de lui), `_vitesse_de_poursuite` (le Mage reste à distance) ou `_pendant_attaque` (le Rôdeur bondit). Le modèle doit avoir les 8 animations de `assets/modeles/LISEZMOI.md`.

**Les chemins.** Chaque créature a un nœud `Navigation` (`NavigationAgent3D`). Il calcule le chemin sur la carte de la zone, le « navmesh ». Dans une zone, tout ce qui est sous un nœud `NavigationRegion3D` nommé `Navigation` (sol, murs, obstacles) sert à calculer cette carte au lancement : voir `arene_test`. Sans carte, la créature va tout droit.

**Le portail.** `scenes/ennemis/portail_creatures/` fait sortir une liste de créatures, une toutes les 0,4 à 0,75 s : `portail.lancer_vague([...])`. Il annonce `vague_terminee` quand toutes sont mortes. Chaque créature a 6 % de chance d'être une élite (plus grosse, rouge, 2,6 fois plus de PV).

**La boule du Mage** (`mage_neant/boule_neant.gd`) vole tout droit. Si le héros la contre, elle repart vers le mage.

Quand une créature meurt, elle annonce `Evenements.ennemi_tue`. `Partie` écoute et donne l'expérience ; l'or et les quêtes viendront s'y brancher.

### Les boss

Un quatrième étage au-dessus de `Creature` :

| Fichier | Rôle |
| --- | --- |
| `scenes/ennemis/boss.gd` | **Ce que tous les boss ont en commun** : l'entrée en scène, les phases, le choix des attaques, les zones rouges, le contre parfait, la barre de vie. |
| `scenes/ennemis/chevalier_neant/` | Le boss du donjon 1 : ses 6 attaques et ses chiffres. |
| `scenes/effets/zone_danger/` | La zone rouge dessinée au sol avant un coup. Elle se remplit : quand elle est pleine, le coup part. |

Le boss est toujours dans un seul **moment** :

```
ENTREE → MARCHE → ATTAQUE → MARCHE → ATTAQUE ...
            RUGISSEMENT (il passe en phase 2)     A_GENOUX (contré ou essoufflé)     MORT
```

- **Les phases.** Sous 50 % de ses PV, il rugit 1,6 s et passe en phase 2 : vitesse × 1,3, 0,6 s entre deux attaques au lieu de 1 s, avertissements 25 % plus courts, et de nouvelles attaques.
- **Les attaques.** Entre deux attaques il marche vers le héros. Il en tire une au sort parmi celles qui sont possibles à cette distance, jamais deux fois la même d'affilée. Après 3 attaques, il reste à genoux 1,3 s : c'est le moment de frapper.
- **Le contre parfait.** Contrer un de ses coups lui retire 40 + 3 × Force PV et le met à genoux 2,5 s. Un coup marqué `est_imparable` dans sa fiche `Coup` (le saut écrasant) traverse la garde : il faut l'esquiver.
- **Un boss ne recule pas** et ne peut être ni étourdi ni projeté (`facteur_recul = 0`, `peut_etre_etourdi` décoché dans sa scène). Il est intouchable pendant son entrée.

**Une attaque est une fonction qui se lit de haut en bas**, comme une recette :

```gdscript
func balayage() -> void:
	_viser_le_heros()
	_annoncer_cone(7.5, 0.2, 0.9)             # la zone rouge, pendant 0,9 s
	_jouer_pendant(&"preparation", 0.9)
	if not await _annonce(0.9):               # on attend 0,9 s
		return
	_rejouer(&"attaque")
	if not await _attendre(0.12):             # l'épée arrive
		return
	_frapper_cone(7.5, 0.2, 1.0)              # le coup, dégâts × 1
```

`await` met la fonction en pause et la reprend plus tard. `_attendre` répond faux si l'attaque a été coupée entre-temps (contre, changement de phase, mort) : d'où le `return` après chaque attente.

**Les attaques du Chevalier du Néant** (chiffres du cahier des charges, en haut de `chevalier_neant.gd`) :

| Phase | Attaque | Ce qu'il fait | Comment s'en sortir |
| --- | --- | --- | --- |
| 1 | `balayage` | Grand arc devant lui, portée 7,5 | Contrer, ou esquiver au dernier moment |
| 1 | `combo` | 3 coups en avançant (× 1, × 1, × 1,5) | Contrer le premier, ou passer dans son dos |
| 1 | `charge` | Fonce sur 11 unités en ligne droite | Faire un pas de côté, ou contrer |
| 2 | `teleportation` | Réapparaît dans le dos du héros, frappe en cercle (rayon 3,8) | Contrer, ou s'éloigner |
| 2 | `ondes_de_lame` | 2 salves de 3 projectiles | Les renvoyer avec un contre, ou se décaler |
| 2 | `saut_ecrasant` | Saute sur le héros, rayon 5. Imparable | Sortir du cercle. Il reste accroupi 0,8 s après |

**Ajouter un boss :** copier le dossier `chevalier_neant/`, changer le modèle sous `Modele/Glb`, régler les chiffres dans l'inspecteur, écrire ses attaques et la liste `_attaques_possibles`. Le modèle doit avoir les animations `repos`, `marche`, `apparition`, `rugissement`, `genoux` et `mort`, plus celles de ses attaques.

Pas encore faits : la phase 3 (la nova), l'extraction de l'ombre du boss, la relique et l'or de la victoire, les dégâts des ombres divisés par deux.

## 11. Plus tard : les données à part du code

À l'étape 7, les chiffres du jeu (armes, créatures, donjons) iront dans des fichiers de données `.tres`, dans un dossier `donnees/`. Régler la difficulté voudra dire changer un chiffre dans l'éditeur, sans ouvrir un script. C'est l'idée du tableau d'équilibrage de la V33, en plus propre. Les fiches `Arme` et `CoupArme` sont déjà prêtes pour ça : aujourd'hui `armes.gd` les remplit, demain ce seront des fichiers.

## 12. Le premier donjon et l'interface de jeu

### La zone `donjon_ville` (Ville en ruine, rang E)

`scenes/zones/donjon_ville/` : un couloir de 22 de large, qu'on parcourt vers −Z. L'entrée, trois salles de combat (5, 7 puis 9 créatures), la salle du boss.

| Fichier | Rôle |
| --- | --- |
| `donjon_ville.gd` / `.tscn` | Fabrique le décor au lancement (sol, murs, obstacles, lampadaires), crée les salles, calcule les chemins. |
| `kit_decor.gd` | Charge les pièces `assets/modeles/decor/ville/*.glb`, avec ou sans collision. |
| `salle_donjon.gd` | Une salle : seuil, deux barrières, deux portails, vague de créatures, soin de 15 % à la fin. |

Pour régler une salle : le tableau `SALLES` en haut de `donjon_ville.gd`. Pour poser un obstacle : une ligne dans `_poser_obstacles`. On y entre par le portail « Donjon 1 » de `salle_test`. Depuis le 20 décembre 2026, ce n'est plus le donjon du jeu : c'est le `chateau` (section 16). `donjon_ville` reste pour les essais.

**La salle du boss.** Quand le héros franchit son seuil, une barrière se ferme derrière lui, un portail s'ouvre à `EmplacementBoss` (un `Marker3D`) et le Chevalier du Néant en sort. Le boss annonce `Evenements.boss_apparu`, `boss_vie_changee` et `boss_vaincu` : la barre du boss les écoute. Trois secondes après sa mort, la barrière tombe et le portail de sortie s'ouvre (plus tard : après l'extraction de son ombre). Voir « Les boss » dans la section 10.

### L'expérience et les niveaux

Dans l'autoload `Partie` : `niveau`, `experience`, `gagner_experience()`. Il écoute `ennemi_tue` et donne l'`experience` de la créature. À chaque niveau : PV max +20 (tous rendus), Force +1, points de compétence. Il annonce `xp_changee` et `niveau_gagne`.

### L'interface

| Dossier | Rôle |
| --- | --- |
| `ui/barre_xp/` | Niveau, rang et XP, en bas. Écoute `xp_changee`. |
| `ui/barre_competences/` | 6 cases (A R T, Y U H), grisées tant que verrouillées. Se vide pendant la recharge quand le jeu annonce `competence_utilisee(case, recharge)`. |
| `ui/barre_boss/` | Nom, PV et phase du boss, en haut. Cachée sans boss. |


## 13. Les fruits de pouvoir

Le héros porte un seul fruit à la fois. Chaque fruit donne un passif, un pouvoir (R, manette RB), une compétence (A, manette LB) et un ultime (V, gâchette droite). La jauge de l'ultime se remplit en frappant (5 par point de dégât) et en parant (25 par contre) ; elle est affichée dans la case V, en bas à droite.

| Fruit | Passif | R | A | V |
| --- | --- | --- | --- | --- |
| Seuil (bleu `#5fc8ff`) | Pas de faille : esquive plus longue, faille au sol qui ralentit | Passage : dans le dos de la cible, coup suivant × 2 | Ancre : poser, puis revenir dessus | Effondrement : les ennemis tombent dans un portail et retombent du ciel, sonnés |
| Écho (or `#e8d38a`) | Réplique : le 3e coup du combo se répète 0,5 s après | Résonance : chaque coup est répété à 50 % pendant 7 s | Double : un fantôme doré rejoue les 3 derniers coups | Glas : onde qui fait chanceler, puis les coups récents reviennent d'un coup |
| Ronce (cramoisi `#c4283f`) | Sève volée : au 3e coup du combo, des racines prennent les jambes de l'ennemi, le ralentissent et boivent sa force ; chaque gorgée soigne le héros | Branche vorace : des branches sortent de terre, filent sur 12 m, transpercent et tiennent les ennemis ; elles s'arrêtent sur un mur ou une grosse bête | Étreinte : des racines tiennent un ennemi, même loin (13 m), 3,5 s. A encore une fois : Empaler, des pieux jaillissent sous lui | Forêt vivante : racines géantes et arbres tout autour ; les ennemis sont tenus, bus, puis empalés |
| Braise (orange `#e8622a`) | Embrasement : le 3e coup du combo enflamme ; l'ennemi qui meurt en brûlant passe le feu à ses voisins, une seule fois | Lame ardente : l'arme brûle 7 s, coups × 1,5. R encore une fois, épée en main : Percée, un dash la lame en avant qui traverse les ennemis (une par Lame ardente) | Ruée : fonce, laisse du feu au sol, s'arrête aux murs | Brasier : explosion qui repousse et enflamme |
| Serment (argent pâle `#c9d6e6`) | Riposte : après une parade, le coup suivant × 2 | Rempart : coups reçus divisés par 2 quelques secondes | Charge : au bouclier, avec n'importe quelle arme ; pousse et étourdit | Jugement : des épées de lumière tombent sur les ennemis proches |
| Givre (bleu glacier `#7fe3e6`) | Engelure : les coups ralentissent, le 3e du combo gèle, le suivant brise la glace × 2 | Lance de glace : traverse et gèle les ennemis, casse sur un mur ou une grosse bête | Muraille : un mur de glace de 5 m, 7 s. A encore une fois : Éclats, il explose vers l'avant (× 2 sur un ennemi gelé) | Grand Froid : tout gèle à 8 m autour, puis tout casse |

Le Givre ne gèle pas les grosses bêtes ni les boss (`est_lourde()`, `Boss`), la Ronce ne les immobilise pas : ils sont ralentis. Tout ce que la Ronce boit (`_boire`) soigne le héros.

### Où trouver les fruits

- **Un donjon, un fruit** : la règle voulue par Patron (24 décembre 2026). Un donjon qui a le sien le nomme sur son coffre (`Coffre.fruit_du_donjon`) et l'ajoute à `Partie.FRUITS_DES_AUTRES_DONJONS`, pour que le château ne le donne pas.
- **Le coffre du Contremaître** (mine de Brumefer) : le Fruit de Givre, la première fois.
- **Le coffre du Jardinier** (la Roncière) : le Fruit de Ronce, la première fois.
- **Le coffre du château** : à chaque victoire, en plus de l'or, un fruit pas encore trouvé en sort. Le premier est toujours celui de Braise (`Partie.PREMIER_FRUIT`), les suivants sont tirés au hasard. Quand ses quatre fruits sont trouvés, il n'y a plus que l'or. `[G]` pour le manger.
- **La ville d'accueil** : un fruit sorti du coffre compte comme trouvé, même pas mangé. Il attend sur son autel ; l'autel d'un fruit pas trouvé, ou de celui que le héros porte, est vide.
- La liste est dans `Partie.fruits_trouves`. Elle est dans la sauvegarde.
- **Tester** : `scenes/outils/essai_fruits/` vérifie tout (cinq parties, voir le haut du script) ; `scenes/outils/essai_salle_test/` (F6) ouvre la salle de test pour essayer tous les fruits à la main ; `scenes/outils/film_fruits/` filme.

### Pour aller plus loin

- **Ajouter un fruit** : une fiche dans `FRUITS` (`pouvoirs_heros.gd`), un script dans `scenes/heros/pouvoirs/` (copier un des six), une ligne dans `SCRIPTS`, un modèle dans `fruits.py`, sa place dans `AutelsDesFruits.ORDRE`, ses icônes dans `assets/textures/pouvoirs/`.
- **Une suite à un pouvoir** (la Percée, les Éclats, Empaler) : `Evenements.suite_du_pouvoir` ou `suite_de_la_competence` change le nom et l'image de la case, `("", "")` les remet.
- **Les coups des pouvoirs** passent tous par `pouvoirs.frapper(...)` : ils ne remplissent pas la jauge et ne réveillent pas les passifs (pas d'écho d'écho).
- **La maîtrise** : la compétence se débloque après `VICTOIRES_POUR_LA_COMPETENCE` ennemis vaincus avec le fruit, l'ultime après un boss. Pour tester, `MODE_TEST_TOUT_DEBLOQUE = true` débloque tout.
- **Ce que les ennemis savent subir** (dans `ennemi.gd`) : `ralentir`, `saigner`, `faire_chanceler`, `geler` et `degeler`, `retenir` et `liberer`, `tomber_dans_un_portail`. `est_lourde()` dit si c'est une grosse bête (Colosse, mannequin) qu'on n'immobilise pas et qui ne tombe pas.
- Les effets : `scenes/effets/faille/` (faille au sol), `ronce_vivante/` (tout le bois de la Ronce, voir plus bas), `fantome/` (le double doré), `feu/` (tout le feu de la Braise), `givre/` (toute la glace du Givre), `armes_de_lumiere/` (boucliers et épées du Serment), `onde_au_sol/` (anneau de lumière au sol).
- **Le bois de la Ronce** pousse pour de vrai. `assets/modeles/effets/sources/ronce_vivante.py` fabrique `ronce_vivante.glb` (branche, racines qui enlacent, pieux, arbres, couronne de racines) ; chaque point y connaît son moment de sortie (`UV2`) et le centre de sa branche (`CUSTOM0`). `BoisVivant.planter(...)` pose un morceau, puis `jaillir`, `boire` et `secher` règlent les trois nombres du shader (`pousse`, `seve`, `fletri`). Leurs `instance_index` doivent rester les mêmes dans le shader du bois et dans celui des feuilles.

## 14. Les effets de portail et d'impact

Le jeu garde un rendu 3D normal (les matières des modèles `.glb` telles qu'elles sortent de Blender). Un essai de style dessin animé (aplats et contours noirs) a été retiré le 19 décembre 2026 : Mustapha préfère la 3D normale.

- **Le portail** (`scenes/effets/portail/`) : une déchirure verticale dans l'air (`portail.gdshader`) : fente en amande aux bords dentelés, tunnel sombre qui aspire vers une lumière pâle, bord brûlant, halo, fissures lumineuses autour, air qui ondule. Plus des éclats qui montent (`Eclats`) et une lueur qui vacille au sol. La fente se tourne toujours vers la caméra. `ouvrir()` l'ouvre vite. `surgir()` fait la grande entrée, en 2,6 s : l'air se fêle d'abord (des fissures de lumière gagnent autour du centre, shader `fissures`), un trait de lumière, un éclair, des éclats d'air brisé qui sautent puis sont ravalés (`EclatsDeVerre`), la fente qui s'écarte avec un rebond, une onde au sol, une bulle d'air qui tord le décor (`Souffle`, `souffle.gdshader`), une lueur qui éclaire fort le décor puis retombe en vacillant, et des arcs de lumière qui claquent sur le bord (shader `arcs`). `aspirer(force)` fait filer de la poussière lumineuse vers l'intérieur (`Aspiration`). En plein jour, on monte `force_lumiere` (5 ou 6) dans l'inspecteur. Bleu `#5fc8ff` pour les voyages, violet `#9b4dff` pour le Néant.
- **L'impact** (`scenes/effets/impact/`) : des étincelles en traits, plus un éclat en étoile avec un anneau (`eclat.gdshader`). Plus le coup envoie d'étincelles, plus l'éclat est gros.

## 15. La ville d'accueil et le premier voyage

### La zone `ville_accueil`

`scenes/zones/ville_accueil/` : un bourg fortifié en fin d'après-midi, doré et rassurant (le contraire du château en ruine). Le nord est du côté −Z. Refait en entier le 22 décembre 2026, au niveau de Brumefer.

| Lieu | Où (Godot) | |
| --- | --- | --- |
| La porte et `DepartHeros` | (0, 0, 25), tourné vers la place | Un châtelet entre deux tours rondes, herse levée, bannières |
| L'auberge et la boulangerie | (−6,4, 0, 23,7) et (6,2, 0, 23,4) | De chaque côté de la grand-rue ; balcon d'un côté, étal à pains de l'autre |
| La fontaine et le marché | (−8, 0, 16) et (5,6, 0, 15) | Deux vasques, quatre becs ; l'étal de la marchande |
| La place des portails | (0, 0, 0) | Cercle de dalles gravées, huit pierres levées, une arche vide au milieu |
| Les autels des fruits | (15,5, 0, 14) | Un cercle de dalles fermé par un muret fleuri et deux pierres levées |
| L'armurier (`Armurier`) | (−17,5, 0, 1) | Étal sous toile rouge, râteliers, boucliers, enclume, forge à braise |
| L'écurie (`Ecurie`) | (24, 0, −4) | Quatre stalles et trois chevaux, fenil, abreuvoir, enclos et poules, selles |
| Le moulin | (19, 0, −20) | Une roue qui tourne sous une chute d'eau (`moulin_vivant.gd`) |
| La ville haute | au nord de z = −25, à 3 m de haut | Le grand escalier, le beffroi (0, 3, −41), la vieille halle, le grand chêne et son banc |

Tout le décor vient d'un seul fichier fabriqué par Blender, `assets/modeles/decor/ville_accueil/ville_accueil.glb` (et `objets_ville.glb` pour ce qu'on peut pousser). Cinq scripts, dans `assets/modeles/scripts_blender/`, à lancer par le premier :

| Script | Rôle |
| --- | --- |
| `ville_accueil.py` | Le plan : quelle maison va où, les rues, les pavés posés un par un, le sol, les herbes, le paysage jusqu'aux montagnes, l'exportation |
| `village_maisons.py` | Les maisons : colombages, toits, lucarnes, tourelles, étals |
| `village_metiers.py` | L'armurier, l'écurie, la fontaine, le marché, le puits, les petits objets |
| `village_monuments.py` | Les remparts, la porte, la terrasse, le beffroi, le moulin, la halle, la place et l'arche, les autels, les bancs |
| `village_outils.py` | La boîte à outils : elle reprend celle de Brumefer (`brumefer.py`), sans la neige, et ajoute les tuiles, le lierre, l'herbe, le foin, les tissus |

Le script fabrique aussi les murs invisibles : un objet nommé `Collisions-colonly`. Godot lit ce suffixe `-colonly` et en fait un corps solide sans rien dessiner. Si on déplace une maison dans le script, sa collision suit toute seule. Le sol du bas est une grande boîte dans la scène (`Sol`). La pente de l'escalier arrive 3 cm au-dessus de la terrasse, sur un petit palier : pile à la même hauteur, le héros butait contre l'arête. **Après avoir refait le décor**, relancer `scenes/outils/controle_decor` avec `--zone=ville --generer` : il refait `decor_solide.tscn` (les boîtes des petites choses) et vérifie les chemins des habitants.

`finir()` découpe le décor en carreaux de 24 m : `Batiments_i_j`, `Details_i_j` (les petites pièces), `Paves_i_j`, `Feuillage_i_j` (lierre), `Herbes_i_j`, plus `Lointain_1` à `_3`, `Lointain_Chateau`, `Sol`, `Tissus`, `RoueDuMoulin` et l'eau (`EauBassin`, `EauVasque`, `EauVasqueHaute`, `EauCanal`, `EauGoulotte`). Godot ne dessine ainsi que ce que la caméra voit. Le script pose aussi des **marqueurs** (des points vides, des `Node3D` dans Godot) : `Cheminee_xx`, `ForgeCheminee`, `ForgeFeu`, `Enclume`, `Forgeron`, `MarchandArmurier`, `MarchandMarche`, `Stalle_0` à `Stalle_3`, `Palefrenier`, `Poulailler`, `Fontaine`, `FontaineBec_0` à `_3`, `FontaineSommet`, `Cloche`, `AxeDeLaRoue`, `ChuteDuMoulin`, `LanterneA_xx`, et un par arbre : `Arbre_xx` dans la ville, `ArbreLointain_xx` hors des murs (leur échelle = la taille de l'arbre, leur rotation le tourne). Un marqueur regarde « devant » par son +Z.

**Les couleurs des sommets** disent des choses aux shaders. Partout : rouge = à l'abri (pas de mousse sous un toit), vert = la teinte propre à chaque pièce (chaque pierre, chaque tuile a la sienne). Sur le sol : rouge pavé, vert herbe, bleu humide. Dans les tissus et les plantes : rouge = combien ça bouge au vent.

`ville_accueil.gd` s'occupe du temps qu'il fait : le beau temps est réglé dans la scène (`Soleil`, `Environnement`, et le ciel `ciel_ville.gdshader`), la tempête dans ses constantes. Quand elle se lève, les nuages se ferment et tout le village allume ses fenêtres et ses lanternes (`MatieresVille.eclairer_les_fenetres`). La musique est celle de la cour (`MUSIQUES` dans `sons.gd`).

### La ville vivante

Tout ce qui bouge est sous le nœud `VieDeLaVille` de `ville_accueil.tscn` :

| Fichier | Rôle |
| --- | --- |
| `vie_de_la_ville.gd` | Habille le décor, allume la fumée d'une cheminée sur deux et de la forge, pose les chevaux (`ROBES_DES_STALLES`, `BALZANES_DES_STALLES`, `LISTES_DES_STALLES`) et les poules, plante les arbres aux marqueurs `Arbre_xx` (la forêt `ArbreLointain_xx` en un seul `MultiMesh`), fait tomber leurs feuilles, sonne la cloche du beffroi. `calmer_tout()` arrête la vie quand la tempête se lève. |
| `matieres_ville.gd` | Remplace chaque matière unie de Blender par une vraie, d'après son NOM (tableau `FICHES` : début du nom, photo, réglages). La pierre et l'enduit se posent par le monde, sans UV ; le bois et les tuiles suivent les UV. Range aussi les morceaux : les petites pièces et l'herbe ne font pas d'ombre et s'effacent au-delà de 48 m et 42 m. `habiller_un_objet` fait la même chose pour ce qu'on pousse. |
| `matiere_ville.gdshader`, `sol_ville.gdshader`, `paysage_ville.gdshader` | La matière des bâtiments (teinte de chaque pièce, saleté au pied des murs, coulures de pluie, mousse), le sol (terre, sable entre les pavés, herbe), le pays autour (prés, bois, roche, neige). |
| `ciel_ville.gdshader` | Le ciel doré et ses nuages, éclairés par le soleil de la scène. Il ne bouge pas, exprès : un ciel qui change à chaque image coûte cher. |
| `moulin_vivant.gd` + `cascade.gdshader` | Nœud `Moulin` : la roue qui tourne, la chute d'eau, l'écume, le bruit. |
| `fontaine_vivante.gd` + `eau.gdshader` | Nœud `Fontaine` : l'eau qui bouge et reflète, des ronds là où l'eau tombe, le bouillon, le rideau de la vasque, les quatre jets, les éclaboussures, le bruit de l'eau. Les mesures en haut du script sont celles de `fontaine()` dans Blender. |
| `habitant.gd` | Un habitant (modèles de `assets/modeles/villageois/`, sur le squelette des packs Quaternius ; ce qu'il porte est dans la maille « Objet », cachée pour le forgeron qui frappe avec son propre marteau). Trois façons de vivre : `PROMENADE` (suit un chemin), `SUR_PLACE` (marchand), `FORGE` (frappe l'enclume, voir `geste_du_marteau.gd`). Pas de corps solide : il ne gêne pas le héros et ne prend pas les coups ; il s'arrête quand le héros est devant lui. |
| `geste_du_marteau.gd` | Le geste du forgeron, calculé sur les os (aucun geste des packs ne frappe une enclume) : un angle de manche mène tout (lever au-dessus de l'épaule, abattre de plus en plus vite, choc, rebond), deux `TwoBoneIK3D` placent les mains, `TenueDuMarteau` tourne la main droite et ferme les doigts. Le signal `marteau_touche` part à l'image où la tête touche la pièce rouge : étincelles et son. Le forgeron se place lui-même devant l'enclume (`place_devant`). Entre deux séries, le marteau repose sur l'enclume. |
| `cheval.gd`, `poule.gd`, `pigeons.gd`, `oiseaux_du_ciel.gd` | Les animaux (`assets/modeles/animaux/`, faits par `scripts_blender/animaux.py`), animés par script : on tourne leurs morceaux (`Encolure`, `Tete`, `Queue`, `AileGauche`...). Ils regardent leur +Z (comme dans Blender, l'avant est -Y). Les poules et les pigeons au sol suivent la carte des chemins des habitants (`chemin_d_animal.gd`) ; en vol, les pigeons passent par un passage libre et ne s'éloignent qu'au-dessus des toits (`HAUTEUR_DES_TOITS`). Les pigeons s'envolent quand le héros approche et reviennent quand il est loin ; leurs ailes ont deux morceaux, le bras (`AileGauche`) et la main (`AileGauche/MainGauche`) : la main se replie vers l'arrière quand l'aile remonte et traîne derrière le bras. |
| `robe_cheval.gdshader`, `crins.gdshader` | La robe des chevaux, peinte par le calcul d'après la position dans chaque morceau (pas d'UV) : bai, alezan, gris pommelé ou noir (`Cheval.ROBES`), dessous et bas des jambes plus sombres, balzanes et liste propres à chaque cheval, bout du nez en fondu. Les crins (crinière, toupet, queue) sont des dizaines de cartes fines à trous (`crins.png`), teintes par cheval. |
| `feuillage.gdshader` | Les feuilles des arbres (`assets/modeles/decor/arbres/`, faits par `scripts_blender/arbres.py` : tronc à contreforts avec écorce, branches maîtresses et secondaires, masses de feuillage en cartes `feuilles.png`). La couleur des sommets règle le vent : la couronne se balance, chaque carte frémit. Une carte vue par la tranche s'efface. |
| `tissu_au_vent.gdshader`, `fumee.gdshader` | Le vent dans les tissus ; la fumée en bouffées douces. |
| `Ambiance` (nœuds de la scène) | La foule et les oiseaux (partout, très bas), le feu de la forge (en 3D). Les autres bruits partent avec `Sons.jouer(nom, position)`. |

**Ajouter un habitant :** dans `VieDeLaVille/Habitants`, dupliquer un nœud (par exemple `PaysanGrandRue`), choisir son `modele`, sa façon de vivre, son chemin et son `depart` (0 à 1 sur le chemin), sa `vitesse` et sa `taille`. Pour un marchand : `SUR_PLACE`, le poser à sa place et le tourner vers ses clients (il regarde −Z).

**Ajouter un chemin :** dans `VieDeLaVille/Chemins`, ajouter un `Path3D` et poser ses points au sol, en évitant les murs, les bancs, les lampadaires. L'habitant fait l'aller-retour et peut s'arrêter à chaque point du milieu. Les chemins actuels : `GrandRue`, `FontaineMarche`, `Ecurie`, `Nord`.

**Les textures** sont dans `assets/textures/ville/` : albédo, relief (normal) et rugosité pour pierre, enduit, bois, bois_planche, tuile, ardoise, pave, terre, herbe, tissu, fer, ecorce, plus `eau_normal.png`, et trois images à transparence : `feuilles.png` (quatre rameaux), `herbes.png` (deux touffes, deux bouquets) et `crins.png`. Elles sont fabriquées par `fabriquer_textures.py` (commande en tête du fichier), rien n'est téléchargé (`LICENCE.txt`). **Les sons** de la ville (`eau_fontaine_boucle`, `foule_boucle`, `oiseaux_boucle`, `forge_feu_boucle`, `marteau_enclume`, `cheval_*`, `poule`, `pigeons_envol`, `pigeon_roucoule`, `cloche_lointaine`) sont fabriqués par `fabriquer_les_sons_de_la_vie_en_ville()` dans `fabriquer_sons.py`.

**Performances** (mesurées le 20 décembre 2026, 1920 × 1080, RTX 5070 portable, quatre vues : porte, place, fontaine, vue haute) :

| | Avant | Après |
| --- | --- | --- |
| Triangles du décor (Blender) | 520 000 | 542 000 (un seul objet → 58 morceaux) |
| Triangles dessinés par image (ombres comprises) | 2,7 à 2,8 millions | 0,74 à 1,55 million |
| Appels de dessin par image | 340 à 460 | 1 000 à 2 100 |
| Images par seconde (moyenne) | 151 | 139, avec 12 habitants, 3 chevaux, 6 poules, 9 pigeons, 7 hirondelles, l'eau, la fumée et les matières texturées |

Après les retouches (chevaux, pigeons, arbres, forgeron), mesuré le même jour sur la même machine, mêmes quatre vues, trois mesures chacune :

| | Avant les retouches | Après |
| --- | --- | --- |
| Images par seconde (moyenne des quatre vues) | 124 à 126 | 122 à 124 (−2 %) |
| Triangles dessinés par image (vue haute) | 1,30 million | 1,27 million |
| Triangles du décor (Blender) | 542 000 | 468 000 (les boules de feuillage sont parties ; un arbre de la ville fait 1 800 à 2 300 triangles, un arbre de la forêt 500) |

Le nouveau village (22 décembre 2026), compté sans carte graphique : 935 000 triangles dans le décor (Brumefer est du même ordre), 1 300 à 2 100 appels de dessin et 2,4 à 3,7 millions de triangles par image, ombres et habitants compris. **Les images par seconde ne sont pas encore mesurées** : le faire sur le PC avec `images_brumefer`, option `--mesure`.

Ce qui coûte le plus maintenant : les appels de dessin (un par matière et par carreau) et les matières triplanaires. Si on manque d'images : agrandir `CARREAU` (dans `brumefer.py`, le village s'en sert aussi), réduire `DISTANCE_DETAILS`, ou fusionner des matières proches (les teintes de pierre, par exemple).

**Les images du village** : `scenes/outils/images_village` (option `--tempete` pour le voir quand le portail surgit).

### La séquence « le portail surgit »

`sequence_portail.gd` (nœud `SequencePortail`, posé au pied de l'arche). Elle part quand le héros entre sur la place (`Declencheur`), ou au bout de `DELAI_DECLENCHEMENT_AUTO` secondes en ville (0 = jamais). Elle dure environ 7 s et s'écrit comme une recette dans `declencher()` :

1. Le vent se lève (`Vent`, `Poussiere`), la musique se coupe, la terre gronde et tremble ; la séquence annonce `tempete_levee` et la zone assombrit et refroidit le ciel.
2. `Portail.surgir()` : l'air se fêle au-dessus de la place, le portail bleu jaillit dans l'arche.
3. Il aspire (`Portail.aspirer`, et l'aimant `Portail/Aimant` qui tire feuilles et poussière) : les petits objets posés autour de la place s'envolent dans la fente. Le héros perd le contrôle (`Heros.commencer_cinematique`), glisse en résistant (`resister`), est soulevé et tournoie (`etre_emporte`, `tourner_le_corps`) ; la caméra recule et tremble.
4. `VoilePortail` (`voile_portail.gd`) : un éclair blanc-bleu, le changement de zone, puis le héros tombe d'un petit portail qui se referme et atterrit dans un peu de poussière. Ce nœud est accroché à la racine du jeu, pas à la zone : il survit au changement de zone, puis s'efface.

**Le héros en cinématique.** Pendant `est_en_cinematique`, `heros.gd` ne lit plus les commandes et ne tombe plus : c'est la cinématique qui le déplace. `finir_cinematique()` lui rend la main. On peut s'en servir pour d'autres scènes (un boss qui attrape le héros, un piège).

**Les sons** de la séquence (`vent`, `grondement`, `fissure`, `aspiration`) sont fabriqués par `fabriquer_sons.py` (fonction `fabriquer_les_sons_de_la_ville`).

**La ville est la zone de départ** (`Partie.ZONE_DE_DEPART`). La séquence ne se joue qu'une fois par partie : elle met `Partie.portail_de_la_ville_a_surgi` à vrai. Elle mène au château (`ZONE_D_ARRIVEE`). Quand on revient du château, pas de tempête : `_laisser_un_portail_calme()` pose dans l'arche un `PortailZone` bleu (« Château abandonné ») vers le château, pour repartir quand on veut.

## 16. Le château abandonné et l'entrée du boss

### Le déroulé

`scenes/zones/chateau/` : on arrive au crépuscule au pied du château, on passe le pont-levis et la porte, puis on nettoie quatre salles avant la salle du trône. Ambiance : crépuscule froid, pierre grise, ombres bleutées, feux orange ; la seule couleur vive est le violet du Néant (`#9b4dff`).

| Lieu (Godot, l'avant est −Z) | Où | Combat |
| --- | --- | --- |
| L'approche, le gouffre, le pont-levis | z 90 → 4 | `DepartHeros` en (0, 0, 40) |
| La porte fortifiée | z 4 → 0 | |
| La cour intérieure envahie (lierre, arbre mort, puits) | z 0 → −31, sol à 0 | Salle 1 |
| Le grand hall, ses balcons, l'escalier monumental | z −31 → −66, sol à 0, palier à 6,4 | Salle 2 |
| La galerie à l'étage (armures, fenêtres, rayons de lune) | z −66 → −95, sol à 6,4 | Salle 3 |
| La tour et son escalier en colimaçon | autour de (0, z −100), de 6,4 à −3 | |
| La crypte (sarcophages, crânes, premiers cristaux) | z −105 → −129, sol à −3 | Salle 4 |
| L'escalier qui remonte, l'antichambre, la grande porte | z −129 → −142 | |
| La salle du trône (colonnes, rosace, braseros, trône) | z −142 → −187 | Le boss |

### Les fichiers

| Fichier | Rôle |
| --- | --- |
| `assets/modeles/scripts_blender/chateau.py` | Fabrique tout le décor dans Blender avec un **kit** de pièces : `mur` (avec ouvertures en arc et fenêtres), `colonne`, `pilier`, `escalier_droit`, la tour en colimaçon (`la_tour`), `balustrade`, `battant` de porte, `herse`, `creneaux_sur`, `tour_ronde`, et les objets (torches, braseros, lustres, bannières, armures, sarcophages, cristaux, lierre, toiles...). La commande est en haut du fichier. |
| `assets/modeles/decor/chateau/chateau.glb` | Ce qui en sort : un objet `Decor_<Lieu>` par lieu, `Collisions-colonly` (sols, murs, rampes), les battants `PorteTroneG/D`, et des **repères vides** (`Torche_01`, `Brasero_03`, `Lustre_02`, `Bougies_01`, `Rayon_04`, `Cristal_05`, `Trone`, `Faille`, `BossSol`). |
| `assets/textures/chateau/` | Les textures Poly Haven (CC0, voir `LICENCE.txt`) : couleur, relief, rugosité. |
| `scenes/zones/chateau/chateau_matieres.gd` | `ChateauMatieres` : remplace les matières de Blender, par leur **nom** (`PierreMur`, `Dalles`, `Bois`...), par les vraies textures, posées en triplanaire à leur taille réelle (pas besoin de déplier les modèles). |
| `scenes/zones/chateau/chateau.gd` / `.tscn` | La zone : allume les feux sur les repères, pose les rayons de lune et la poussière, fabrique les salles (tableau `SALLES`), calcule le navmesh, ouvre le portail du retour après le boss. Le ciel, la lune, le brouillard volumétrique et les nappes de brume (`FogVolume`) sont dans la scène. |
| `scenes/zones/chateau/salle_chateau.gd` | `SalleChateau` : une salle à nettoyer. Le héros passe le seuil, les **herses** tombent, deux portails font sortir les créatures, les herses remontent à la fin et le héros récupère 15 % de ses PV. |
| `scenes/zones/chateau/entree_du_boss.gd` | `EntreeDuBoss` : la cinématique de la salle du trône (voir plus bas). |
| `scenes/effets/flamme/flamme.gd` | `Flamme` : un feu (torche, brasero, bougies, lustre) avec ses braises et une lumière qui vacille. `eteindre(duree)` et `rallumer(couleur, duree)`. |
| `ui/cinematique/cinematique.gd` | `Cinematique` : les bandes noires, le sous-titre, le grand carton du nom, l'éclair de couleur. |

**Ajouter une salle de combat :** une ligne dans `SALLES` (`chateau.gd`) : son nom, le seuil, les herses (centre au sol, largeur, hauteur), les deux portails, les créatures.

**Ajouter des feux :** dans `chateau.py`, `torche_murale(...)`, `brasero(...)`, `lustre(...)`, `bougies(...)`. Le repère vide part avec le fichier, et `chateau.gd` allume le feu tout seul. Seuls quelques braseros font des ombres (`FEUX_AVEC_OMBRES`, et ceux de la salle du trône) : c'est coûteux.

**Les objets solides :** les gravats, les rochers, les chaises et le lustre tombé reçoivent des boîtes invisibles (`decor_solide.tscn`, comme en ville), ajoutées avant le calcul du navmesh. Ce qui fait moins de 35 cm a une boîte que seule la carte des chemins voit. Si le décor change, relancer `controle_decor` avec `-- --zone=chateau --generer`, puis `controle_passages` (aucune porte, arrivée ou caméra bouchée, un chemin partout). L'outil regarde tous les étages (tableau `NIVEAUX`). Les couvercles des tombeaux et la grande porte n'ont pas de boîte : ils bougent. Les créatures suivent cette carte (`Creature._direction_vers`) : elle flotte 0,5 m au-dessus du sol, et `agent_max_climb` reste à 0,25, sinon leur chemin passe par-dessus les objets bas et elles s'y coincent.

**Le navmesh** se calcule au chargement à partir de `Collisions-colonly` et de ces boîtes. Les escaliers ont une **rampe invisible** (`rampe_solide`) : c'est elle qu'on monte, les marches qu'on voit sont posées dessus. Le colimaçon est une hélice (`_helice_solide`). Le navmesh est découpé en bandes (« monotone », `sample_partition_type = 1` dans `chateau.tscn`) : avec le découpage par défaut, les étages qui se superposent (le palier de la tour au-dessus de la rampe) disparaissaient de la carte. Le chemin passe maintenant partout, de l'approche au trône.

**Chiffres :** environ 110 000 triangles pour tout le château ; entre 130 et 230 images par seconde en 1280 × 720 sur la machine de développement (RTX 5070 portable).

### L'entrée du boss

Quand le héros entre dans la salle du trône (`SEUIL_DU_TRONE`), `EntreeDuBoss.lancer()` prend la main pendant environ 15 secondes. Une caméra de cinéma remplace celle du héros, l'interface est cachée, et la scène se déroule comme une recette (`_jouer_la_recette`) :

1. **Les portes** claquent derrière le héros (les battants `PorteTroneG/D` tournent ; une collision ferme la porte).
2. **L'allée** : les torches s'éteignent une à une, de la porte vers le trône, puis les braseros ; la lumière ambiante baisse.
3. **Le trône** vide ; une faille violette (`Portail.surgir()`) s'ouvre au-dessus (`Faille`).
4. **La descente** : le Chevalier du Néant descend lentement jusqu'à `BossSol`, cape au vent.
5. **L'épée** : il la plante ; une onde de choc (`OndeAuSol`) court sur les dalles et rallume les braseros en violet, du plus proche au plus loin.
6. **La phrase**, en gros plan : « Chaque flamme ici m'appartient. Même la tienne. » (sous-titre ; voix `assets/sons/voix/boss_entree.mp3` si le fichier existe).
7. **Le nom** en grand (« LE CHEVALIER DU NÉANT », « Seigneur du château abandonné ») ; les bandes sortent, la musique du boss démarre, le combat commence (`Boss.commencer_le_combat()`).

Les plans de caméra sont dans `PLANS` : un départ, une arrivée, un regard (`null` = la caméra suit le boss). Dès la deuxième fois (`Partie.cinematique_du_boss_vue`), on peut passer la scène avec Espace ou Échap.

Quand on recommence après être tombé contre lui, `lancer(heros, chateau, true)` saute la scène : tout est déjà en place, son nom s'affiche, et le combat part en moins de 2 secondes.

`boss.gd` a trois fonctions pour les cinématiques : `attendre_en_coulisse()` (intouchable, immobile), `jouer_un_geste(nom, duree)`, `commencer_le_combat()`.

**La musique du boss :** `Sons.MUSIQUES_DE_BOSS` donne à chaque boss sa musique (`boss_chevalier`), jouée si le fichier `assets/musique/boss_chevalier.ogg` (ou `.mp3`) existe ; sinon, c'est la musique de combat. Les sons de la scène (`porte_claque`, `torche_eteinte`, `onde_neant`, `feu_violet`, `herse`) sont fabriqués par `fabriquer_sons.py` (fonction `fabriquer_les_sons_du_chateau`).

## 17. L'or, les potions et les marchands

### L'or

Chaque créature a un réglage `or_lache` dans sa scène (`creature.gd`), repris du cahier des charges V33 : Rôdeur et Ombre 3, Mage 5, Colosse 12, le Chevalier du Néant 150. Une élite en lâche trois fois plus. Quand une créature meurt, `Partie` (qui écoute déjà `ennemi_tue` pour l'XP) ajoute l'or et annonce :

| Signal (`Evenements`) | Qui écoute |
| --- | --- |
| `or_change(total, gain)` | `ui/bourse/` : la bourse en haut à droite (pièce, total, gain qui s'efface) |
| `or_lache(quantite, position)` | `RetoursCombat` : « +3 or » doré au-dessus de la créature |
| `fatigue_bouclier_changee(fatigue, est_leve, est_ouvert)` | la ligne sous la vie (`LigneBouclier`) |
| `potions_changees(nombre, maximum)` | la bourse (fiole, « 1 / 3 [C] ») |

Tout est dans `Partie` : `or_`, `potions`, `palier_epee`, et les fonctions `gagner_or`, `depenser`, `renforcer_l_epee`, `acheter_une_potion`, `boire_une_potion`. Pour l'arc : `possede_l_arc`, `fleches`, `acheter_l_arc`, `utiliser_une_fleche`, `ramasser_une_fleche`, `remplir_le_carquois` (tout seul en arrivant en ville). Les prix sont ses constantes (on commence avec 60 pièces et une potion). Tout est gardé d'une partie à l'autre (section 20).

La potion (touche C) rend 40 % des PV max ; on en porte 3 au plus (une vieille sauvegarde qui en a plus est remboursée, voir `Sauvegarde`). L'épée se renforce en 5 paliers de +15 % de dégâts (`combat_heros.gd` multiplie les dégâts de l'arme `Epee` par `Partie.bonus_de_l_epee()`).

### Les marchands

`scenes/objets/marchand/marchand.gd` (`Marchand`, un `Area3D`) se pose comme enfant d'un habitant de la ville. Quand le héros s'approche (4,2 m), « [G] Parler à l'armurier » apparaît au-dessus de lui ; la touche `interagir` ouvre :

- pour l'**armurier** : la boutique, `ui/boutique/boutique.gd` (`Boutique`). Elle met le jeu en pause et se pilote à la souris, au clavier ou à la manette. Elle vend les paliers de l'épée, l'arc (120 or, avec 20 flèches) et les potions ; les autres armes y sont grisées (« Bientôt ») en attendant leurs gestes ;
- pour le **palefrenier** : une bulle avec sa `replique` (« Les chevaux ne sont pas encore prêts... ») ; la monture sera une étape à part.

L'habitant joue son geste « parler » (`Idle_Talking`) pendant qu'il répond. Les petites images de l'interface (pièce, fiole, épée) sont dessinées par le calcul : `ui/bourse/icone.gd`. Les sons (`achat`, `forge_epee`, `refus`, `potion`, `bonjour_marchand`) viennent de `fabriquer_sons.py` (`fabriquer_les_sons_des_marchands`).

## 18. Les sons

`autoload/sons.gd` (`Sons`) joue tout ce qu'on entend. Les vrais bruitages viennent d'ElevenLabs (`assets/sons/elevenlabs/`, voir son LISEZMOI) ; les anciens, fabriqués par le calcul (`assets/sons/`), ne servent plus que pour un son qui n'a pas encore de version ElevenLabs.

| Règle | Où |
| --- | --- |
| **Variantes** : `epee_1`…`epee_4`, tirées au hasard, jamais la même deux fois de suite, hauteur ± 4 %, volume ± 1,5 dB | `Sons.jouer` |
| **Matières** : `impact_armure` sur un garde maudit ou le boss, `impact` sur les créatures, `impact_lourd` pour les gros coups ; `pas` sur la pierre, `pas_paves` en ville | `Sons._on_coup_porte`, `Sons.jouer` |
| **Écho du lieu** : bus « Effets » avec une réverbération réglée selon l'endroit (`LIEUX` : dehors, cour, grande salle, crypte) | `Sons._lieu_du_heros` |
| **Distance** : sons du monde en 3D, atténuation inverse, aigus étouffés au loin, 40 m au plus | `Sons.creer_un_son_3d` |
| **Ambiances** en boucle, sans écho (bus « Ambiances »), en fondu de 1,5 s : vent des ruines, crypte (`AMBIANCES`) ; le crépitement des feux (`flamme.gd`) ; la foule, les oiseaux, la forge et la fontaine de la ville (dans sa scène) ; le bourdon des portails (`portail.tscn`) | |
| **Chargement** : musiques, boucles et voix du boss sont lues au lancement (ou à l'entrée du château), jamais au moment de jouer : sinon l'image se fige | `Sons._charger_les_musiques`, `entree_du_boss.gd` |
| **Mixage** : la musique (bus « Musique ») baisse de 4 dB pendant 0,3 s sur les gros chocs ; un limiteur à −1 dB sur le bus principal ; la musique d'un boss est 5 dB plus forte | `Sons._baisser_la_musique` |
| **Musiques de Brumefer et de la mine** : ville éteinte ou rallumée (`Brumefer.musique()`), mine, combat de salle (`MUSIQUES_DE_SALLE`), Contremaître. Une entrée jouée une fois, puis la reprise à `loop_offset`. La mine a l'écho et l'ambiance de la crypte. Contrôle : `scenes/outils/controle_musique/` | `Sons._on_zone_changee`, `Sons.combat_de_salle` |
| **L'arc** : `arc_sortir`, `arc_bander`, `arc_tir`, puis la flèche selon ce qu'elle touche (`fleche_chair`, `fleche_armure`, `fleche_bois`, `fleche_pierre`) et `fleche_ramasser` | `arc_heros.gd`, `fleche.gd` |
| **Le boss** : ses pas lourds et sa lame qui racle, calés sur ses gestes | `scenes/zones/chateau/bruits_du_boss.gd` |

Ce qui reste à brancher quand l'étape 2 (la course des ennemis) sera fusionnée : `assets/sons/A_BRANCHER_APRES_ETAPE2.md`.

## 19. Brumefer, la ville minière

La zone `scenes/zones/brumefer/` : trois terrasses (0, 5 et 10 m) reliées par
deux escaliers, de l'arrivée jusqu'au portail de la mine.

- **Le décor** vient de `assets/modeles/scripts_blender/brumefer.py`, qui écrit
  `assets/modeles/decor/brumefer/brumefer.glb`. Pour changer un bâtiment, on
  change le script et on le relance : on ne retouche pas le `.glb` à la main.
  `chercher_les_trous.py`, à côté, marche partout où le héros peut aller dans un
  décor et donne les endroits où l'on verrait le vide sous ses pieds : à lancer
  après chaque changement de décor.
- **Les matières** : `matieres_brumefer.gd` habille chaque morceau d'après le
  nom de sa matière, avec les textures du château et de la ville (CC0, déjà
  dans le projet). La neige, les vitres et les montagnes sont calculées.
- **L'ambiance** : `ambiance_brumefer.gd` pose lanternes, braseros, fumées,
  feu de forge et neige qui tombe sur les repères vides du `.glb`.
- **Les deux visages** : la variable `etat` de `Brumefer`, réglable dans
  l'inspecteur. `eteinte` (par défaut) : forge froide, la moitié des fenêtres
  noires, peu de monde. `rallumee` : la forge brûle et la ville revit. Elle se
  rallume quand « Mine » est dans `Partie.donjons_liberes`, donc quand un boss
  meurt dans la mine (il n'y en a pas encore).
- **Les habitants** sont rangés dans `Habitants/Toujours`, `SiEteinte` et
  `SiRallumee`. `MarchandBrumefer` est un `Marchand` avec son propre titre de
  boutique et une deuxième réplique pour la ville rallumée.
- **Les outils** : `scenes/outils/essai_brumefer` (y jouer directement),
  `controle_brumefer` (le vrai héros fait les trajets et parle aux marchands)
  et `images_brumefer` (captures et mesure des FPS).

## 20. L'écran titre et la sauvegarde

### L'écran titre

`scenes/titre/` s'ouvre au lancement (`run/main_scene`) : **Continuer** (seulement s'il y a une partie lisible, avec son niveau et son or), **Nouvelle partie** (avec une confirmation si une partie existe) et **Quitter**. Il prépare la partie avec `Sauvegarde`, puis ouvre `principal.tscn`.

**La sauvegarde ne marche que si on passe par lui.** Lancer `principal.tscn` ou un outil de `scenes/outils/` directement ne lit et n'écrit rien : un essai ne peut pas abîmer la vraie partie. Dans l'éditeur, F5 lance l'écran titre ; F6 sur `principal.tscn` lance le jeu sans sauvegarde.

### La sauvegarde

`autoload/sauvegarde.gd` garde une seule partie, dans `user://sauvegarde.json`.

| Quoi | Où |
| --- | --- |
| Or, potions, épée, niveau, XP, points de compétence, fruits trouvés, donjons libérés, portail déjà surgi, cinématique du boss déjà vue (et l'arc, dès qu'il sera dans `Partie`) | `Partie`, liste `CHAMPS_DE_PARTIE` |
| PV max, force, fruit porté, victoires et boss vaincus par fruit | le héros, remis par `preparer_le_heros` |
| La dernière ville, où l'on reprend | `VILLES` |

- **Quand** : arrivée dans une ville, achat, fruit mangé en ville, mort d'un boss, salle de donjon nettoyée (`Evenements.donjon_avance`), ouverture d'un coffre (`Evenements.coffre_ouvert`), fermeture de la fenêtre en ville. Un petit « Partie sauvegardée » s'affiche (`ui/message_sauvegarde/`). Quitter en plein donjon fait reprendre dans la dernière ville. En retournant au donjon, on repart de la porte où l'on s'était arrêté (`etapes_des_donjons`).
- **L'or du donjon** : à la mort du boss, l'or mis de côté est compté dans le fichier, mais il reste de côté dans le jeu. Le coffre le donne donc une seule fois.
- **Un fichier abîmé** : on écrit un brouillon, puis on le renomme, et la sauvegarde d'avant reste à côté (`.copie`). Si le fichier est illisible, on lit la copie ; si les deux le sont, pas de « Continuer ». Chaque valeur lue est vérifiée (type, bornes, noms connus).
- **Sauver une valeur de plus** : ajouter son nom dans `CHAMPS_DE_PARTIE`, et ses bornes dans `_bornes` si c'est un nombre. Une ancienne sauvegarde qui ne l'a pas reçoit la valeur de départ.

### L'essai

`scenes/outils/essai_sauvegarde/` relance le jeu plusieurs fois, dans un autre fichier, et vérifie tout ce qui précède :

```
godot --headless --audio-driver Dummy --path . res://scenes/outils/essai_sauvegarde/essai_sauvegarde.tscn
```

## 21. La mine de Brumefer

La zone `scenes/zones/mine/` : cinq lieux l'un sous l'autre (entrée, puits,
galerie noire, grande veine, fonderie). La fonderie attend son boss : le repère
`BossSol` est au milieu du sol, rien ne s'y bat encore.

- **La fonderie** est une salle qui change pendant le combat. Ses quatre piliers
  (`PilierFonderie`, `mine.piliers()`) arrêtent la chaîne du boss et cassent si sa
  masse les touche : `est_touche_par(point)`, puis `casser(depuis)`, qui annonce
  `casse`. Les morceaux viennent de `pilier_casse.glb`, fait aussi par `mine.py`.
  Les deux coulées (`CouleeMetal`, `mine.coulees()`) débordent des murs avec
  `couler()` et se figent avec `refroidir()`. Le milieu de la salle reste sûr.

- **Le décor** vient de `assets/modeles/scripts_blender/mine.py`
  (`assets/modeles/decor/mine/mine.glb`). `matieres_mine.gd` l'habille avec les
  textures CC0 déjà dans le projet, `ambiance_mine.gd` n'allume que le lieu où
  l'on est et ses voisins. Lumière chaude pour les lanternes, violet réservé aux
  cristaux et aux maudits.
- **Les combats** : le tableau `SALLES` de `mine.gd`, lu par `SalleMine`. C'est
  une `SalleChateau` dont les créatures viennent par groupes, au fil de la
  descente, par des galeries situées devant le héros. Pour changer un combat,
  on ne touche qu'à ce tableau.
- **Les chutes** : la zone `Vide` ramène au bord le héros et les créatures (jamais
  à côté du héros). `rattrapage`, sur le pont, fait venir les groupes qu'un
  héros tombé d'un palier aurait sautés. Une salle ne peut pas rester bloquée.
- **Le Piocheur** (`scenes/ennemis/piocheur/`) : il prévient 0,9 s, frappe là où
  tombe le bec de sa pioche, et reste planté 1,5 s s'il rate (coups reçus
  × 1,5). Un coup paré ou bloqué n'est pas raté.
- **Le Porte-lanterne** (`scenes/ennemis/porte_lanterne/`) : il écoute le signal
  `blesse` des créatures de son cercle (5,5 m) et leur rend la moitié des PV
  perdus avant qu'on regarde si elles sont mortes. `ennemi.gd` n'en sait rien.
- **Leurs modèles** : refaits en décembre 2026 comme ceux des autres créatures, sur
  le même squelette. Ne pas relancer `mineurs.py` : il remettrait les anciens.
- **Les outils** : `scenes/outils/controle_mine/` contient `controle_mine` (un héros
  piloté fait les quatre combats), `controle_ennemis_mine` (les règles des deux
  créatures) et `mesure_mine` (images par seconde, comparées au château).
  `scenes/outils/images_mine/` prend les images du décor et des créatures.
  `scenes/outils/controle_fonderie/` vérifie les piliers et les coulées.
- **Le Contremaître** (`scenes/ennemis/contremaitre/`), son boss, est un `Boss`. Il
  reçoit les piliers et les coulées de sa salle par `prendre_la_salle`. À chaque
  image d'un coup, il regarde si la tête de sa masse rencontre un pilier : si oui
  le pilier casse, il perd un peu de vie et reste sonné. De loin il lance sa
  chaîne (`ChaineLancee` la dessine), qu'un pilier arrête.
- **Son combat** est dans `EntreeDuContremaitre` (posé par `Mine`) : la barrière
  qui tombe, la scène d'entrée, puis à sa mort le portail et le coffre.
  `lancer(heros, true)` le lance sans la scène.
  `scenes/outils/controle_contremaitre/` vérifie tout, de l'entrée au coffre.

## 22. Vertombre, la ville de la forêt

La ville des bûcherons, au pied du Grand Chêne et dans ses branches. Elle se
construit comme Brumefer (section 19) : un décor sorti de Blender, une scène
Godot pour ce qui vit et ce qui se joue. Son donjon est la
Roncière (section 23), derrière le portail de la clairière.

- **Les lieux** : la porte au sud, la rue entre les racines, le Grand Chêne au
  centre, des plateformes à 9 m reliées par des ponts, le ravin, puis la clairière
  et la Roncière au nord.
- **Les deux visages** : étouffée, c'est l'automne, les ronces ferment la rue, le
  pont de racines et le vieux quartier, il faut passer par les hauteurs. Délivrée
  (le donjon `Ronciere` est dans `Partie.donjons_liberes`), tout est vert et doré
  et on va tout droit.
- **Tomber dans le ravin** ne tue pas : on est remis au bord.

### Les fichiers

- **Le décor** : `assets/modeles/scripts_blender/vertombre.py` (le plan de la
  ville) et `vertombre_outils.py` (troncs, racines, ronces, ponts) fabriquent
  `assets/modeles/decor/vertombre/vertombre.glb`. Les objets dont le nom commence
  par `Etouffee_` ou `Delivree_` n'existent que dans ce visage : `vertombre.gd`
  retire les autres à l'entrée.
- **Les matières** : `matieres_vertombre.gd` les pose au chargement ; celles du
  village (pierre, bois, tuiles) sont reprises. Quatre shaders : écorce moussue,
  sol, feuilles qui bougent, feuilles qui tombent. Images et licences dans
  `assets/textures/vertombre/`.
- **L'ambiance** : `ambiance_vertombre.gd` continue celle de Brumefer. Toutes les
  couleurs des deux saisons sont dans sa table `SAISONS`.
- **Les habitants** : dans `vertombre.tscn`, rangés sous `Toujours`, `SiEtouffee`
  et `SiDelivree`.
- **Les marchands** : `marchand_brumefer.gd` demande maintenant `est_sauvee()` à
  sa ville. Toute ville qui a cette fonction peut le réutiliser.
- **Les musiques** : `vertombre_etouffee` et `vertombre_delivree`.

### Refaire le décor

Lancer la commande écrite en tête de `vertombre.py` (depuis le dossier du jeu),
puis ouvrir Godot, qui réimporte le modèle.

### Les outils

- `scenes/outils/essai_vertombre` : y jouer directement (F6), option `-- --delivree`.
- `controle_vertombre` : le vrai héros fait les trajets, pousse les ronces et les
  garde-corps, tombe dans le ravin. `-- --captures` fait les images.
- `film_vertombre` : `--partie=visite` filme chaque lieu quelques secondes.
- `controle_portes` fait aussi le voyage vers Vertombre.

## 23. La Roncière, le donjon de Vertombre

La zone `scenes/zones/ronciere/` : l'intérieur d'un arbre géant mort, où l'on monte
de 32 mètres.

- **Les lieux** : la bouche, le pied du tronc, la montée le long de l'écorce, la
  branche morte (dehors, au-dessus de la forêt), le cœur, puis le jardin, à ciel
  ouvert, où attend le Jardinier. Toutes les mesures sont en haut de `ronciere.gd`,
  en angles autour de l'axe du tronc.
- **Le décor** vient de `assets/modeles/scripts_blender/ronciere.py`. `MatieresRonciere`
  l'habille (avec les matières de Vertombre), `AmbianceRonciere` l'éclaire : faible
  dans le tronc, clair dehors. À la mort du boss, `delivrer()` fait passer toute la
  forêt de l'automne au vert, en quelques secondes (`MatieresVertombre.reverdir(part)`).
- **Les ronces** (`RonceACasser`) ferment deux passages. L'épée n'y peut rien. Une
  bête lourde annonce son coup au groupe `RonceACasser.GROUPE`, avec
  `recevoir_un_coup_lourd(point, rayon)`, et le mur cède s'il est touché. Le
  Colosse le fait déjà. S'il meurt avant, un autre vient.
- **Tomber** : à plus de 6 m sous son dernier sol, on est ramené au bord. Les
  repères du cœur évitent qu'une chute fasse sauter les ronces.
- **Reprendre** : cinq étapes, notées par des seuils (`Ronciere.LIEUX`).
- **Les maudits** (`Ronciere.MAUDITS`, modèles et gestes : `forestiers.py`) :
  - la **Souche** attend plantée parmi les vraies souches ; la frapper la première
    la sonne ;
  - le **Semeur** reste loin et sème des `RonceSemee` : un cercle rouge, puis un
    buisson qui pique tant qu'il reste. Elles sèchent quand il meurt.
- **Le Jardinier** (`scenes/ennemis/jardinier/`) est un `Boss`. Cinq attaques : grande
  fauche, abattre (sa lame reste plantée), moisson (en rage : le bras tient
  les trois fauches, pas le coup droit, il faut rouler), semer, boire. Quand il
  boit, quatre `RacineNourriciere` sortent autour du jardin : il se soigne, et rien ne
  le sonne, sauf en trancher une. Une racine tranchée ne revient pas.
- **`EntreeDuJardinier`** fait la petite scène, ferme la corniche, puis, à la victoire,
  rouvre, déplace le portail du retour et pose le coffre (`fruit_du_donjon = "ronce"`).
  Un donjon n'a qu'UN `PortailZone` : on déplace celui qui existe
  (`Ronciere.deplacer_le_portail`), deux portails peuvent figer le jeu.
- **Les outils** : `essai_ronciere` (F6, `-- --etape=5` pour partir devant le jardin),
  `controle_ronciere` (ronces, chemin, chutes, maudits, aller et retour),
  `controle_jardinier` (tout le combat, `-- --captures` pour des images),
  `essai_defaite -- --donjon=Ronciere`, `essai_conseils -- --seulement=Jardinier`
  et `film_ronciere` (`--partie=boss` : un héros qui se bat tout seul).
