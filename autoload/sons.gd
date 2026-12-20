extends Node
## Sons : joue les bruitages et la musique. Autoload (accessible partout).
##
## Pour jouer un bruitage : `Sons.jouer("epee")`. S'il vient d'un endroit du
## décor (une créature, un portail), on donne sa position et on l'entend de
## ce côté-là, plus ou moins fort selon la distance :
## `Sons.jouer("creature_mort", global_position)`.
##
## Les fichiers sont dans `assets/sons/`. Un son peut avoir plusieurs
## variantes (`epee_1.wav`, `epee_2.wav`...) : une est tirée au hasard, et sa
## hauteur change un tout petit peu à chaque fois, pour ne pas lasser l'oreille.
##
## La musique dépend de la zone (voir MUSIQUES) et change en fondu. Un boss
## impose la musique de combat tant qu'il est debout.
##
## Beaucoup de sons partent tout seuls : ce script écoute les annonces
## d'`Evenements` (un coup porté, une créature tuée, le héros blessé...).
## Tous les sons ont été fabriqués par le script
## `assets/sons/fabrication/fabriquer_sons.py`.

const DOSSIER_SONS: String = "res://assets/sons/"
const DOSSIER_MUSIQUE: String = "res://assets/musique/"
## Le volume de la musique, en décibels (0 = tel quel, -80 = silence).
const VOLUME_MUSIQUE: float = -13.0
const VOLUME_SILENCE: float = -60.0
## Tous les bruitages sont baissés d'autant, pour ne jamais saturer quand
## plusieurs partent en même temps.
const VOLUME_DES_BRUITAGES: float = -6.0
const DUREE_DU_FONDU: float = 1.5
## Quelle musique pour quelle zone (le nom du premier nœud de la zone).
const MUSIQUES: Dictionary = {
	"VilleAccueil": "cour",
	"SalleTest": "cour",
	"AreneTest": "combat",
	"DonjonVille": "donjon",
	"Chateau": "donjon",
}
const MUSIQUE_DE_BOSS: String = "combat"
## La musique propre à un boss (son nom affiché), si son fichier existe dans
## assets/musique/ (.ogg ou .mp3). Sinon, c'est MUSIQUE_DE_BOSS.
const MUSIQUES_DE_BOSS: Dictionary = {
	"Chevalier du Néant": "boss_chevalier",
}
## La hauteur d'un bruitage varie de ± ça à chaque fois.
const VARIATION_DE_HAUTEUR: float = 0.07
## Au-delà de cette distance, on n'entend plus un son du décor.
const DISTANCE_MAX: float = 45.0

## Mettre à faux pour couper tous les bruitages et la musique.
var est_actif: bool = true

# Les bruitages rangés par nom : "epee" -> [epee_1, epee_2, epee_3].
var _bruitages: Dictionary = {}
var _musique_de_la_zone: String = ""
var _musique_en_cours: String = ""
var _lecteur_de_musique: AudioStreamPlayer = null
var _a_deja_change_de_zone: bool = false


func _ready() -> void:
	# Les sons continuent pendant un arrêt sur image.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_charger_les_bruitages()
	Evenements.coup_porte.connect(_on_coup_porte)
	Evenements.ennemi_tue.connect(_on_ennemi_tue)
	Evenements.heros_blesse.connect(_on_heros_blesse)
	Evenements.zone_changee.connect(_on_zone_changee)
	Evenements.boss_apparu.connect(_on_boss_apparu)
	Evenements.boss_vaincu.connect(_on_boss_vaincu)


## Joue un bruitage. `position` : l'endroit d'où il vient (rien = partout,
## pour les sons du héros). `volume` : en décibels, 0 = tel quel.
func jouer(nom: String, position: Variant = null, volume: float = 0.0) -> void:
	if not est_actif or not _bruitages.has(nom):
		return
	var variantes: Array = _bruitages[nom]
	var son: AudioStream = variantes[randi() % variantes.size()]
	var hauteur: float = 1.0 + randf_range(-VARIATION_DE_HAUTEUR, VARIATION_DE_HAUTEUR)
	if position == null:
		var lecteur := AudioStreamPlayer.new()
		lecteur.stream = son
		lecteur.volume_db = volume + VOLUME_DES_BRUITAGES
		lecteur.pitch_scale = hauteur
		add_child(lecteur)
		lecteur.finished.connect(lecteur.queue_free)
		lecteur.play()
	else:
		var lecteur := AudioStreamPlayer3D.new()
		lecteur.stream = son
		lecteur.volume_db = volume + VOLUME_DES_BRUITAGES
		lecteur.pitch_scale = hauteur
		lecteur.max_distance = DISTANCE_MAX
		add_child(lecteur)
		lecteur.global_position = position
		lecteur.finished.connect(lecteur.queue_free)
		lecteur.play()


