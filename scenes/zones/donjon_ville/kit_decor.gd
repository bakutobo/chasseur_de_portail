class_name KitDecor
## KitDecor : fabrique les pièces du kit de décor (assets/modeles/decor/ville).
##
## Chaque pièce est un fichier .glb. `piece("mur_ruine")` en fait un nœud
## prêt à poser. Si on veut qu'on ne puisse pas la traverser, `solide("pilier")`
## l'entoure d'un corps solide dont la boîte de collision a la taille de la pièce.
##
## Les tailles (largeur, hauteur, profondeur) sont les mêmes que dans
## `scripts_blender/decor.py`, dictionnaire TAILLES : si on change une pièce
## là-bas, on change aussi sa taille ici.

const DOSSIER: String = "res://assets/modeles/decor/ville/"
## La couche `monde` (numéro 1) : sols, murs, obstacles.
const COUCHE_MONDE: int = 1

const TAILLES: Dictionary = {
	"dalle_sol": Vector3(4.0, 0.3, 4.0),
	"dalle_fissuree": Vector3(4.0, 0.3, 4.0),
	"mur_ruine": Vector3(4.0, 6.0, 0.8),
	"mur_fenetre": Vector3(4.0, 6.0, 0.8),
	"pilier": Vector3(1.0, 5.0, 1.0),
	"pilier_casse": Vector3(1.0, 2.2, 1.0),
	"gravats": Vector3(2.6, 0.9, 2.6),
	"caisse": Vector3(1.2, 1.2, 1.2),
	"barriere_beton": Vector3(3.0, 1.0, 0.6),
	"lampadaire": Vector3(0.5, 5.0, 0.5),
	"epave_voiture": Vector3(4.2, 1.5, 1.9),
}


## La pièce seule, sans collision.
static func piece(nom: String) -> Node3D:
	var scene: PackedScene = load(DOSSIER + nom + ".glb")
	return scene.instantiate() as Node3D


## La pièce avec un corps solide autour (une boîte de la taille de la pièce).
static func solide(nom: String) -> StaticBody3D:
	var corps: StaticBody3D = StaticBody3D.new()
	corps.name = nom.to_pascal_case()
	corps.collision_layer = 1 << (COUCHE_MONDE - 1)
	corps.collision_mask = 0
	var taille: Vector3 = TAILLES[nom]
	var forme: BoxShape3D = BoxShape3D.new()
	forme.size = taille
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = forme
	collision.position = Vector3(0.0, taille.y / 2.0, 0.0)
	corps.add_child(collision)
	corps.add_child(piece(nom))
	return corps
