extends Node
## Sons : joue les bruitages, les ambiances et la musique. Autoload (accessible partout).
##
## Pour jouer un bruitage : `Sons.jouer("epee")`. S'il vient d'un endroit du
## décor (une créature, un portail), on donne sa position et on l'entend de
## ce côté-là, plus ou moins fort et plus ou moins étouffé selon la distance :
## `Sons.jouer("creature_mort", global_position)`.
##
## LES FICHIERS. Les vrais bruitages, enregistrés avec ElevenLabs, sont dans
## `assets/sons/elevenlabs/` (voir son LISEZMOI). Les anciens, fabriqués par le
## calcul (`assets/sons/fabrication/fabriquer_sons.py`), restent dans
## `assets/sons/` : ils servent seulement pour un son qui n'a pas encore de
## version ElevenLabs. Un son peut avoir des variantes (`epee_1`, `epee_2`...) :
## une est tirée au hasard, jamais la même deux fois de suite, avec une hauteur
## (± 4 %) et un volume (± 1,5 dB) qui changent un tout petit peu.
##
## LES MATIÈRES. Un coup sur une armure (garde maudit, boss) sonne comme du
## métal (`impact_armure`) ; sur une créature d'os et de cristal, `impact`. Les
## pas du héros sonnent sur la pierre (`pas`), ou sur les pavés en ville
## (`pas_paves`).
##
## L'ÉCHO DU LIEU. Les bruitages passent par le bus « Effets », dont la
## réverbération change selon l'endroit (LIEUX) : courte et sèche en ville,
## longue dans le grand hall et la salle du trône, très longue et sombre dans la
## crypte et la tour. Les ambiances (bus « Ambiances ») ne passent pas par
## l'écho.
##
## LES AMBIANCES. Des sons en boucle, en fondu de 1,5 s quand on change de lieu
## (AMBIANCES) : le vent dans les ruines, la crypte, la foule et les oiseaux en
## ville. Les torches, la fontaine, la forge et les portails ont leur propre son
## en 3D, posé par leur scène.
##
## LE MIXAGE. Sur les gros coups, la musique baisse un instant (4 dB, 0,3 s)
## pour laisser passer le choc. Un limiteur sur le bus principal empêche toute
## saturation (−1 dB).
##
## La musique dépend de la zone (MUSIQUES) et change en fondu. Une zone qui a une
## fonction `musique()` choisit elle-même la sienne (Brumefer et
## Vertombre, selon leur visage). Un boss impose sa musique tant qu'il est debout. Beaucoup de sons partent tout seuls : ce
## script écoute les annonces d'`Evenements`.
##
## TOUT EST LU AU LANCEMENT. Les bruitages, les boucles et les musiques sont
## chargés une fois, dans `_ready`, et gardés. Avant, la musique du boss
## (4,5 Mo) était lue sur le disque à la seconde où le combat commençait :
## l'image se figeait 20 à 30 ms. Un son se joue maintenant sans rien lire.

