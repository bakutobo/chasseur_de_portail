extends Node
## Evenements : le « haut-parleur » du jeu.
##
## Ce script est un autoload : Godot le charge tout seul au lancement,
## et on peut l'appeler depuis n'importe quel script en écrivant `Evenements`.
##
## Il ne fait rien lui-même. Il contient seulement des signaux, c'est-à-dire
## des annonces. Un script fait une annonce, et tous ceux que ça intéresse
## l'entendent, sans avoir besoin de se connaître.
##
## Faire une annonce :
##     Evenements.zone_changee.emit(ma_zone)
##
## Écouter une annonce (souvent dans _ready) :
##     Evenements.zone_changee.connect(_on_zone_changee)
##
## RÈGLE : on met ici seulement les annonces qui intéressent des parties
## éloignées du jeu (exemple : « un ennemi est mort » intéresse l'or, l'XP,
## les quêtes et l'interface). Un signal qui ne sert qu'entre un nœud et son
## parent reste dans le script du nœud.
##
## Le nom d'un signal dit ce qui vient de se passer : `zone_changee`,
## `ennemi_tue`, `heros_blesse`.
##
## La ligne `@warning_ignore("unused_signal")` évite un avertissement :
## Godot croit que le signal ne sert à rien, parce qu'il est émis depuis
## un autre script.

## Une nouvelle zone (salle, QG, donjon) vient d'être chargée.
@warning_ignore("unused_signal")
signal zone_changee(zone: Node3D)

## Un coup du héros vient de toucher `cible`. La fiche `coup` dit combien de
## dégâts, si c'est un critique... (plus tard : chiffres de dégâts, compteur
## de coups, sons).
@warning_ignore("unused_signal")
signal coup_porte(coup: Coup, cible: Node3D)

## Une créature vient de mourir. (Plus tard : l'or, l'expérience et les quêtes
## écouteront cette annonce. `ennemi.experience` dit combien elle rapporte.)
@warning_ignore("unused_signal")
signal ennemi_tue(ennemi: Ennemi)

## Le héros vient de réussir un contre sur `attaquant`.
@warning_ignore("unused_signal")
signal contre_reussi(attaquant: Node3D)

## Le héros vient d'esquiver un coup au tout dernier moment.
@warning_ignore("unused_signal")
signal esquive_parfaite

## Le héros vient de prendre un coup.
@warning_ignore("unused_signal")
signal heros_blesse(coup: Coup)

## Le héros vient de changer d'arme.
@warning_ignore("unused_signal")
signal arme_changee(arme: Arme)

## Les points de vie du héros viennent de changer (coup reçu, soin, renaissance).
## L'affichage de la barre de vie écoute cette annonce.
@warning_ignore("unused_signal")
signal heros_vie_changee(points: int, maximum: int)

## Les points de vie du héros sont tombés à 0.
@warning_ignore("unused_signal")
signal heros_mort

## Le héros est revenu à la vie (provisoire : l'écran de défaite viendra plus tard).
@warning_ignore("unused_signal")
signal heros_renait

## L'expérience ou le niveau du héros a changé.
## `xp` : l'XP gagnée depuis le début du niveau, `xp_pour_niveau_suivant` : ce qu'il faut pour monter.
@warning_ignore("unused_signal")
signal xp_changee(niveau: int, xp: int, xp_pour_niveau_suivant: int)

## Le héros vient de monter d'un niveau (plusieurs annonces d'affilée si gros gain d'XP).
@warning_ignore("unused_signal")
signal niveau_gagne(niveau: int)

## Un emplacement de la barre de compétences est utilisé : il se recharge `recharge` secondes.
## Pour les pouvoirs du fruit : 0 = pouvoir (R), 1 = compétence (A), 2 = ultime (V).
@warning_ignore("unused_signal")
signal competence_utilisee(emplacement: int, recharge: float)

## Le héros vient de manger un fruit de pouvoir (une clé de `PouvoirsHeros.FRUITS`).
## Voir `scenes/heros/pouvoirs_heros.gd`.
signal pouvoir_change(fruit: String)

## La jauge de l'ultime (touche V) a changé : de 0 à `maximum`.
@warning_ignore("unused_signal")
signal jauge_ultime_changee(valeur: float, maximum: float)

## Une ancre du Fruit du Seuil est posée (`vrai`) ou levée (`faux`).
@warning_ignore("unused_signal")
signal ancre_posee(est_posee: bool)

## Le pouvoir (touche R) a une suite prête : `nom` et le chemin de son image.
## Un nom vide : il n'y en a plus, la case redevient normale.
@warning_ignore("unused_signal")
signal suite_du_pouvoir(nom: String, icone: String)

## Pareil pour la compétence (touche A) : la Muraille du Fruit de Givre peut
## exploser. Des textes vides : plus de suite.
@warning_ignore("unused_signal")
signal suite_de_la_competence(nom: String, icone: String)

## Un boss entre en scène : la barre du boss s'affiche.
@warning_ignore("unused_signal")
signal boss_apparu(nom: String, titre: String, points_max: int)

## Les PV du boss ont changé. `phase` va de 1 à 3.
@warning_ignore("unused_signal")
signal boss_vie_changee(points: int, maximum: int, phase: int)

## Le boss est vaincu : la barre du boss disparaît.
@warning_ignore("unused_signal")
signal boss_vaincu

## Le héros vient d'ouvrir le coffre du donjon : l'or et le fruit sont comptés.
@warning_ignore("unused_signal")
signal coffre_ouvert

## Une salle du donjon vient d'être nettoyée : on reprendra à la porte de
## l'étape `numero` (voir `Partie.noter_l_etape`).
@warning_ignore("unused_signal")
signal donjon_avance(numero: int)

## Le bras qui tient le bouclier : sa fatigue (0 à 1), si le bouclier est levé, et
## si le bras vient de céder (`est_ouvert`). La ligne sous la vie écoute.
@warning_ignore("unused_signal")
signal fatigue_bouclier_changee(fatigue: float, est_leve: bool, est_ouvert: bool)

## L'or du héros vient de changer (`gain` : ce qui vient d'arriver, négatif
## quand on dépense). La bourse de l'interface écoute.
@warning_ignore("unused_signal")
signal or_change(total: int, gain: int)

## Le nombre de potions de soin a changé.
@warning_ignore("unused_signal")
signal potions_changees(nombre: int, maximum: int)

## Le nombre de flèches a changé (tir, flèche ramassée, achat, retour en ville).
@warning_ignore("unused_signal")
signal fleches_changees(nombre: int, maximum: int)

## Le héros vise à l'arc. Sur l'écran : `courbe` est le chemin de la flèche
## (vide : on ne vise plus), `arrivee` l'endroit où elle se plante
## (`Vector2.INF` : nulle part). `sur_un_ennemi` : elle arrive sur une créature.
## `parfait` : c'est le moment de lâcher. Le viseur de l'interface écoute.
@warning_ignore("unused_signal")
signal visee_a_l_arc(courbe: PackedVector2Array, arrivee: Vector2, sur_un_ennemi: bool, parfait: bool)

## Le héros a lâché la corde juste au bon moment.
@warning_ignore("unused_signal")
signal tir_parfait

## Une créature vient de lâcher de l'or à cet endroit (pour l'afficher).
@warning_ignore("unused_signal")
signal or_lache(quantite: int, position: Vector3)
