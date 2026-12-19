extends SkeletonModifier3D
class_name PasDeFrappe
## PasDeFrappe : fait faire un vrai pas aux jambes pendant un coup de poing.
##
## Les coups de poing des packs sont animés sur place : les pieds ne bougent
## pas. Si on se contente de déplacer le héros, il glisse sur le sol.
##
## Ce nœud corrige ça. Pendant que le corps avance :
##   1. le pied gauche part devant, se lève un peu et se pose (le pas) ;
##   2. le pied droit reste planté au sol, la jambe s'étire (la fente) ;
##   3. après le coup, le pied droit revient sous le corps.
## C'est le pas d'un boxeur qui avance sur son adversaire.
##
## Il ne plie pas les jambes lui-même : il déplace deux cibles, une par pied,
## et deux nœuds `TwoBoneIK3D` de Godot plient chaque jambe vers sa cible.

## Le pied de devant est posé à ce moment du pas (0 = début, 1 = coup porté).
const FIN_DU_PIED_AVANT: float = 0.7
## Le pied de derrière quitte le sol à ce moment, et met ce temps à revenir.
const DEPART_DU_PIED_ARRIERE: float = 0.8
const DUREE_DU_RETOUR: float = 0.22
## De combien chaque pied se lève pendant son pas, en mètres.
const HAUTEUR_PIED_AVANT: float = 0.1
const HAUTEUR_PIED_ARRIERE: float = 0.05
## Les jambes reprennent leur geste normal à cette vitesse, une fois le pas fini.
const VITESSE_DE_FIN: float = 8.0

var _longueur: float = 0.0   # La longueur du pas, en mètres.
var _duree: float = 0.3      # Le temps que le corps met à avancer.
var _temps: float = 999.0    # Depuis combien de temps le pas a commencé.
var _jambes: Array[TwoBoneIK3D] = []
var _cibles: Array[Marker3D] = []
var _genoux: Array[Marker3D] = []
var _os_des_pieds: Array[int] = []
var _os_des_genoux: Array[int] = []


## À appeler une fois, quand ce nœud est dans le squelette.
func installer() -> void:
	_ajouter_une_jambe("Left")
	_ajouter_une_jambe("Right")


## Lance un pas de `longueur` mètres. Le corps avance pendant `duree` secondes.
func commencer(longueur: float, duree: float) -> void:
	_longueur = longueur
	_duree = maxf(0.05, duree)
	_temps = 0.0


## Arrête le pas tout de suite (esquive, coup reçu...).
func arreter() -> void:
	_temps = 999.0


## À appeler à chaque image.
func avancer(delta: float) -> void:
	_temps += delta
	var est_en_cours: bool = _temps < _duree * DEPART_DU_PIED_ARRIERE + DUREE_DU_RETOUR
	for jambe: TwoBoneIK3D in _jambes:
		jambe.influence = 1.0 if est_en_cours \
				else move_toward(jambe.influence, 0.0, VITESSE_DE_FIN * delta)


# Godot appelle cette fonction à chaque image, juste après le geste en cours,
# et juste avant de plier les jambes : c'est ici qu'on place les deux cibles.
func _process_modification() -> void:
	var squelette: Skeleton3D = get_skeleton()
	# Où en est le corps (de 0 à 1), puis chaque pied.
	var corps: float = clampf(_temps / _duree, 0.0, 1.0)
	var pied_avant: float = clampf(_temps / (_duree * FIN_DU_PIED_AVANT), 0.0, 1.0)
	var pied_arriere: float = clampf(
			(_temps - _duree * DEPART_DU_PIED_ARRIERE) / DUREE_DU_RETOUR, 0.0, 1.0)
	_placer_le_pied(squelette, 0, pied_avant, corps, HAUTEUR_PIED_AVANT)
	_placer_le_pied(squelette, 1, pied_arriere, corps, HAUTEUR_PIED_ARRIERE)


# Place la cible d'un pied. Dans le geste, le pied suit le corps. On le décale
# donc de la différence entre son propre avancement et celui du corps : en
# avance, il part devant ; en retard, il reste planté au sol.
func _placer_le_pied(squelette: Skeleton3D, numero: int, pied: float, corps: float,
		hauteur: float) -> void:
	var position_du_geste: Vector3 = squelette.get_bone_global_pose(_os_des_pieds[numero]).origin
	var decalage: float = _longueur * (smoothstep(0.0, 1.0, pied) - corps)
	# Dans le squelette, Z pointe devant le héros et Y vers le haut.
	_cibles[numero].position = position_du_geste \
			+ Vector3(0.0, sin(pied * PI) * hauteur, decalage)
	# Le genou plie vers l'avant.
	_genoux[numero].position = squelette.get_bone_global_pose(_os_des_genoux[numero]).origin \
			+ Vector3(0.0, 0.0, 1.0)


func _ajouter_une_jambe(cote: String) -> void:
	var squelette: Skeleton3D = get_skeleton()
	var cible: Marker3D = Marker3D.new()
	cible.name = "CiblePied" + cote
	squelette.add_child(cible)
	var genou: Marker3D = Marker3D.new()
	genou.name = "Genou" + cote
	squelette.add_child(genou)
	var jambe: TwoBoneIK3D = TwoBoneIK3D.new()
	jambe.name = "Jambe" + cote
	jambe.influence = 0.0
	squelette.add_child(jambe)
	jambe.setting_count = 1
	jambe.set_root_bone_name(0, cote + "UpperLeg")
	jambe.set_middle_bone_name(0, cote + "LowerLeg")
	jambe.set_end_bone_name(0, cote + "Foot")
	jambe.set_target_node(0, jambe.get_path_to(cible))
	jambe.set_pole_node(0, jambe.get_path_to(genou))
	_jambes.append(jambe)
	_cibles.append(cible)
	_genoux.append(genou)
	_os_des_pieds.append(squelette.find_bone(cote + "Foot"))
	_os_des_genoux.append(squelette.find_bone(cote + "LowerLeg"))