const DOSSIER_SONS: String = "res://assets/sons/"
const DOSSIER_NOUVEAUX_SONS: String = "res://assets/sons/elevenlabs/"
const DOSSIER_MUSIQUE: String = "res://assets/musique/"
## Le volume de la musique, en décibels (0 = tel quel, -80 = silence).
const VOLUME_MUSIQUE: float = -13.0
## La musique d'un boss est un peu plus forte (elle était trop discrète).
const MONTEE_MUSIQUE_DE_BOSS: float = 5.0
const VOLUME_SILENCE: float = -60.0
## Tous les bruitages sont baissés d'autant, pour ne jamais saturer quand
## plusieurs partent en même temps.
const VOLUME_DES_BRUITAGES: float = -6.0
const VOLUME_DES_AMBIANCES: float = -14.0
const DUREE_DU_FONDU: float = 1.5
## Quelle musique pour quelle zone (le nom du premier nœud de la zone).
const MUSIQUES: Dictionary = {
	"VilleAccueil": "cour",
	"SalleTest": "cour",
	"AreneTest": "combat",
	"DonjonVille": "donjon",
	"Chateau": "donjon",
	"Brumefer": "brumefer_eteinte",
	"Vertombre": "vertombre_etouffee",
	"Mine": "mine_exploration",
	"Ronciere": "ronciere_exploration",
}
const MUSIQUE_DE_BOSS: String = "combat"
## Les musiques faites avec Suno remplacent celles du calcul dès que leur
## fichier est posé dans assets/musique/ : celle d'avant → celle faite avec Suno.
const MUSIQUES_SUNO: Dictionary = {
	"donjon": "chateau_exploration",
}
## Dans un donjon, quand les herses d'une salle tombent, la musique passe à
## celle du combat, puis revient quand la salle est nettoyée.
const MUSIQUE_DE_SALLE: String = "chateau_combat"
const MUSIQUE_DE_SALLE_SANS_SUNO: String = "combat"
## La musique de combat propre à un donjon (le nom du premier nœud de la zone).
const MUSIQUES_DE_SALLE: Dictionary = {
	"Mine": "mine_combat",
}
## La musique propre à un boss (son nom affiché), si son fichier existe dans
## assets/musique/ (.ogg ou .mp3). Sinon, c'est MUSIQUE_DE_BOSS.
const MUSIQUES_DE_BOSS: Dictionary = {
	"Chevalier du Néant": "boss_chevalier",
	"Contremaître": "boss_contremaitre",
	"Jardinier": "boss_jardinier",
}
## Les petites différences d'une fois sur l'autre.
const VARIATION_DE_HAUTEUR: float = 0.04
const VARIATION_DE_VOLUME: float = 1.5
## Les sons du décor : au-delà de cette distance, on ne les entend plus ; plus
## loin, plus étouffés (les aigus partent).
const DISTANCE_MAX: float = 40.0
const TAILLE_DU_SON: float = 3.0
const AIGUS_AU_LOIN: float = 4500.0

## Les bus du mixage (créés au lancement s'ils n'existent pas).
const BUS_EFFETS: StringName = &"Effets"
const BUS_AMBIANCES: StringName = &"Ambiances"
const BUS_MUSIQUE: StringName = &"Musique"
## Le limiteur du bus principal : jamais au-dessus de −1 dB.
const PLAFOND_DU_LIMITEUR: float = -1.0
## Les gros coups font baisser la musique un instant.
const SONS_QUI_COUVRENT_LA_MUSIQUE: Array[String] = ["impact_lourd", "onde_neant", "porte_claque", "heros_chute"]
const BAISSE_DE_LA_MUSIQUE: float = -4.0
const DUREE_DE_LA_BAISSE: float = 0.3

## L'écho de chaque lieu : taille de la pièce, amorti (les aigus se perdent),
## part d'écho, retard avant l'écho (ms).
const LIEUX: Dictionary = {
	&"dehors": {"salle": 0.25, "amorti": 0.55, "echo": 0.06, "retard": 10.0},
	&"cour": {"salle": 0.45, "amorti": 0.5, "echo": 0.12, "retard": 18.0},
	&"grande_salle": {"salle": 0.8, "amorti": 0.45, "echo": 0.24, "retard": 30.0},
	&"crypte": {"salle": 0.95, "amorti": 0.85, "echo": 0.34, "retard": 45.0},
}
## Les ambiances de chaque lieu (des sons en boucle, sans écho).
const AMBIANCES: Dictionary = {
	# La ville a ses propres ambiances, posées dans sa scène (foule, oiseaux,
	# forge, fontaine) : la tempête du portail les fait taire.
	&"dehors": ["vent_ruines_boucle"],
	&"cour": ["vent_ruines_boucle"],
	&"grande_salle": ["vent_ruines_boucle"],
	&"crypte": ["crypte_boucle"],
}
## À quelle fréquence on regarde où est le héros (pour l'écho et l'ambiance).
const INTERVALLE_DU_LIEU: float = 0.5

## Mettre à faux pour couper tous les bruitages et la musique.
var est_actif: bool = true