## Change de musique en fondu. "" = plus de musique.
func jouer_musique(nom: String) -> void:
	if nom == _musique_en_cours:
		return
	_musique_en_cours = nom
	# L'ancienne musique s'éteint doucement, puis son lecteur est supprimé.
	if _lecteur_de_musique != null:
		var ancien: AudioStreamPlayer = _lecteur_de_musique
		var fondu: Tween = create_tween()
		fondu.tween_property(ancien, "volume_db", VOLUME_SILENCE, DUREE_DU_FONDU)
		fondu.tween_callback(ancien.queue_free)
		_lecteur_de_musique = null
	if nom == "" or not est_actif:
		return
	var musique: AudioStream = _charger_musique(nom)
	if musique == null:
		return
	_lecteur_de_musique = AudioStreamPlayer.new()
	_lecteur_de_musique.stream = musique
	_lecteur_de_musique.volume_db = VOLUME_SILENCE
	add_child(_lecteur_de_musique)
	_lecteur_de_musique.play()
	create_tween().tween_property(_lecteur_de_musique, "volume_db", VOLUME_MUSIQUE, DUREE_DU_FONDU)


## Vrai si la musique `nom` existe (en .ogg ou en .mp3).
func musique_existe(nom: String) -> bool:
	return ResourceLoader.exists(DOSSIER_MUSIQUE + nom + ".ogg") \
			or ResourceLoader.exists(DOSSIER_MUSIQUE + nom + ".mp3")


# Une musique en .ogg (fabriquée par le jeu) ou en .mp3 (posée à la main,
# par exemple faite avec Suno), qui tourne en boucle.
func _charger_musique(nom: String) -> AudioStream:
	for extension: String in [".ogg", ".mp3"]:
		var chemin: String = DOSSIER_MUSIQUE + nom + extension
		if ResourceLoader.exists(chemin):
			var musique: AudioStream = load(chemin)
			if musique is AudioStreamOggVorbis:
				(musique as AudioStreamOggVorbis).loop = true
			elif musique is AudioStreamMP3:
				(musique as AudioStreamMP3).loop = true
			return musique
	push_warning("Musique introuvable : " + nom)
	return null


# Range tous les fichiers .wav du dossier par nom, sans leur numéro.
func _charger_les_bruitages() -> void:
	for fichier: String in DirAccess.get_files_at(DOSSIER_SONS):
		# Dans le jeu exporté, les fichiers s'appellent « epee_1.wav.import ».
		fichier = fichier.trim_suffix(".import")
		if not fichier.ends_with(".wav"):
			continue
		var nom: String = fichier.trim_suffix(".wav")
		var numero: int = nom.rfind("_")
		if numero >= 0 and nom.substr(numero + 1).is_valid_int():
			nom = nom.substr(0, numero)
		var son: AudioStream = load(DOSSIER_SONS + fichier)
		if not _bruitages.has(nom):
			_bruitages[nom] = []
		if not _bruitages[nom].has(son):
			_bruitages[nom].append(son)


# --- Ce que le jeu annonce --------------------------------------------------

func _on_coup_porte(coup: Coup, cible: Node3D) -> void:
	if coup.est_sans_reaction:
		return   # Un saignement ne fait pas de bruit.
	var est_gros: bool = coup.est_critique or coup.est_contre or coup.etourdissement > 0.0
	jouer("impact_lourd" if est_gros else "impact", cible.global_position)
	if coup.est_contre:
		jouer("bouclier")


func _on_ennemi_tue(ennemi: Ennemi) -> void:
	jouer("creature_mort", ennemi.global_position)


func _on_heros_blesse(coup: Coup) -> void:
	var est_jete_au_sol: bool = coup.degats >= Heros.DEGATS_COUP_LOURD or coup.est_imparable
	jouer("heros_chute" if est_jete_au_sol else "heros_blesse")


func _on_zone_changee(zone: Node3D) -> void:
	if _a_deja_change_de_zone:
		jouer("portail_entree", null, -6.0)   # Pas au lancement du jeu : on n'a pris aucun portail.
	_a_deja_change_de_zone = true
	_musique_de_la_zone = MUSIQUES.get(String(zone.name), "")
	jouer_musique(_musique_de_la_zone)


func _on_boss_apparu(nom: String, _titre: String, _points_max: int) -> void:
	var la_sienne: String = MUSIQUES_DE_BOSS.get(nom, "")
	jouer_musique(la_sienne if la_sienne != "" and musique_existe(la_sienne) else MUSIQUE_DE_BOSS)


func _on_boss_vaincu() -> void:
	jouer_musique(_musique_de_la_zone)
