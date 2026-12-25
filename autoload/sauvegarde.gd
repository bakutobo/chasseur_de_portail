extends Node
## Sauvegarde : écrit la partie dans un fichier, et la relit.
##
## Ce script est un autoload, chargé juste après `Partie`. Il n'y a qu'une seule
## partie, dans `user://sauvegarde.json` (sur Windows :
## %APPDATA%/Godot/app_userdata/Chasseur de Portails).
##
## ELLE NE SERT QUE SI ON PASSE PAR L'ÉCRAN TITRE (`scenes/titre/`) : tant que
## `continuer()` ou `commencer_une_nouvelle_partie()` n'a pas été appelée,
## `est_active` est faux et rien n'est lu ni écrit. Les outils de
## `scenes/outils/`, qui ouvrent `principal.tscn` directement, ne touchent donc
## jamais à la vraie partie.
##
## QUAND ON SAUVE : arrivée dans une ville, achat, fruit mangé en ville, mort
## d'un boss, ouverture d'un coffre, salle de donjon nettoyée, fermeture de la
## fenêtre en ville. Quitter au milieu d'un donjon fait reprendre dans la dernière
## ville, et le donjon attend à la porte de la salle où l'on en était
## (`Partie.etapes_des_donjons`).
##
## UN FICHIER ABÎMÉ NE CASSE RIEN : on écrit d'abord un fichier à part, puis on
## le renomme, et la sauvegarde d'avant est gardée à côté (« .copie »). Si le
## fichier est illisible, on lit la copie ; si les deux le sont, l'écran titre
## ne propose pas « Continuer ». Chaque valeur lue est vérifiée.
##
## POUR SAUVER UNE VALEUR DE PLUS de `Partie` : ajouter son nom dans
## `CHAMPS_DE_PARTIE`, et ses bornes dans `_bornes` si c'est un nombre.

## À augmenter si le contenu du fichier change de forme. Un fichier plus récent
## que le jeu n'est pas lu.
const VERSION: int = 1
const CHEMIN_NORMAL: String = "user://sauvegarde.json"
const FIN_DE_LA_COPIE: String = ".copie"
const FIN_DU_BROUILLON: String = ".brouillon"
## Un fichier illisible est mis de côté sous ce nom, pas effacé.
const FIN_DU_FICHIER_ABIME: String = ".abime"

## Les villes où l'on peut reprendre : le nom de leur nœud racine, leur scène.
const VILLE_DE_DEPART: String = "VilleAccueil"
const VILLES: Dictionary = {
	"VilleAccueil": "res://scenes/zones/ville_accueil/ville_accueil.tscn",
	"Brumefer": "res://scenes/zones/brumefer/brumefer.tscn",
	"Vertombre": "res://scenes/zones/vertombre/vertombre.tscn",
}

## Les variables de `Partie` qu'on garde. Celles qui n'existent pas (encore)
## dans `Partie` sont sautées : l'arc arrive avec sa propre branche.
const CHAMPS_DE_PARTIE: Array[String] = [
	"or_", "potions", "palier_epee", "niveau", "experience", "points_de_competence",
	"fruits_trouves", "portail_de_la_ville_a_surgi", "cinematique_du_boss_vue",
	"donjons_liberes", "possede_l_arc", "fleches", "etapes_des_donjons",
]
const GRAND: int = 9_999_999
## Avant, on portait 6 potions. Celles en trop sont remboursées au prix d'achat.
const POTIONS_MAX_AVANT: int = 6
const ETAPES_MAX: int = 99

## Vrai seulement quand on joue depuis l'écran titre.
var est_active: bool = false
## Le fichier de la partie. L'essai automatique en met un autre.
var chemin: String = CHEMIN_NORMAL
## La dernière ville où l'on est arrivé (une clé de `VILLES`).
var derniere_ville: String = VILLE_DE_DEPART

# Le plus petit et le plus grand nombre acceptés pour chaque valeur.
var _bornes: Dictionary = {
	"or_": [0, GRAND],
	"potions": [0, Partie.POTIONS_MAX],
	"palier_epee": [0, Partie.PALIERS_EPEE_MAX],
	"niveau": [1, 999],
	"experience": [0, GRAND],
	"points_de_competence": [0, GRAND],
	"fleches": [0, 99],
}
# Ce qu'il faut rendre au héros dès qu'il existe (voir `preparer_le_heros`).
var _heros_a_remettre: Dictionary = {}
var _est_demandee: bool = false
# Combien de potions en trop la partie reprise avait : dit une fois, en ville.
var _potions_remboursees: int = 0
var _message: MessageSauvegarde = null