# Les bruitages rangés par nom : "epee" -> [epee_1, epee_2, epee_3].
var _bruitages: Dictionary = {}
# Les sons en boucle ("torche_boucle") et les musiques ("combat"), par nom.
var _boucles: Dictionary = {}
var _musiques: Dictionary = {}
# La dernière variante jouée de chaque son (pour ne pas la rejouer tout de suite).
var _derniere_variante: Dictionary = {}
var _musique_de_la_zone: String = ""
var _musique_en_cours: String = ""
var _lecteur_de_musique: AudioStreamPlayer = null
var _a_deja_change_de_zone: bool = false
var _zone: String = ""
var _lieu: StringName = &""
var _ambiances: Dictionary = {}       # nom -> AudioStreamPlayer qui tourne
var _temps_avant_lieu: float = 0.0
var _echo: AudioEffectReverb = null
var _baisse: Tween = null


func _ready() -> void:
	# Les sons continuent pendant un arrêt sur image.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_creer_les_bus()
	_charger_les_bruitages()
	_charger_les_musiques()
	Evenements.coup_porte.connect(_on_coup_porte)
	Evenements.ennemi_tue.connect(_on_ennemi_tue)
	Evenements.heros_blesse.connect(_on_heros_blesse)
	Evenements.zone_changee.connect(_on_zone_changee)
	Evenements.boss_apparu.connect(_on_boss_apparu)
	Evenements.boss_vaincu.connect(_on_boss_vaincu)


func _process(delta: float) -> void:
	_temps_avant_lieu -= delta
	if _temps_avant_lieu > 0.0:
		return
	_temps_avant_lieu = INTERVALLE_DU_LIEU
	var lieu: StringName = _lieu_du_heros()
	if lieu != _lieu:
		_lieu = lieu
		_regler_l_echo(lieu)
		_changer_d_ambiance(AMBIANCES.get(lieu, []))


## Joue un bruitage. `position` : l'endroit d'où il vient (rien = partout,
## pour les sons du héros). `volume` : en décibels, 0 = tel quel.
func jouer(nom: String, position: Variant = null, volume: float = 0.0) -> void:
	if nom == "pas" and _zone == "VilleAccueil" and _bruitages.has("pas_paves"):
		nom = "pas_paves"   # en ville, on marche sur des pavés
	if not est_actif or not _bruitages.has(nom):
		return
	var son: AudioStream = _choisir_une_variante(nom)
	var hauteur: float = 1.0 + randf_range(-VARIATION_DE_HAUTEUR, VARIATION_DE_HAUTEUR)
	var force: float = volume + VOLUME_DES_BRUITAGES + randf_range(-VARIATION_DE_VOLUME, VARIATION_DE_VOLUME)
	if nom in SONS_QUI_COUVRENT_LA_MUSIQUE:
		_baisser_la_musique()
	if position == null:
		var lecteur := AudioStreamPlayer.new()
		lecteur.stream = son
		lecteur.volume_db = force
		lecteur.pitch_scale = hauteur
		lecteur.bus = BUS_EFFETS
		add_child(lecteur)
		lecteur.finished.connect(lecteur.queue_free)
		lecteur.play()
	else:
		var lecteur: AudioStreamPlayer3D = creer_un_son_3d(son, force)
		lecteur.pitch_scale = hauteur
		add_child(lecteur)
		lecteur.global_position = position
		lecteur.finished.connect(lecteur.queue_free)
		lecteur.play()


## Un lecteur de son en 3D réglé comme tous les sons du monde (distance,
## aigus étouffés au loin, écho du lieu). Il n'est pas encore accroché.
func creer_un_son_3d(son: AudioStream, volume: float = 0.0, distance_max: float = DISTANCE_MAX) -> AudioStreamPlayer3D:
	var lecteur := AudioStreamPlayer3D.new()
	lecteur.stream = son
	lecteur.volume_db = volume
	lecteur.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	lecteur.unit_size = TAILLE_DU_SON
	lecteur.max_distance = distance_max
	lecteur.attenuation_filter_cutoff_hz = AIGUS_AU_LOIN
	lecteur.attenuation_filter_db = -18.0
	lecteur.bus = BUS_EFFETS
	return lecteur


