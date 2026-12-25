extends Node3D
class_name ZoneDanger
## ZoneDanger : la zone rouge dessinée au sol AVANT un coup de boss.
##
## Elle montre où le coup va tomber. Elle est faite de deux dessins posés l'un
## sur l'autre :
##   - le fond : toute la zone, en rouge pâle, visible tout de suite ;
##   - le remplissage : la même forme, plus vive, qui grandit depuis le boss.
## Quand le remplissage a tout recouvert, le coup part. Le joueur lit donc à
## la fois OÙ et QUAND.
##
## Elle dessine les mêmes formes que `ZonesTouche` (cône, cercle, ligne) : ce
## qui est rouge au sol, c'est ce qui sera touché.
##
## Celui qui la crée la pose au bon endroit, tournée dans le sens du coup
## (l'avant est -Z), puis appelle `montrer_cone`, `montrer_cercle` ou
## `montrer_ligne`. Elle ne suit pas le boss et se supprime toute seule.
##
## Ses dessins sont sur le calque des signes : on ne les voit pas dans le ralenti
## de la chute (voir `ChuteAuRalenti.CALQUE_DES_SIGNES`).

## Un peu au-dessus du sol, pour ne pas se mélanger avec lui.
const HAUTEUR: float = 0.07
const ECART_REMPLISSAGE: float = 0.02
const SEGMENTS: int = 40
const COULEUR: Color = Color(1.0, 0.16, 0.1)
const OPACITE_FOND: float = 0.2
const OPACITE_REMPLISSAGE: float = 0.42
const TAILLE_DEPART: float = 0.02
const DUREE_EFFACEMENT: float = 0.12

@onready var _fond: MeshInstance3D = $Fond
@onready var _remplissage: MeshInstance3D = $Remplissage


## Une part de tarte devant. `ouverture` a le même sens que dans
## `ZonesTouche.cone` (1 = étroit, 0 = demi-cercle, -1 = cercle entier).
func montrer_cone(portee: float, ouverture: float, duree: float) -> void:
	_montrer(_creer_secteur(portee, ouverture), duree, Vector3.ONE * TAILLE_DEPART)


## Un disque autour du point où elle est posée.
func montrer_cercle(rayon: float, duree: float) -> void:
	montrer_cone(rayon, -1.0, duree)


## Un couloir vers l'avant. Le remplissage avance du boss vers le bout.
func montrer_ligne(longueur: float, demi_largeur: float, duree: float) -> void:
	var outil: SurfaceTool = SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coins: Array[Vector3] = [
		Vector3(-demi_largeur, 0.0, 0.0), Vector3(demi_largeur, 0.0, 0.0),
		Vector3(demi_largeur, 0.0, -longueur), Vector3(-demi_largeur, 0.0, -longueur)]
	for numero: int in [0, 1, 2, 0, 2, 3]:
		outil.add_vertex(coins[numero])
	_montrer(outil.commit(), duree, Vector3(1.0, 1.0, TAILLE_DEPART))


func _montrer(maillage: ArrayMesh, duree: float, taille_depart: Vector3) -> void:
	position.y += HAUTEUR
	_fond.mesh = maillage
	_fond.material_override = _creer_matiere(OPACITE_FOND)
	_remplissage.mesh = maillage
	_remplissage.material_override = _creer_matiere(OPACITE_REMPLISSAGE)
	_remplissage.position.y = ECART_REMPLISSAGE
	_remplissage.scale = taille_depart

	# Un « tween » fait glisser une valeur vers une autre en un temps donné.
	var animation: Tween = create_tween()
	animation.tween_property(_remplissage, "scale", Vector3.ONE, maxf(0.05, duree))
	animation.tween_property(self, "scale", Vector3.ONE * 1.05, DUREE_EFFACEMENT)
	animation.tween_callback(queue_free)


# Une part de tarte à plat, pleine, dont la pointe est à l'origine.
func _creer_secteur(rayon: float, ouverture: float) -> ArrayMesh:
	var demi_angle: float = acos(clampf(ouverture, -1.0, 1.0))
	var outil: SurfaceTool = SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in SEGMENTS:
		var angle_a: float = lerpf(-demi_angle, demi_angle, float(i) / SEGMENTS)
		var angle_b: float = lerpf(-demi_angle, demi_angle, float(i + 1) / SEGMENTS)
		outil.add_vertex(Vector3.ZERO)
		outil.add_vertex(Vector3(sin(angle_a), 0.0, -cos(angle_a)) * rayon)
		outil.add_vertex(Vector3(sin(angle_b), 0.0, -cos(angle_b)) * rayon)
	return outil.commit()


func _creer_matiere(opacite: float) -> StandardMaterial3D:
	var matiere: StandardMaterial3D = StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	matiere.albedo_color = Color(COULEUR, opacite)
	return matiere
