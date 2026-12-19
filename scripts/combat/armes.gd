extends RefCounted
class_name Armes
## Armes : le catalogue des 4 armes et de leurs 12 coups.
##
## C'est ici qu'on règle le combat : chaque ligne est un chiffre du cahier
## des charges. Pour essayer une idée (un katana plus rapide, une lance plus
## longue), on change le chiffre ici et on relance le jeu.
##
## À l'étape 7, ces fiches deviendront des fichiers `.tres` réglables dans
## l'éditeur (voir ARCHITECTURE.md, section 11). Le reste du code ne changera
## pas, parce qu'il lit déjà des fiches `Arme` et `CoupArme`.
##
## Utilisation :
##     var armes: Array[Arme] = Armes.creer_toutes()

const CONE: CoupArme.Forme = CoupArme.Forme.CONE
const LIGNE: CoupArme.Forme = CoupArme.Forme.LIGNE


## Fabrique les 4 armes, dans l'ordre des touches 1 à 4.
static func creer_toutes() -> Array[Arme]:
	return [_creer_poings(), _creer_dague(), _creer_katana(), _creer_lance()]


# Bagarreur : repousse, étourdit, fait décoller.
static func _creer_poings() -> Arme:
	var arme: Arme = _creer_arme({
		"nom": "Poings", "couleur": Color("ffffff"),
		"degats": 1, "portee": 2.2, "attente": 0.2,
		"part_du_manche": 0.0, "rayon_lame": 0.2,
	})
	arme.coups = [
		_creer_coup({
			"nom": "Direct", "forme": CONE, "ouverture": 0.3,
			"force_recul": 14.0, "arret_image": 0.07,
			"duree": 0.3, "moment_touche": 0.115, "pas": 0.45,
		}),
		_creer_coup({
			"nom": "Crochet", "forme": CONE, "ouverture": -0.3,
			"multiplicateur_portee": 1.12, "multiplicateur_degats": 1.1,
			"force_recul": 17.0, "poussee_avant": 0.5, "poussee_cote": 1.0,
			"etourdissement": 0.25, "arret_image": 0.07,
			"duree": 0.3, "moment_touche": 0.115, "pas": 0.4,
		}),
		_creer_coup({
			"nom": "Uppercut", "forme": CONE, "ouverture": 0.1,
			"multiplicateur_portee": 1.25, "multiplicateur_degats": 1.8,
			"force_recul": 8.0, "arret_image": 0.11,
			"hauteur_projection": 2.4, "duree_projection": 0.6,
			"special": CoupArme.Special.ONDE_DE_CHOC,
			"duree": 0.48, "moment_touche": 0.24, "pas": 0.35,
		}),
	]
	return arme


# Assassin : critiques et coups dans le dos.
# Réglages après essais en jeu :
#   - la V33 donnait une attente de 0,13 s (7 coups par seconde) : trop fort.
#     0,26 s était trop lent. On garde 0,19 s, entre les deux.
#   - dans la V33, le coup final était le « Pas de l'ombre » : le héros
#     traversait la ligne d'un bond. Il a été retiré. Le final est maintenant
#     un piqué plus fort, sans déplacement. Pour remettre le bond, ajouter au
#     final :  "special": CoupArme.Special.PAS_DE_L_OMBRE,
#     et remplacer sa forme par :  "forme": LIGNE, "demi_largeur": 1.3,
static func _creer_dague() -> Arme:
	var arme: Arme = _creer_arme({
		"nom": "Dague", "couleur": Color("ff66cc"),
		"degats": 1, "portee": 2.6, "attente": 0.19,
		"part_du_manche": 0.3, "rayon_lame": 0.07,
		"bonus_critique": 0.2, "bonus_critique_final": 0.3,
		"multiplicateur_dos": 2.0,
	})
	arme.coups = [
		_creer_coup({
			"nom": "Pique", "forme": CONE, "ouverture": 0.3,
			"force_recul": 8.0, "arret_image": 0.02,
			"duree": 0.26, "moment_touche": 0.095, "pas": 0.5,
		}),
		_creer_coup({
			"nom": "Pique", "forme": CONE, "ouverture": 0.3,
			"force_recul": 8.0, "arret_image": 0.02,
			"duree": 0.26, "moment_touche": 0.095, "pas": 0.4,
		}),
		_creer_coup({
			"nom": "Pique final", "forme": CONE, "ouverture": 0.3,
			"multiplicateur_portee": 1.25,
			"multiplicateur_degats": 1.8, "force_recul": 14.0, "arret_image": 0.05,
			"duree": 0.46, "moment_touche": 0.22, "pas": 1.1,
		}),
	]
	return arme


