extends RefCounted
class_name NomsDesCoups
## NomsDesCoups : comment s'appelle chaque coup reçu par le héros, et comment
## l'éviter. L'écran de défaite (`EcranDefaite`) lit ce tableau pour dire ce qui
## a fait tomber le héros.
##
## La clé est `Coup.nom`. Celui qui frappe la remplit : le nom de son script
## (« Rodeur »), suivi du geste s'il en a plusieurs (« MageNeant/pilier »).
##
## NOUVELLE CRÉATURE, NOUVELLE ATTAQUE : ajouter une ligne ici. L'outil
## `scenes/outils/essai_defaite/` signale les coups qui n'en ont pas.
##
## Un conseil dit UNE chose à faire, vraie à chaque fois, en une phrase.
## L'outil `scenes/outils/essai_conseils/` les suit à la lettre et vérifie que le
## héros n'est plus touché : lui ajouter une ligne aussi.

const COUPS: Dictionary = {
	# Les boss.
	&"ChevalierNeant/balayage": ["Le balayage du Chevalier du Néant",
		"Il porte trop loin pour reculer : lever le bouclier, puis frapper avant qu'il se redresse."],
	&"ChevalierNeant/combo": ["Les trois coups du Chevalier du Néant",
		"Le dernier est le plus fort : garder le bouclier levé jusqu'au bout."],
	&"ChevalierNeant/charge": ["La charge du Chevalier du Néant",
		"Elle file tout droit : une roulade de côté suffit."],
	&"ChevalierNeant/teleportation": ["La téléportation du Chevalier du Néant",
		"Il réapparaît dans le dos : se retourner bouclier levé, ou rouler loin de lui."],
	&"ChevalierNeant/ondes_de_lame": ["Les lames de néant du Chevalier",
		"Une parade au bon moment les lui renvoie."],
	&"ChevalierNeant/saut_ecrasant": ["Le saut du Chevalier du Néant",
		"Aucune garde ne l'arrête : sprinter hors du cercle, puis frapper pendant qu'il est accroupi."],
	&"Contremaitre/coup_de_masse": ["La masse du Contremaître",
		"Reculer hors du cercle, puis frapper : sa masse reste plantée dans le sol."],
	&"Contremaitre/balayage": ["Le balayage du Contremaître",
		"Sa masse ne va pas loin : reculer de quelques pas suffit."],
	&"Contremaitre/lancer_chaine": ["La chaîne du Contremaître",
		"Le bouclier l'arrête, un pilier aussi : se mettre à l'abri derrière."],
	&"CouleeMetal": ["Le métal fondu",
		"Il coule le long des murs : rester au milieu de la salle."],
	&"Jardinier/grande_fauche": ["La grande fauche du Jardinier",
		"Elle passe large et loin : lever le bouclier, puis frapper pendant qu'il se redresse."],
	&"Jardinier/abattre": ["La faux plantée du Jardinier",
		"Elle tombe tout droit : un pas de côté, et sa lame reste coincée dans le sol."],
	&"Jardinier/moisson": ["La moisson du Jardinier",
		"Le bouclier arrête les trois fauches, puis une roulade de côté : le coup droit ferait céder le bras."],
	&"Jardinier/semer": ["Les ronces du Jardinier",
		"Elles sortent dans les cercles rouges : se glisser entre deux cercles."],
	# Les créatures du Néant.
	&"Rodeur": ["Le bond d'un Rôdeur",
		"Il bondit tout droit : une roulade de côté suffit."],
	&"OmbreRapide": ["Les griffes d'une Ombre rapide",
		"Elle prévient à peine : lever le bouclier dès qu'elle approche."],
	&"Colosse": ["Les poings d'un Colosse",
		"Il frappe tout autour de lui : s'éloigner dès qu'il lève les bras."],
	&"GardeMaudite": ["L'épée d'un Garde maudit",
		"Il est lent : reculer quand il arme son épée, puis revenir frapper."],
	&"MageNeant/boule": ["La boule d'un Mage du néant",
		"Une parade au bon moment la lui renvoie."],
	&"MageNeant/rafale": ["La rafale d'un Mage du néant",
		"Elle s'ouvre en éventail : lever le bouclier, ou rouler au travers."],
	&"MageNeant/pilier": ["Le pilier d'un Mage du néant",
		"Le cercle se remplit sous les pieds : en sortir avant qu'il soit plein."],
	# Les maudits de la mine.
	&"Piocheur": ["La pioche d'un Piocheur",
		"Un pas de côté suffit, et sa pioche reste plantée : c'est le moment de frapper."],
	&"PorteLanterne": ["Le crochet d'un Porte-lanterne",
		"Sa lumière protège les autres maudits : l'abattre en premier."],
	# Les maudits de la Roncière.
	&"Souche": ["Les griffes d'une Souche",
		"Elle se cache parmi les vraies souches : la frapper la première la sonne."],
	&"Semeur/ronces": ["Les ronces d'un Semeur",
		"Sortir du cercle rouge, puis l'abattre : ses ronces sèchent avec lui."],
	# La salle d'essai.
	&"Mannequin": ["Le coup d'un mannequin", "Reculer quand il lève les bras."],
}
## Quand on ne sait pas d'où vient le coup.
const INCONNU: Array = ["Un coup de trop", "Reculer, souffler, boire une potion, puis revenir."]
## Le bouclier était levé, mais le coup est arrivé par derrière.
const DANS_LE_DOS: String = "Le bouclier ne protège que devant : faire face à celui qui frappe."

## Son bras venait de céder (voir `FatigueBouclier`).
const BRAS_A_BOUT: String = "Le bras cède après trois gros coups : baisser le bouclier entre deux, il se repose vite."


## Le nom à afficher pour ce coup.
static func nom(coup: Coup) -> String:
	return _fiche(coup)[0]


## Le conseil pour ne plus le prendre.
static func conseil(coup: Coup) -> String:
	if coup != null and coup.a_contourne_le_bouclier:
		return DANS_LE_DOS
	if coup != null and coup.est_venu_bras_a_bout:
		return BRAS_A_BOUT
	return _fiche(coup)[1]


static func _fiche(coup: Coup) -> Array:
	return INCONNU if coup == null else COUPS.get(coup.nom, INCONNU)