## Une boucle d'ambiance (`torche_boucle`, `eau_fontaine_boucle`...), prête à
## être posée en 3D dans le décor. Rend null si le son n'existe pas.
func boucle(nom: String) -> AudioStream:
	return _boucles.get(nom)


## Change de musique en fondu. "" = plus de musique.
func jouer_musique(nom: String, en_plus: float = 0.0) -> void:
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
	if not musique_existe(nom):
		push_warning("Musique introuvable : " + nom)
		return
	var musique: AudioStream = _musiques[nom]
	_lecteur_de_musique = AudioStreamPlayer.new()
	_lecteur_de_musique.stream = musique
	_lecteur_de_musique.volume_db = VOLUME_SILENCE
	_lecteur_de_musique.bus = BUS_MUSIQUE
	add_child(_lecteur_de_musique)
	_lecteur_de_musique.play()
	create_tween().tween_property(_lecteur_de_musique, "volume_db", VOLUME_MUSIQUE + en_plus, DUREE_DU_FONDU)


## Le combat d'une salle de donjon commence (`commence` vrai) ou se termine :
## la musique passe à celle du combat, puis revient à celle de la zone.
func combat_de_salle(commence: bool) -> void:
	if not commence:
		jouer_musique(_musique_de_la_zone)
		return
	var la_sienne: String = MUSIQUES_DE_SALLE.get(_zone, MUSIQUE_DE_SALLE)
	jouer_musique(la_sienne if musique_existe(la_sienne) else MUSIQUE_DE_SALLE_SANS_SUNO)


## Vrai si la musique `nom` existe (en .ogg ou en .mp3).
func musique_existe(nom: String) -> bool:
	return _musiques.has(nom)


# --- Le rangement des sons --------------------------------------------------

# Range les sons par nom, sans leur numéro. Un nom qui existe en version
# ElevenLabs remplace l'ancien son fabriqué par le calcul.
func _charger_les_bruitages() -> void:
	var anciens: Dictionary = _lire_le_dossier(DOSSIER_SONS, ".wav")
	var nouveaux: Dictionary = _lire_le_dossier(DOSSIER_NOUVEAUX_SONS, ".ogg")
	_bruitages = anciens
	for nom: String in nouveaux:
		if not nom.ends_with("_boucle"):
			_bruitages[nom] = nouveaux[nom]
	# Les boucles : celle d'ElevenLabs remplace l'ancienne, elle aussi.
	var sons_en_ogg: Dictionary = _lire_le_dossier(DOSSIER_SONS, ".ogg")
	sons_en_ogg.merge(nouveaux, true)
	for nom: String in sons_en_ogg:
		if nom.ends_with("_boucle"):
			_boucles[nom] = _mettre_en_boucle(sons_en_ogg[nom][0])


# Les musiques, en .ogg (fabriquées par le jeu) ou en .mp3 (posées à la main,
# par exemple faites avec Suno). Un nom qui existe dans les deux : le .ogg gagne.
func _charger_les_musiques() -> void:
	for extension: String in [".mp3", ".ogg"]:
		for fichier: String in DirAccess.get_files_at(DOSSIER_MUSIQUE):
			# Dans le jeu exporté, les fichiers s'appellent « combat.ogg.import ».
			fichier = fichier.trim_suffix(".import")
			if fichier.ends_with(extension):
				_musiques[fichier.trim_suffix(extension)] = _mettre_en_boucle(load(DOSSIER_MUSIQUE + fichier))


# Règle un son pour qu'il recommence sans fin.
func _mettre_en_boucle(son: AudioStream) -> AudioStream:
	if son is AudioStreamOggVorbis:
		(son as AudioStreamOggVorbis).loop = true
	elif son is AudioStreamMP3:
		(son as AudioStreamMP3).loop = true
	return son