func _ready() -> void:
	# La boutique met le jeu en pause : on sauve quand même.
	process_mode = Node.PROCESS_MODE_ALWAYS
	Evenements.zone_changee.connect(_on_zone_changee)
	Evenements.or_change.connect(_on_or_change)
	Evenements.pouvoir_change.connect(_on_pouvoir_change)
	Evenements.boss_vaincu.connect(demander)
	Evenements.coffre_ouvert.connect(demander)
	Evenements.donjon_avance.connect(_on_donjon_avance)


func _notification(quoi: int) -> void:
	# On ferme la fenêtre : c'est la dernière occasion, on écrit tout de suite.
	if quoi == NOTIFICATION_WM_CLOSE_REQUEST and est_active and est_en_ville():
		ecrire()


# --- Commencer ou reprendre (appelées par l'écran titre) -----------------------

## Tout repart des valeurs de départ. L'ancienne sauvegarde n'est remplacée
## qu'à l'arrivée en ville.
func commencer_une_nouvelle_partie() -> void:
	_remettre_partie(_valeurs_de_depart())
	derniere_ville = VILLE_DE_DEPART
	_heros_a_remettre = {}
	_potions_remboursees = 0
	est_active = true


## Reprend la partie sauvegardée. Répond faux s'il n'y en a pas de lisible.
func continuer() -> bool:
	var donnees: Dictionary = lire()
	if donnees.is_empty():
		return false
	_remettre_partie(donnees["partie"])
	derniere_ville = donnees["derniere_ville"]
	_heros_a_remettre = donnees["heros"]
	_potions_remboursees = donnees["potions_remboursees"]
	est_active = true
	return true


## La scène de la zone où commence la partie (demandée par `Partie.demarrer`).
func zone_de_depart() -> String:
	return VILLES[derniere_ville] if est_active else Partie.ZONE_DE_DEPART


## Rend au héros ce qu'il avait, avant qu'il n'arrive dans la zone. Aucune
## montée de niveau n'est annoncée : seules les barres sont prévenues.
func preparer_le_heros() -> void:
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	if _heros_a_remettre.is_empty() or heros == null:
		return
	var fiche: Dictionary = _heros_a_remettre
	_heros_a_remettre = {}
	heros.points_de_vie_max = fiche["points_de_vie_max"]
	heros.points_de_vie = heros.points_de_vie_max
	heros.combat().force = fiche["force"]
	var pouvoirs: PouvoirsHeros = heros.pouvoirs()
	pouvoirs.victoires = fiche["victoires"]
	pouvoirs.boss_vaincus = fiche["boss_vaincus"]
	if fiche["fruit"] != "":
		pouvoirs.manger(fiche["fruit"])
	# En différé : le héros annonce ses 100 PV de départ en différé lui aussi,
	# et c'est la dernière annonce qui compte.
	Evenements.heros_vie_changee.emit.call_deferred(heros.points_de_vie, heros.points_de_vie_max)


# --- Écrire --------------------------------------------------------------------

## Demande une sauvegarde. Elle est écrite une fois que tout ce qui est en cours
## est fini (l'achat payé ET reçu, l'or du boss compté...). Plusieurs demandes
## d'affilée n'en font qu'une.
func demander() -> void:
	if not est_active or _est_demandee:
		return
	_est_demandee = true
	_ecrire_la_demande.call_deferred()


## Écrit la partie tout de suite. Répond vrai si c'est réussi.
func ecrire() -> bool:
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	if not est_active or heros == null:
		return false
	return _ecrire_le_fichier(JSON.stringify(_photographier(heros), "\t"))


func est_en_ville() -> bool:
	return Partie.zone_actuelle != null and VILLES.has(String(Partie.zone_actuelle.name))


func _ecrire_la_demande() -> void:
	_est_demandee = false
	var est_reussie: bool = ecrire()
	if _message == null:
		_message = MessageSauvegarde.new()
		add_child(_message)
	var remboursement: String = "" if _potions_remboursees == 0 \
			else "%d potions au plus : %d remboursée%s, +%d or" % [Partie.POTIONS_MAX, _potions_remboursees,
			"s" if _potions_remboursees > 1 else "", _potions_remboursees * Partie.PRIX_POTION]
	_potions_remboursees = 0
	_message.montrer(est_reussie, remboursement)