# Duelliste : coups larges, et du poids.
# Réglage après essai en jeu (« comme un vrai jeu d'épée ») : chaque coup est
# plus long qu'avant, avec une vraie préparation avant de toucher
# (`moment_touche`) et un retour après. L'arrêt sur image est plus marqué.
# Réglage après essai en jeu : dans la V33, le coup final lançait en plus une
# onde de lame. Elle a été retirée. Pour la remettre, ajouter cette ligne au
# « Coup final » :  "special": CoupArme.Special.ONDE_DE_LAME,
static func _creer_katana() -> Arme:
	var arme: Arme = _creer_arme({
		"nom": "Katana", "couleur": Color("66ffff"),
		"degats": 2, "portee": 3.6, "attente": 0.28,
		"part_du_manche": 0.25, "rayon_lame": 0.08,
	})
	arme.coups = [
		_creer_coup({
			"nom": "Diagonale", "forme": CONE, "ouverture": 0.1,
			"force_recul": 12.0, "arret_image": 0.07,
			"duree": 0.62, "moment_touche": 0.26, "pas": 0.8,
		}),
		_creer_coup({
			"nom": "Revers", "forme": CONE, "ouverture": 0.0,
			"multiplicateur_portee": 1.15, "multiplicateur_degats": 1.1,
			"force_recul": 14.0, "poussee_avant": 0.6, "poussee_cote": 0.4,
			"arret_image": 0.07,
			"duree": 0.62, "moment_touche": 0.25, "pas": 0.7,
		}),
		_creer_coup({
			"nom": "Coup final", "forme": CONE, "ouverture": -0.1,
			"multiplicateur_portee": 1.25, "multiplicateur_degats": 1.8,
			"force_recul": 22.0, "arret_image": 0.12,
			"duree": 0.95, "moment_touche": 0.48, "pas": 1.3,
		}),
	]
	return arme


# Allonge : transperce une ligne entière.
static func _creer_lance() -> Arme:
	var arme: Arme = _creer_arme({
		"nom": "Lance", "couleur": Color("ffaa33"),
		"degats": 3, "portee": 5.2, "attente": 0.42,
		"part_du_manche": 0.5, "rayon_lame": 0.1,
	})
	arme.coups = [
		_creer_coup({
			"nom": "Estoc", "forme": LIGNE, "demi_largeur": 0.85,
			"force_recul": 18.0, "arret_image": 0.08,
			"duree": 0.66, "moment_touche": 0.30, "pas": 0.9,
		}),
		_creer_coup({
			"nom": "Estoc", "forme": LIGNE, "demi_largeur": 0.85,
			"multiplicateur_degats": 1.15, "force_recul": 18.0, "arret_image": 0.08,
			"duree": 0.66, "moment_touche": 0.30, "pas": 0.9,
		}),
		_creer_coup({
			"nom": "Grand balayage", "forme": CONE, "ouverture": 0.2,
			"multiplicateur_portee": 1.25, "multiplicateur_degats": 1.8,
			"force_recul": 26.0, "etourdissement": 0.7, "arret_image": 0.12,
			"duree": 1.0, "moment_touche": 0.55, "pas": 0.6,
		}),
	]
	return arme


static func _creer_arme(reglages: Dictionary) -> Arme:
	var arme: Arme = Arme.new()
	_remplir(arme, reglages)
	return arme


static func _creer_coup(reglages: Dictionary) -> CoupArme:
	var coup: CoupArme = CoupArme.new()
	_remplir(coup, reglages)
	return coup


# Recopie chaque réglage dans la fiche. Une faute de frappe dans un nom
# (« porte » au lieu de « portee ») arrête le jeu avec un message clair,
# au lieu d'être ignorée en silence.
static func _remplir(fiche: Resource, reglages: Dictionary) -> void:
	for nom_reglage: String in reglages:
		assert(nom_reglage in fiche, "Réglage inconnu : " + nom_reglage)
		fiche.set(nom_reglage, reglages[nom_reglage])