func _lire_le_dossier(dossier: String, extension: String) -> Dictionary:
	var sons: Dictionary = {}
	if not DirAccess.dir_exists_absolute(dossier):
		return sons
	for fichier: String in DirAccess.get_files_at(dossier):
		# Dans le jeu exporté, les fichiers s'appellent « epee_1.wav.import ».
		fichier = fichier.trim_suffix(".import")
		if not fichier.ends_with(extension):
			continue
		var nom: String = fichier.trim_suffix(extension)
		var numero: int = nom.rfind("_")
		if numero >= 0 and nom.substr(numero + 1).is_valid_int():
			nom = nom.substr(0, numero)
		var son: AudioStream = load(dossier + fichier)
		if not sons.has(nom):
			sons[nom] = []
		if not sons[nom].has(son):
			sons[nom].append(son)
	return sons


# Une variante au hasard, mais jamais la même que la dernière fois.
func _choisir_une_variante(nom: String) -> AudioStream:
	var variantes: Array = _bruitages[nom]
	if variantes.size() == 1:
		return variantes[0]
	var numero: int = randi() % variantes.size()
	if numero == _derniere_variante.get(nom, -1):
		numero = (numero + 1 + randi() % (variantes.size() - 1)) % variantes.size()
	_derniere_variante[nom] = numero
	return variantes[numero]


# --- Le mixage ---------------------------------------------------------------

func _creer_les_bus() -> void:
	for nom: StringName in [BUS_EFFETS, BUS_AMBIANCES, BUS_MUSIQUE]:
		if AudioServer.get_bus_index(nom) == -1:
			AudioServer.add_bus()
			var index: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, nom)
			AudioServer.set_bus_send(index, &"Master")
	var effets: int = AudioServer.get_bus_index(BUS_EFFETS)
	if AudioServer.get_bus_effect_count(effets) == 0:
		_echo = AudioEffectReverb.new()
		AudioServer.add_bus_effect(effets, _echo)
	else:
		_echo = AudioServer.get_bus_effect(effets, 0) as AudioEffectReverb
	_regler_l_echo(&"dehors")
	var principal: int = AudioServer.get_bus_index(&"Master")
	if AudioServer.get_bus_effect_count(principal) == 0:
		var limiteur := AudioEffectHardLimiter.new()
		limiteur.ceiling_db = PLAFOND_DU_LIMITEUR
		AudioServer.add_bus_effect(principal, limiteur)


func _regler_l_echo(lieu: StringName) -> void:
	if _echo == null:
		return
	var reglage: Dictionary = LIEUX.get(lieu, LIEUX[&"dehors"])
	_echo.room_size = reglage["salle"]
	_echo.damping = reglage["amorti"]
	_echo.wet = reglage["echo"]
	_echo.dry = 1.0
	_echo.predelay_msec = reglage["retard"]
	_echo.spread = 0.8
	_echo.hipass = 0.15


# La musique baisse un instant pour laisser passer un gros choc.
func _baisser_la_musique() -> void:
	var musique: int = AudioServer.get_bus_index(BUS_MUSIQUE)
	if musique == -1:
		return
	if _baisse != null:
		_baisse.kill()
	AudioServer.set_bus_volume_db(musique, BAISSE_DE_LA_MUSIQUE)
	_baisse = create_tween()
	_baisse.tween_interval(DUREE_DE_LA_BAISSE)
	_baisse.tween_method(func(db: float) -> void: AudioServer.set_bus_volume_db(musique, db),
			BAISSE_DE_LA_MUSIQUE, 0.0, DUREE_DE_LA_BAISSE)


# --- Les lieux et les ambiances -----------------------------------------------

# Où est le héros : en ville, dehors, dans une cour, une grande salle ou une
# crypte (la mine sonne pareil). Pour le château, on regarde sa position (voir le plan dans
# ARCHITECTURE.md, section 16).
func _lieu_du_heros() -> StringName:
	if _zone == "VilleAccueil":
		return &"ville"
	if _zone == "Mine":
		return &"crypte"                       # sous la terre, tout résonne
	if _zone != "Chateau":
		return &"dehors"
	var heros: Node3D = get_tree().get_first_node_in_group(&"heros") as Node3D
	if heros == null:
		return &"dehors"
	var p: Vector3 = heros.global_position
	if p.z > 0.0:
		return &"dehors"                       # l'approche et le pont
	if p.z > -31.0:
		return &"cour"
	if p.y < -0.5 or (p.z < -93.5 and p.z > -129.0):
		return &"crypte"                       # la tour en colimaçon et la crypte
	return &"grande_salle"                     # le hall, la galerie, le trône


