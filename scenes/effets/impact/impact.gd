extends CPUParticles3D
class_name Impact
## Impact : ce qu'on voit à l'endroit où un coup touche.
##
## Deux morceaux :
##   - les étincelles : des petits traits qui giclent (ce nœud lui-même) ;
##   - l'éclat : une étoile et un anneau dessinés par `eclat.gdshader`
##     (le nœud enfant `Eclat`).
##
## Les réglages des étincelles (vitesse, durée, taille) sont dans la scène
## `impact.tscn` : on les change dans l'éditeur, en cliquant sur le nœud.
## Le script choisit la couleur et la force, joue l'éclat, puis nettoie.

## Temps avant de supprimer l'effet (un peu plus que la vie d'une étincelle).
const DUREE_AVANT_SUPPRESSION: float = 0.8
## Durée de l'éclat (l'étoile), en secondes.
const DUREE_ECLAT: float = 0.22
## Largeur de l'éclat, en mètres : une base, plus un peu par étincelle.
## Un gros coup (beaucoup d'étincelles) fait donc un gros éclat.
const TAILLE_ECLAT_BASE: float = 1.1
const TAILLE_ECLAT_PAR_ETINCELLE: float = 0.07

@onready var _eclat: MeshInstance3D = $Eclat


## Lance l'effet. À appeler une fois l'effet posé au bon endroit.
## Avec `avec_eclat` à `false`, on ne voit que les étincelles (pas d'étoile).
func lancer(couleur: Color, nombre: int, avec_eclat: bool = true) -> void:
	color = couleur
	amount = nombre
	emitting = true
	get_tree().create_timer(DUREE_AVANT_SUPPRESSION).timeout.connect(queue_free)
	_eclat.visible = avec_eclat
	if not avec_eclat:
		return
	var matiere: ShaderMaterial = _eclat.get_surface_override_material(0)
	matiere.set_shader_parameter(&"couleur", couleur)
	matiere.set_shader_parameter(&"taille", TAILLE_ECLAT_BASE + TAILLE_ECLAT_PAR_ETINCELLE * nombre)
	matiere.set_shader_parameter(&"rotation", randf() * TAU)
	# Le « film » de l'éclat : `avance` va de 0 à 1.
	matiere.set_shader_parameter(&"avance", 0.0)
	create_tween().tween_property(matiere, "shader_parameter/avance", 1.0, DUREE_ECLAT)
