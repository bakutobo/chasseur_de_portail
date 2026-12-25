extends Node
## ControleMusique : vérifie tout seul les musiques de Brumefer, de la mine, de Vertombre et de la Roncière.
##
## Il annonce de fausses zones, puis regarde ce que `Sons` joue :
##   1. Brumefer éteinte, Brumefer rallumée, Vertombre étouffée puis délivrée, la mine ;
##   2. un combat de salle dans la mine, puis son retour au calme ;
##   3. le Contremaître, puis sa défaite ;
##   4. la Roncière, le Jardinier, puis sa défaite ;
##   5. le château garde ses musiques à lui ;
##   6. chaque musique, arrivée au bout, reprend à son `loop_offset`.
##
## LANCER, sans fenêtre et sans son, depuis le dossier du jeu :
##     godot --headless --audio-driver Dummy --path . res://scenes/outils/controle_musique/controle_musique.tscn

const DOSSIER: String = "res://assets/musique/"
const A_REPRISE: Array[String] = ["brumefer_eteinte", "brumefer_rallumee",
		"mine_exploration", "mine_combat", "boss_contremaitre", "vertombre_etouffee", "vertombre_delivree",
		"ronciere_exploration", "boss_jardinier"]
## On écoute la fin de chaque musique à partir de tant de secondes du bout.
const AVANT_LA_FIN: float = 1.0
const ECOUTE: float = 2.0
const TOLERANCE: float = 0.5

var _erreurs: int = 0


func _ready() -> void:
	var ville := Brumefer.new()
	ville.name = "Brumefer"
	Sons._on_zone_changee(ville)
	_verifier("Brumefer éteinte", "brumefer_eteinte")
	ville.etat = Brumefer.RALLUMEE
	Sons._on_zone_changee(ville)
	_verifier("Brumefer rallumée", "brumefer_rallumee")
	ville.free()
	var foret := Vertombre.new()
	foret.name = "Vertombre"
	Sons._on_zone_changee(foret)
	_verifier("Vertombre étouffée", "vertombre_etouffee")
	foret.etat = Vertombre.DELIVREE
	Sons._on_zone_changee(foret)
	_verifier("Vertombre délivrée", "vertombre_delivree")
	foret.free()

	_entrer("Mine")
	_verifier("la mine", "mine_exploration")
	Sons.combat_de_salle(true)
	_verifier("un combat dans la mine", "mine_combat")
	Sons.combat_de_salle(false)
	_verifier("la salle nettoyée", "mine_exploration")
	Evenements.boss_apparu.emit("Contremaître", "", 100)
	_verifier("le Contremaître", "boss_contremaitre")
	Evenements.boss_vaincu.emit()
	_verifier("le Contremaître vaincu", "mine_exploration")

	_entrer("Ronciere")
	_verifier("la Roncière", "ronciere_exploration")
	Evenements.boss_apparu.emit("Jardinier", "", 100)
	_verifier("le Jardinier", "boss_jardinier")
	Evenements.boss_vaincu.emit()
	_verifier("le Jardinier vaincu", "ronciere_exploration")

	_entrer("Chateau")
	_verifier("le château", "chateau_exploration" if Sons.musique_existe("chateau_exploration") else "donjon")
	Sons.combat_de_salle(true)
	_verifier("un combat au château", "chateau_combat" if Sons.musique_existe("chateau_combat") else "combat")
	Sons.jouer_musique("")

	await _verifier_les_reprises()
	print("CONTROLE MUSIQUE : ", "TOUT EST BON" if _erreurs == 0 else "%d ERREUR(S)" % _erreurs)
	get_tree().quit(mini(_erreurs, 1))


func _entrer(nom: String) -> void:
	var zone := Node3D.new()
	zone.name = nom
	Sons._on_zone_changee(zone)
	zone.free()


func _verifier(quoi: String, attendue: String) -> void:
	var jouee: String = Sons._musique_en_cours
	_noter(jouee == attendue and Sons.musique_existe(attendue), "%s : %s" % [quoi, jouee], attendue)


# Toutes en même temps : on se place juste avant la fin et on regarde où ça reprend.
func _verifier_les_reprises() -> void:
	var lecteurs: Dictionary = {}
	for nom: String in A_REPRISE:
		var lecteur := AudioStreamPlayer.new()
		lecteur.stream = load(DOSSIER + nom + ".ogg")
		add_child(lecteur)
		lecteur.play(lecteur.stream.get_length() - AVANT_LA_FIN)
		lecteurs[nom] = lecteur
	await get_tree().create_timer(ECOUTE).timeout
	for nom: String in lecteurs:
		var lecteur: AudioStreamPlayer = lecteurs[nom]
		var musique: AudioStreamOggVorbis = lecteur.stream
		var prevue: float = musique.loop_offset + ECOUTE - AVANT_LA_FIN
		var ou: float = lecteur.get_playback_position()
		_noter(musique.loop_offset > 0.0 and lecteur.playing and absf(ou - prevue) < TOLERANCE,
				"reprise de %s : à %.2f s" % [nom, ou], "%.2f s" % prevue)


func _noter(est_bon: bool, texte: String, attendu: String) -> void:
	if est_bon:
		print("  bon     ", texte)
		return
	_erreurs += 1
	print("  ERREUR  ", texte, " (attendu : ", attendu, ")")
