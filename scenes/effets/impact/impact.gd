extends CPUParticles3D
class_name Impact
## Impact : la gerbe d'étincelles à l'endroit où un coup touche.
##
## Les réglages des étincelles (vitesse, durée, taille) sont dans la scène
## `impact.tscn` : on les change dans l'éditeur, en cliquant sur le nœud.
## Le script choisit seulement la couleur et le nombre, puis nettoie.

## Temps avant de supprimer l'effet (un peu plus que la vie d'une étincelle).
const DUREE_AVANT_SUPPRESSION: float = 0.8


## Lance les étincelles. À appeler une fois l'effet posé au bon endroit.
func lancer(couleur: Color, nombre: int) -> void:
	color = couleur
	amount = nombre
	emitting = true
	get_tree().create_timer(DUREE_AVANT_SUPPRESSION).timeout.connect(queue_free)
