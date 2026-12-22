extends Node3D
class_name ObjetsDeLaVille
## ObjetsDeLaVille : pose dans la ville les petits objets qu'on peut pousser
## et casser (voir `objet_physique.gd`).
##
## Ils viennent de `objets_ville.glb`, écrit par `ville_accueil.py` à côté de
## la ville : chaque objet seul, à sa place, avec ses morceaux. Dans la ville
## elle-même, ces objets ne sont plus dessinés (sinon on les verrait deux fois).

const FICHIER: PackedScene = preload("res://assets/modeles/decor/ville_accueil/objets_ville.glb")


func _ready() -> void:
	var modeles: Node3D = FICHIER.instantiate()
	add_child(modeles)
	for modele: Node in modeles.get_children():
		if not String(modele.name).begins_with("Objet_") or not modele is Node3D:
			continue
		for dessin: Node in [modele] + modele.find_children("*", "MeshInstance3D", true, false):
			if dessin is MeshInstance3D:
				MatieresVille.habiller_un_objet((dessin as MeshInstance3D).mesh)
		var objet: ObjetPhysique = ObjetPhysique.depuis(modele as Node3D)
		add_child(objet)
		objet.global_transform = (modele as Node3D).global_transform
	modeles.queue_free()
	ObjetPhysique.prechauffer(self)