# Tout ce qui est gardé, dans l'état où il est maintenant.
func _photographier(heros: Heros) -> Dictionary:
	var partie: Dictionary = {}
	for champ: String in CHAMPS_DE_PARTIE:
		if champ in Partie:
			partie[champ] = Partie.get(champ)
	# L'or mis de côté dans le donjon est déjà gagné : on le compte dans le
	# fichier. Dans le jeu, il reste de côté : le coffre le donnera une seule fois.
	partie["or_"] += Partie.or_du_donjon
	var pouvoirs: PouvoirsHeros = heros.pouvoirs()
	return {
		"version": VERSION,
		"derniere_ville": derniere_ville,
		"partie": partie,
		"heros": {
			"points_de_vie_max": heros.points_de_vie_max,
			"force": heros.combat().force,
			"fruit": pouvoirs.fruit,
			"victoires": pouvoirs.victoires,
			"boss_vaincus": pouvoirs.boss_vaincus,
		},
	}


# Un brouillon d'abord, puis on le renomme : si le jeu s'arrête au milieu, il
# reste toujours un fichier entier (le principal ou la copie).
func _ecrire_le_fichier(texte: String) -> bool:
	var brouillon: String = chemin + FIN_DU_BROUILLON
	var fichier: FileAccess = FileAccess.open(brouillon, FileAccess.WRITE)
	if fichier == null:
		push_warning("Sauvegarde impossible : " + error_string(FileAccess.get_open_error()))
		return false
	fichier.store_string(texte)
	fichier.close()
	if _lire_le_fichier(brouillon).is_empty():
		push_warning("Sauvegarde impossible : le brouillon est mal écrit (disque plein ?).")
		return false
	if FileAccess.file_exists(chemin):
		# Un fichier abîmé ne doit pas prendre la place d'une bonne copie.
		var est_bon: bool = not _lire_le_fichier(chemin).is_empty()
		var garde: Error = DirAccess.rename_absolute(chemin,
				chemin + (FIN_DE_LA_COPIE if est_bon else FIN_DU_FICHIER_ABIME))
		if garde != OK:
			push_warning("Sauvegarde impossible : " + error_string(garde))
			return false
	var resultat: Error = DirAccess.rename_absolute(brouillon, chemin)
	if resultat != OK:
		push_warning("Sauvegarde impossible : " + error_string(resultat))
	return resultat == OK


# --- Lire et vérifier ------------------------------------------------------------

## Lit la partie sauvegardée, sans rien changer dans le jeu. Répond un
## dictionnaire vide s'il n'y a rien de lisible. Clés : `derniere_ville`,
## `partie` (les variables de `Partie`), `heros` et `potions_remboursees`.
func lire() -> Dictionary:
	var donnees: Dictionary = _lire_le_fichier(chemin)
	if donnees.is_empty():
		donnees = _lire_le_fichier(chemin + FIN_DE_LA_COPIE)
	return donnees


func _lire_le_fichier(ou: String) -> Dictionary:
	if not FileAccess.file_exists(ou):
		return {}
	var lecteur := JSON.new()
	# `parse` répond une erreur, sans arrêter le jeu, si le texte est abîmé.
	if lecteur.parse(FileAccess.get_file_as_string(ou)) != OK or not lecteur.data is Dictionary:
		return {}
	var lu: Dictionary = lecteur.data
	var version: int = _entier(lu.get("version"), 0, GRAND, 0)
	if version < 1 or version > VERSION or not lu.get("partie") is Dictionary \
			or not lu.get("heros") is Dictionary:
		return {}
	var ville: Variant = lu.get("derniere_ville")
	var partie: Dictionary = _verifier_partie(lu["partie"])
	var en_trop: int = _entier(lu["partie"].get("potions"), 0, POTIONS_MAX_AVANT, 0) - Partie.POTIONS_MAX
	en_trop = maxi(0, en_trop)
	partie["or_"] = mini(GRAND, partie["or_"] + en_trop * Partie.PRIX_POTION)
	return {
		"derniere_ville": ville if ville is String and VILLES.has(ville) else VILLE_DE_DEPART,
		"partie": partie,
		"heros": _verifier_heros(lu["heros"], partie["niveau"]),
		"potions_remboursees": en_trop,
	}


