extends Node
## MesureImages : mesure le temps de chaque image du vrai jeu, et surtout les
## « à-coups » (une image beaucoup plus longue que les autres).
##
## Ce qu'elle fait, dans l'ordre :
##   1. la ville, 6 s sans rien toucher ;
##   2. l'arène : les créatures sortent du portail, puis on les tue une par une
##      (une par seconde) ; on note la pire image dans la demi-seconde qui suit
##      chaque mort ;
##   3. s'il y a des objets cassables dans la ville, on en casse quelques-uns
##      de la même façon ;
##   4. le château : l'entrée, le colimaçon, le hall, la cinématique du boss
##      et le début du combat.
## Lancer EN FENÊTRE (la carte graphique doit vraiment dessiner) :
##     godot --path . res://scenes/outils/mesure_images/mesure_images.tscn
## Une image de plus de 20 ms se voit à l'œil (moins de 50 images/s).

const ARENE: String = "res://scenes/zones/arene_test/arene_test.tscn"
const VILLE: String = "res://scenes/zones/ville_accueil/ville_accueil.tscn"
const CHATEAU: String = "res://scenes/zones/chateau/chateau.tscn"

var _durees: Array[float] = []   # Le temps de chaque image, en ms.
var _avant: int = 0
var _note: bool = false


func _process(_delta: float) -> void:
	var maintenant: int = Time.get_ticks_usec()
	if _note and _avant > 0:
		_durees.append((maintenant - _avant) / 1000.0)
	_avant = maintenant


func _ready() -> void:
	Heros.renait_tout_seul = true   # sans l'écran de défaite
	var jeu: Node = (load("res://scenes/principal/principal.tscn") as PackedScene).instantiate()
	add_child(jeu)
	await _attendre(3.0)
	print("[mesure] ville, sans rien faire : ", await _periode(6.0))
	var objets: Array[Node] = get_tree().get_nodes_in_group(&"objets_physiques")
	var casses: Array[float] = []
	for objet: Node in objets.slice(0, 6):
		if objet.has_method("casser") and objet.est_cassable():
			_durees.clear()
			_note = true
			objet.casser(Vector3.RIGHT)
			await _attendre(0.5)
			_note = false
			casses.append(_durees.max())
			await _attendre(0.5)
	if not casses.is_empty():
		print("[mesure] objets cassés : pire image après chaque casse (ms) : ", _arrondir(casses))
	Partie.changer_zone(ARENE)
	await _attendre(5.0)
	print("[mesure] arène, créatures en jeu : ", await _periode(4.0))
	var morts: Array[float] = []
	for _essai: int in 8:
		var cible: Ennemi = null
		for ennemi: Node in get_tree().get_nodes_in_group(&"ennemis"):
			if ennemi is Ennemi and not ennemi.est_mort:
				cible = ennemi
				break
		if cible == null:
			await _attendre(1.0)
			continue
		var coup: Coup = Coup.new()
		coup.degats = 9999
		coup.direction = Vector3.FORWARD
		_durees.clear()
		_note = true
		cible.recevoir_coup(coup)
		await _attendre(0.6)
		_note = false
		morts.append(_durees.max())
		await _attendre(0.6)
	print("[mesure] créatures tuées : pire image après chaque mort (ms) : ", _arrondir(morts))
	await _attendre(2.5)   # Elles disparaissent (rétrécissent) 1,4 s après la mort.
	# Le château : l'entrée, le colimaçon, le hall, puis le combat du boss.
	Partie.changer_zone(CHATEAU)
	await _attendre(3.0)
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	print("[mesure] château, à l'entrée : ", await _periode(4.0))
	heros.teleporter(Vector3(1.5, 2.0, -97.5), Vector3.FORWARD)
	await _attendre(1.0)
	print("[mesure] château, colimaçon : ", await _periode(4.0))
	heros.teleporter(Vector3(0.0, 0.5, -40.0), Vector3.FORWARD)
	await _attendre(1.0)
	print("[mesure] château, hall : ", await _periode(4.0))
	var chateau: Chateau = null
	for noeud: Node in get_tree().root.find_children("*", "Node3D", true, false):
		if noeud is Chateau:
			chateau = noeud
	heros.teleporter(Vector3(0.0, 0.2, -146.0), Vector3.FORWARD)
	await _attendre(0.5)
	chateau._on_seuil_du_trone_franchi(heros)
	print("[mesure] cinématique du boss : ", await _periode(22.0))
	print("[mesure] combat du boss : ", await _periode(6.0))
	get_tree().quit()


# Moyenne et pire image sur une période.
func _periode(duree: float) -> String:
	_durees.clear()
	_note = true
	await _attendre(duree)
	_note = false
	var total: float = 0.0
	var pics: PackedStringArray = PackedStringArray()
	for d: float in _durees:
		total += d
		if d > 20.0:
			pics.append("%.1f s : %.0f ms" % [total / 1000.0, d])
	var texte: String = "%.0f images/s en moyenne, pire image %.1f ms" % [1000.0 * _durees.size() / maxf(total, 0.001), _durees.max()]
	if not pics.is_empty():
		texte += " (images de plus de 20 ms à : " + ", ".join(pics) + ")"
	return texte


func _attendre(secondes: float) -> void:
	await get_tree().create_timer(secondes).timeout


func _arrondir(liste: Array[float]) -> Array:
	return liste.map(func(v: float) -> float: return snappedf(v, 0.1))
