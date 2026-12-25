extends Node3D
class_name RonceSemee
## RonceSemee : un buisson de ronces qui jaillit du sol (le Semeur, le Jardinier).
##
## 1. Un cercle rouge se remplit au sol (`ZoneDanger`) : où, et quand.
## 2. Les ronces jaillissent : ce coup-là fait mal et repousse.
## 3. Elles restent quelques secondes. Les traverser pique, à chaque instant.
## Quand celui qui les a semées meurt, elles se dessèchent aussitôt (`faner`).

const SCENE_ZONE: PackedScene = preload("res://scenes/effets/zone_danger/zone_danger.tscn")
const MODELE: PackedScene = preload("res://assets/modeles/monstres/ronce_semee.glb")
## Le rayon du cercle, pour un modèle à sa taille normale.
const RAYON: float = 1.25
## Le corps du héros a lui-même une épaisseur : on touche un peu moins loin.
const MARGE: float = 0.25
const DUREE_JAILLIR: float = 0.13
const DUREE_FANER: float = 0.7
const RECUL: float = 5.0
const PIQURE: float = 0.35
const ENTRE_DEUX_PIQURES: float = 0.8

var _degats: int = 1
var _semeur: Node3D = null
var _nom: StringName = &""
var _annonce: float = 0.8
var _duree: float = 6.0
var _taille: float = 1.0
var _temps: float = 0.0
var _prochaine_piqure: float = 0.0
var _a_jailli: bool = false
var _fane: bool = false
var _modele: Node3D = null


## Sème un buisson à `place` (au sol). Il jaillit dans `annonce` secondes et reste
## `duree` secondes.
static func semer(parent: Node, place: Vector3, degats: int, semeur: Node3D, nom: StringName, annonce: float = 0.8,
		duree: float = 6.0, taille: float = 1.0) -> RonceSemee:
	var ronce := RonceSemee.new()
	ronce._degats = degats
	ronce._semeur = semeur
	ronce._nom = nom
	ronce._annonce = annonce
	ronce._duree = duree
	ronce._taille = taille
	parent.add_child(ronce)
	ronce.global_position = place
	return ronce


func _ready() -> void:
	_modele = MODELE.instantiate()
	add_child(_modele)
	MatieresRonciere.habiller_une_bete(_modele)
	_modele.rotation.y = randf() * TAU
	_modele.scale = Vector3(_taille, 0.01, _taille)
	_modele.visible = false
	var zone: ZoneDanger = SCENE_ZONE.instantiate()
	add_child(zone)
	zone.montrer_cercle(RAYON * _taille, _annonce)


func _physics_process(delta: float) -> void:
	_temps += delta
	if _fane:
		return
	if not _a_jailli:
		if _temps >= _annonce:
			_jaillir()
		return
	if _temps >= _annonce + _duree:
		faner()
	elif _temps >= _prochaine_piqure:
		if _toucher(maxi(1, roundi(_degats * PIQURE)), 1.5):
			_prochaine_piqure = _temps + ENTRE_DEUX_PIQURES


## Elle sèche et rentre sous terre.
func faner() -> void:
	if _fane:
		return
	_fane = true
	if not _a_jailli:
		queue_free()
		return
	var chute: Tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	chute.tween_property(_modele, "scale", Vector3(_taille * 0.7, 0.01, _taille * 0.7), DUREE_FANER)
	chute.tween_callback(queue_free)


func _jaillir() -> void:
	_a_jailli = true
	_prochaine_piqure = _temps + ENTRE_DEUX_PIQURES
	_modele.visible = true
	var montee: Tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	montee.tween_property(_modele, "scale", Vector3.ONE * _taille, DUREE_JAILLIR)
	Sons.jouer("ronces_jaillissent", global_position)
	EclatsDeTerre.lancer(get_parent(), global_position, 0.6 * _taille)
	_toucher(_degats, RECUL)


func _toucher(degats: int, recul: float) -> bool:
	var a_touche: bool = false
	for touche: Node3D in ZonesTouche.cercle(get_world_3d(), global_position, RAYON * _taille - MARGE, ZonesTouche.MASQUE_HEROS):
		if not touche.has_method("recevoir_coup"):
			continue
		a_touche = true
		var coup := Coup.new()
		coup.degats = degats
		var dehors: Vector3 = (touche.global_position - global_position) * Vector3(1, 0, 1)
		coup.direction = dehors.normalized() if dehors.length() > 0.05 else Vector3.FORWARD
		coup.force_recul = recul
		coup.attaquant = self
		coup.nom = _nom
		touche.recevoir_coup(coup)
	return a_touche
