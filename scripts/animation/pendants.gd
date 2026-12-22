class_name Pendants
extends RefCounted
## Pendants : donne sa physique à tout ce qui pend sur un personnage.
##
## Certains modèles ont des os exprès pour ce qui se balance : la barbe et la
## corde du moine, la lanterne du porte-lanterne, la chaîne du Contremaître.
## Ces os s'appellent
## « Barbe.1.1 », « Barbe.1.2 »... Ce script regarde lesquels existent dans le
## squelette, et pose un `TissuSouple` (voir `tissu_souple.gd`) pour chacun.
## Sans lui, ces pièces suivent le corps comme du bois.
##
## La cape et le tabard des chevaliers ont leurs propres réglages : ils ne
## passent pas par ici.

## Le début du nom des os, et leur raideur du haut vers le bas (plus c'est
## grand, plus la pièce revient vite à sa place : une barbe est plus raide
## qu'une corde).
const RAIDEURS: Dictionary = {
	"Barbe": [60.0, 25.0, 12.0],
	"Corde": [3.0, 2.0, 1.0],
	"Lanterne": [3.0, 2.0, 1.0],
	"Chaine": [2.0, 1.6, 1.2, 0.9, 0.7],
}


## À appeler une fois, quand le squelette est prêt et a déjà ses autres
## corrections : ce qui pend bouge en dernier, une fois le corps en place.
static func installer(squelette: Skeleton3D) -> void:
	for prefixe: String in RAIDEURS:
		if squelette.find_bone(prefixe + ".1.1") < 0:
			continue
		var tissu := TissuSouple.new()
		tissu.name = "Pendant" + prefixe
		tissu.prefixe = prefixe
		tissu.raideur = PackedFloat32Array(RAIDEURS[prefixe])
		squelette.add_child(tissu)
