extends RefCounted
class_name Armes
## Armes : le catalogue des armes et de leurs coups (3 par arme).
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


## Fabrique les armes, dans l'ordre des touches 1, 2 et 3.
## (La dague et la lance reviendront quand elles auront leurs propres gestes :
## on fait d'abord une arme vraiment réussie.)
static func creer_toutes() -> Array[Arme]:
	return [_creer_poings(), _creer_katana(), _creer_arc()]


# Les temps de chaque coup (`duree`, `debut_frappe`, `fin_frappe`) sont lus sur
# le geste de l'animateur : c'est le moment où le poing ou la lame passe
# devant le héros. Si on change de geste, il faut les régler de nouveau.

# Les poings : direct du gauche, direct du droit, puis uppercut.
# Chaque coup vient du corps : le héros fait un pas (`pas`), tourne les hanches
# et le buste (`rotation_du_corps`) et pousse sur ses jambes (`flexion`).
# Voir `scenes/heros/elan_du_corps.gd`.
static func _creer_poings() -> Arme:
	var arme: Arme = _creer_arme({
		"nom": "Poings", "couleur": Color("ffffff"),
		"degats": 1, "portee": 1.6, "attente": 0.2,
		"part_du_manche": 0.0, "rayon_lame": 0.22,
	})
	arme.coups = [
		_creer_coup({
			"nom": "Direct", "animation": &"Punch_Jab",
			"duree": 0.42, "debut_frappe": 0.12, "fin_frappe": 0.3, "moment_touche": 0.18,
			"force_recul": 3.0, "arret_image": 0.04,
			"pas": 0.7, "rotation_du_corps": -22.0, "flexion": 0.04,
		}),
		_creer_coup({
			"nom": "Direct du droit", "animation": &"Punch_Cross",
			"duree": 0.5, "debut_frappe": 0.15, "fin_frappe": 0.36, "moment_touche": 0.22,
			"multiplicateur_degats": 1.2, "force_recul": 4.0, "arret_image": 0.05,
			"pas": 0.7, "rotation_du_corps": 32.0, "flexion": 0.06,
		}),
		_creer_coup({
			"nom": "Uppercut", "animation": &"Punch_Cross", "est_un_uppercut": true,
			"duree": 0.7, "debut_frappe": 0.24, "fin_frappe": 0.44, "moment_touche": 0.32,
			"multiplicateur_degats": 1.8, "force_recul": 6.0,
			"etourdissement": 0.4, "arret_image": 0.1,
			"pas": 0.6, "rotation_du_corps": 48.0, "flexion": 0.2,
		}),
	]
	return arme


# L'épée : une taille, un revers, puis un grand coup vertical, de haut en bas.
# (Avant, le coup final était un tournoiement : trop long, il laissait le
# héros sans défense.)
static func _creer_katana() -> Arme:
	var arme: Arme = _creer_arme({
		"nom": "Epee", "couleur": Color("ffffff"),
		"degats": 2, "portee": 2.6, "attente": 0.25,
		"part_du_manche": 0.25, "rayon_lame": 0.1,
	})
	arme.coups = [
		_creer_coup({
			"nom": "Taille", "animation": &"ual2/Sword_Regular_A",
			"animation_retour": &"ual2/Sword_Regular_A_Rec",
			"duree": 0.43, "debut_frappe": 0.14, "fin_frappe": 0.34, "moment_touche": 0.23,
			"force_recul": 4.0, "arret_image": 0.05,
		}),
		_creer_coup({
			"nom": "Revers", "animation": &"ual2/Sword_Regular_B",
			"animation_retour": &"ual2/Sword_Regular_B_Rec",
			"duree": 0.53, "debut_frappe": 0.15, "fin_frappe": 0.36, "moment_touche": 0.25,
			"multiplicateur_degats": 1.1, "force_recul": 4.0, "arret_image": 0.05,
		}),
		_creer_coup({
			"nom": "Coup final", "animation": &"Sword_Attack",
			"duree": 0.8, "debut_frappe": 0.36, "fin_frappe": 0.58, "moment_touche": 0.46,
			"multiplicateur_degats": 1.8, "force_recul": 7.0,
			"etourdissement": 0.5, "arret_image": 0.12,
		}),
	]
	return arme


# L'arc : pas de lame ni de combo. Ses dégâts, sa vitesse et ses temps sont en
# haut de `scenes/heros/arc_heros.gd`.
static func _creer_arc() -> Arme:
	return _creer_arme({"nom": "Arc", "couleur": Color("ffffff"), "est_a_distance": true})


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
