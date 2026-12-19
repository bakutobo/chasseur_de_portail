extends Label3D
class_name TexteVolant
## TexteVolant : un mot ou un chiffre qui apparaît dans le monde, monte, puis s'efface.
##
## On s'en sert pour les chiffres de dégâts (« 12 ») et pour les onomatopées
## (« POW ! »). Le texte est toujours tourné vers la caméra (`billboard`) et
## il se dessine par-dessus les murs (`no_depth_test`).
##
## Utilisation, une fois le texte posé au bon endroit :
##     var texte: TexteVolant = SCENE.instantiate()
##     add_child(texte)
##     texte.global_position = ...
##     texte.lancer("12", Color.WHITE, 64)
##
## Le texte se supprime tout seul à la fin. Il doit être accroché sous un nœud
## qui n'est pas un Node3D (voir `RetoursCombat`), sinon sa position serait
## décalée par celle de son parent.

## Il grossit d'un coup en apparaissant, puis revient à sa taille : ça « claque ».
const DUREE_APPARITION: float = 0.15
const TAILLE_DEPART: float = 0.4
const TAILLE_APPARITION_MAX: float = 1.0
## Par défaut : il monte d'1,2 mètre en 0,9 seconde.
const MONTEE_DEFAUT: float = 1.2
const DUREE_DEFAUT: float = 0.9


## Lance l'animation. `taille` est la taille de la police (64 = normal).
func lancer(texte: String, couleur: Color, taille: int, duree: float = DUREE_DEFAUT,
		montee: float = MONTEE_DEFAUT) -> void:
	text = texte
	modulate = couleur
	font_size = taille
	scale = Vector3.ONE * TAILLE_DEPART

	var animation: Tween = create_tween().set_parallel()
	# TRANS_BACK dépasse un peu la taille finale avant de s'y poser.
	animation.tween_property(self, "scale", Vector3.ONE * TAILLE_APPARITION_MAX, DUREE_APPARITION) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	animation.tween_property(self, "position:y", position.y + montee, duree) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# Il reste net la première moitié du temps, puis s'efface.
	animation.tween_property(self, "modulate:a", 0.0, duree * 0.5).set_delay(duree * 0.5)
	# `chain()` : la suite attend la fin de tout ce qui précède.
	animation.chain().tween_callback(queue_free)