# Les boucles du nouveau lieu montent en fondu, les autres s'éteignent.
func _changer_d_ambiance(noms: Array) -> void:
	for nom: String in _ambiances.keys():
		if nom in noms:
			continue
		var ancien: AudioStreamPlayer = _ambiances[nom]
		_ambiances.erase(nom)
		var fondu: Tween = create_tween()
		fondu.tween_property(ancien, "volume_db", VOLUME_SILENCE, DUREE_DU_FONDU)
		fondu.tween_callback(ancien.queue_free)
	if not est_actif:
		return
	for nom: String in noms:
		if _ambiances.has(nom):
			continue
		var son: AudioStream = boucle(nom)
		if son == null:
			continue
		var lecteur := AudioStreamPlayer.new()
		lecteur.stream = son
		lecteur.volume_db = VOLUME_SILENCE
		lecteur.bus = BUS_AMBIANCES
		add_child(lecteur)
		lecteur.play(randf() * son.get_length())
		create_tween().tween_property(lecteur, "volume_db", VOLUME_DES_AMBIANCES, DUREE_DU_FONDU)
		_ambiances[nom] = lecteur


# --- Ce que le jeu annonce --------------------------------------------------

func _on_coup_porte(coup: Coup, cible: Node3D) -> void:
	if coup.est_sans_reaction or coup.est_une_fleche:
		return   # Un saignement ne fait pas de bruit ; une flèche joue le sien.
	var est_gros: bool = coup.est_critique or coup.est_contre or coup.etourdissement > 0.0
	var en_armure: bool = cible is Boss or cible is GardeMaudite
	var nom: String = "impact_lourd" if est_gros else ("impact_armure" if en_armure else "impact")
	jouer(nom, cible.global_position)
	if est_gros and en_armure:
		jouer("impact_armure", cible.global_position, -4.0)   # le fer sonne sous le gros coup
	if coup.est_contre:
		jouer("bouclier")


func _on_ennemi_tue(ennemi: Ennemi) -> void:
	jouer("creature_mort", ennemi.global_position)


func _on_heros_blesse(coup: Coup) -> void:
	var est_jete_au_sol: bool = coup.degats >= Heros.DEGATS_COUP_LOURD or coup.est_imparable
	jouer("heros_chute" if est_jete_au_sol else "heros_blesse")


func _on_zone_changee(zone: Node3D) -> void:
	if _a_deja_change_de_zone and not Partie.est_une_reprise:
		jouer("portail_entree", null, -6.0)   # Pas au lancement du jeu : on n'a pris aucun portail.
	_a_deja_change_de_zone = true
	_zone = String(zone.name)
	_temps_avant_lieu = 0.0
	_musique_de_la_zone = MUSIQUES.get(_zone, "")
	# Une zone qui change de visage (Brumefer, Vertombre) choisit elle-même sa musique.
	if zone.has_method(&"musique"):
		_musique_de_la_zone = zone.call(&"musique")
	var suno: String = MUSIQUES_SUNO.get(_musique_de_la_zone, "")
	if suno != "" and musique_existe(suno):
		_musique_de_la_zone = suno
	jouer_musique(_musique_de_la_zone)


func _on_boss_apparu(nom: String, _titre: String, _points_max: int) -> void:
	var la_sienne: String = MUSIQUES_DE_BOSS.get(nom, "")
	jouer_musique(la_sienne if la_sienne != "" and musique_existe(la_sienne) else MUSIQUE_DE_BOSS,
			MONTEE_MUSIQUE_DE_BOSS)


func _on_boss_vaincu() -> void:
	jouer_musique(_musique_de_la_zone)