# Une valeur absente ou du mauvais type est remplacée par celle de départ.
func _verifier_partie(lu: Dictionary) -> Dictionary:
	var partie: Dictionary = _valeurs_de_depart()
	for champ: String in partie:
		var valeur: Variant = lu.get(champ)
		match typeof(partie[champ]):
			TYPE_INT:
				partie[champ] = _entier(valeur, _bornes[champ][0], _bornes[champ][1], partie[champ])
			TYPE_BOOL:
				if valeur is bool:
					partie[champ] = valeur
	partie["fruits_trouves"] = _noms_connus(lu.get("fruits_trouves"), PouvoirsHeros.FRUITS.keys())
	partie["donjons_liberes"] = _noms_connus(lu.get("donjons_liberes"), Partie.DONJONS)
	partie["etapes_des_donjons"] = _etapes_connues(lu.get("etapes_des_donjons"))
	# Une barre d'XP déjà pleine n'existe pas : le niveau serait passé.
	partie["experience"] = mini(partie["experience"], Partie.xp_pour_niveau_suivant(partie["niveau"]) - 1)
	return partie


func _verifier_heros(lu: Dictionary, niveau: int) -> Dictionary:
	var fruit: Variant = lu.get("fruit")
	var fiche: Dictionary = {
		# Sans valeur lisible : ce que donne le niveau.
		"points_de_vie_max": _entier(lu.get("points_de_vie_max"), 1, GRAND,
				Heros.POINTS_DE_VIE_DEPART + Partie.PV_MAX_PAR_NIVEAU * (niveau - 1)),
		"force": _entier(lu.get("force"), 1, GRAND, 1 + Partie.FORCE_PAR_NIVEAU * (niveau - 1)),
		"fruit": fruit if fruit is String and PouvoirsHeros.FRUITS.has(fruit) else "",
		"victoires": {},
		"boss_vaincus": {},
	}
	for nom: String in PouvoirsHeros.FRUITS:
		if lu.get("victoires") is Dictionary and lu["victoires"].has(nom):
			fiche["victoires"][nom] = _entier(lu["victoires"][nom], 0, GRAND, 0)
		if lu.get("boss_vaincus") is Dictionary and lu["boss_vaincus"].get(nom) is bool:
			fiche["boss_vaincus"][nom] = lu["boss_vaincus"][nom]
	return fiche


# JSON rend tous les nombres avec une virgule (3.0) : on en refait des entiers.
func _entier(valeur: Variant, le_moins: int, le_plus: int, sinon: int) -> int:
	if not (valeur is float or valeur is int) or is_nan(valeur):
		return sinon
	return int(clampf(valeur, le_moins, le_plus))


# Garde les noms que le jeu connaît, une seule fois chacun, dans l'ordre.
func _noms_connus(valeur: Variant, connus: Array) -> Array[String]:
	var noms: Array[String] = []
	if valeur is Array:
		for nom: Variant in valeur:
			if nom is String and nom in connus and not noms.has(nom):
				noms.append(nom)
	return noms


# Où l'on en est dans les donjons que le jeu connaît.
func _etapes_connues(valeur: Variant) -> Dictionary:
	var etapes: Dictionary = {}
	if valeur is Dictionary:
		for donjon: String in Partie.DONJONS:
			var etape: int = _entier(valeur.get(donjon), 0, ETAPES_MAX, 0)
			if etape > 0:
				etapes[donjon] = etape
	return etapes


# Une `Partie` toute neuve, juste pour lire ses valeurs de départ.
func _valeurs_de_depart() -> Dictionary:
	var neuve: Node = (Partie.get_script() as GDScript).new()
	var valeurs: Dictionary = {}
	for champ: String in CHAMPS_DE_PARTIE:
		if champ in neuve:
			valeurs[champ] = neuve.get(champ)
	neuve.free()
	return valeurs


func _remettre_partie(valeurs: Dictionary) -> void:
	for champ: String in valeurs:
		Partie.set(champ, valeurs[champ])
	Partie.or_du_donjon = 0
	Partie.creatures_du_donjon = 0


# --- Ce que le jeu annonce ---------------------------------------------------------

func _on_zone_changee(zone: Node3D) -> void:
	if VILLES.has(String(zone.name)):
		derniere_ville = String(zone.name)
		demander()


# De l'or dépensé en ville : un achat.
func _on_or_change(_total: int, gain: int) -> void:
	if gain < 0 and est_en_ville():
		demander()


func _on_pouvoir_change(_fruit: String) -> void:
	if est_en_ville():
		demander()


# La première étape, c'est seulement l'entrée du donjon : rien de gagné encore.
func _on_donjon_avance(numero: int) -> void:
	if numero > 1:
		demander()
