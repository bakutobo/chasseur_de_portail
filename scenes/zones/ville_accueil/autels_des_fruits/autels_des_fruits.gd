extends Node3D
class_name AutelsDesFruits
## AutelsDesFruits : le petit cercle d'autels de la ville, un par fruit de
## pouvoir. C'est là qu'on change de fruit avant de repartir.
##
## Un autel reste vide (un socle de pierre, rien d'autre) tant que le fruit
## n'est pas sorti d'un coffre (voir `Partie.fruits_trouves`). Ensuite le fruit
## y flotte : « [G] Manger ». Le héros n'en porte qu'un à la fois : l'autel du
## fruit qu'il porte est vide, et le fruit y revient dès qu'il en prend un autre.
##
## Les autels sont en arc de cercle ; l'ouverture est du côté +Z de ce nœud.

const SCENE_FRUIT: PackedScene = preload("res://scenes/objets/fruit/fruit.tscn")
const SOCLE: PackedScene = preload("res://assets/modeles/objets/socle_fruit.glb")
## L'ordre des autels, de gauche à droite.
const ORDRE: Array[String] = ["seuil", "echo", "braise", "ronce", "serment", "givre"]
const RAYON: float = 3.4
## L'arc que forment les autels, en degrés.
const OUVERTURE: float = 150.0
const RAYON_DU_SOCLE: float = 0.42
const HAUTEUR_DU_SOCLE: float = 0.85


func _ready() -> void:
	for numero: int in ORDRE.size():
		var part: float = float(numero) / (ORDRE.size() - 1) - 0.5
		var angle: float = deg_to_rad(OUVERTURE) * part
		var place: Vector3 = Vector3(sin(angle), 0.0, -cos(angle)) * RAYON
		if Partie.fruits_trouves.has(ORDRE[numero]):
			_poser_un_fruit(ORDRE[numero], place)
		else:
			_poser_un_socle_vide(place)


func _poser_un_fruit(nom: String, place: Vector3) -> void:
	var fruit: Fruit = SCENE_FRUIT.instantiate()
	fruit.pouvoir = nom
	fruit.avec_touche = true
	fruit.garde_sa_place = true
	fruit.position = place
	add_child(fruit)


func _poser_un_socle_vide(place: Vector3) -> void:
	var socle: Node3D = SOCLE.instantiate()
	socle.position = place
	add_child(socle)
	var forme := CylinderShape3D.new()
	forme.radius = RAYON_DU_SOCLE
	forme.height = HAUTEUR_DU_SOCLE
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position.y = HAUTEUR_DU_SOCLE / 2.0
	var corps := StaticBody3D.new()
	corps.add_child(collision)
	socle.add_child(corps)
