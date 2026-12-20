extends PouvoirFruit
## Le Fruit de Ronce (cramoisi) : des épines de bois brûlé sortent de terre.
##
##   - Passif « Saignée » : un ennemi blessé par le héros saigne : il perd un
##     peu de vie pendant quelques secondes.
##   - R « Cercle de ronces » : des épines jaillissent tout autour du héros,
##     blessent et clouent sur place les ennemis proches.
##   - A « Fouet » : une liane attrape un ennemi et le tire jusqu'au héros. Sur
##     une grosse bête (Colosse, boss), c'est le héros qui est tiré vers elle.
##   - V « Forêt de sang » : une ligne de ronces géantes jaillit devant le
##     héros ; elles embrochent et soulèvent les ennemis.

## Saignée.
const SAIGNEE_PAR_SECONDE: float = 0.4
const SAIGNEE_DUREE: float = 5.0

## Cercle de ronces.
const CERCLE_RAYON: float = 4.5
const CERCLE_DEGATS: int = 2
const CERCLE_CLOUE: float = 1.8
const CERCLE_RECUL: float = 2.0
const CERCLE_NOMBRE: int = 18
const CERCLE_DUREE: float = 1.6
const CERCLE_SECOUSSE: float = 0.5

## Fouet.
const FOUET_PORTEE: float = 10.0
const FOUET_DEGATS: int = 1
const FOUET_DUREE_DU_LANCER: float = 0.14
const FOUET_DUREE_DU_RETOUR: float = 0.25
## Où s'arrête l'ennemi tiré : à tant de mètres devant le héros.
const FOUET_ARRET_DEVANT: float = 1.5
const FOUET_EPAISSEUR: float = 0.045
const FOUET_HAUTEUR_DE_LA_MAIN: float = 1.25
## « Devant le héros » : à moins de 60° de son regard (cos 60° = 0,5).
const FOUET_COSINUS_DEVANT: float = 0.5

## Forêt de sang.
const FORET_LONGUEUR: float = 10.0
const FORET_DEMI_LARGEUR: float = 1.6
const FORET_DEGATS: int = 6
const FORET_HAUTEUR_PROJECTION: float = 2.6
const FORET_DUREE_PROJECTION: float = 0.9
const FORET_SONNE: float = 2.0
const FORET_ECART_ENTRE_EPINES: float = 0.55
const FORET_VITESSE_DE_POUSSE: float = 0.035   # secondes par mètre
const FORET_DUREE: float = 1.8
const FORET_SECOUSSE: float = 1.0


# --- Passif : Saignée --------------------------------------------------------

func _quand_le_heros_frappe(_coup: Coup, cible: Ennemi) -> void:
	cible.saigner(SAIGNEE_PAR_SECONDE, SAIGNEE_DUREE, heros.combat())


# --- R : Cercle de ronces -----------------------------------------------------

func lancer_pouvoir() -> void:
	heros.jouer_le_geste_du_sort()
	var centre: Vector3 = heros.global_position
	for ennemi: Ennemi in ennemis_autour(centre, CERCLE_RAYON):
		pouvoirs.frapper(ennemi, CERCLE_DEGATS, a_plat(centre, ennemi.global_position),
				CERCLE_RECUL, CERCLE_CLOUE)
		ennemi.saigner(SAIGNEE_PAR_SECONDE, SAIGNEE_DUREE, heros.combat())
	var ronces: Ronces = Ronces.creer(monde(), centre)
	for i: int in CERCLE_NOMBRE:
		# Rangées en cercle, penchées vers l'extérieur.
		var angle: float = TAU * i / CERCLE_NOMBRE + randf_range(-0.15, 0.15)
		var distance: float = randf_range(CERCLE_RAYON * 0.35, CERCLE_RAYON * 0.95)
		var dehors: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		ronces.ajouter_epine(centre + dehors * distance, randf_range(1.1, 2.2),
				dehors * randf_range(0.2, 0.5), randf_range(0.0, 0.08))
	ronces.lancer(CERCLE_DUREE)
	Rythme.secouer(CERCLE_SECOUSSE)
	Sons.jouer("magie_impact", centre)


# --- A : Fouet ---------------------------------------------------------------

func lancer_competence() -> bool:
	var cible: Ennemi = _choisir_la_proie()
	if cible == null:
		return false
	_fouetter(cible)
	return true


# La cible verrouillée si elle est à portée. Sinon, l'ennemi le plus proche
# parmi ceux qui sont devant le héros (à 60° de son regard au plus) ; s'il
# n'y en a aucun, le plus proche tout court.
func _choisir_la_proie() -> Ennemi:
	var cible: Ennemi = heros.cible_verrouillee()
	if cible != null and not cible.est_mort \
			and cible.global_position.distance_to(heros.global_position) <= FOUET_PORTEE:
		return cible
	var devant: Vector3 = heros.direction_regard()
	var meilleure_devant: Ennemi = null
	var meilleure: Ennemi = null
	var distance_devant: float = INF
	var distance_min: float = INF
	for ennemi: Ennemi in ennemis_autour(heros.global_position, FOUET_PORTEE):
		var distance: float = heros.global_position.distance_to(ennemi.global_position)
		if distance < distance_min:
			distance_min = distance
			meilleure = ennemi
		var vers: Vector3 = a_plat(heros.global_position, ennemi.global_position)
		if vers.dot(devant) >= FOUET_COSINUS_DEVANT and distance < distance_devant:
			distance_devant = distance
			meilleure_devant = ennemi
	return meilleure_devant if meilleure_devant != null else meilleure


func _fouetter(cible: Ennemi) -> void:
	heros.jouer_le_geste_du_sort()
	Sons.jouer("magie_tir", heros.global_position, -2.0)
	var liane: MeshInstance3D = _creer_la_liane()
	# 1. La liane part de la main et file jusqu'à la cible.
	var lancer: Tween = liane.create_tween()
	lancer.tween_method(_tendre_la_liane.bind(liane, cible), 0.0, 1.0, FOUET_DUREE_DU_LANCER)
	await lancer.finished
	if not est_actif or not is_instance_valid(cible) or cible.est_mort:
		liane.queue_free()
		return
	# 2. Elle attrape : la proie est tirée, ou le héros si elle est trop lourde.
	pouvoirs.frapper(cible, FOUET_DEGATS)
	cible.saigner(SAIGNEE_PAR_SECONDE, SAIGNEE_DUREE, heros.combat())
	var vers_la_cible: Vector3 = a_plat(heros.global_position, cible.global_position)
	if cible.est_lourde() or cible is Boss:
		var arrivee: Vector3 = cible.global_position - vers_la_cible * FOUET_ARRET_DEVANT
		heros.etre_tire_vers(arrivee, FOUET_DUREE_DU_RETOUR)
	else:
		cible.etre_tiree_vers(heros.global_position + vers_la_cible * FOUET_ARRET_DEVANT)
	Rythme.secouer(0.4)
	# 3. La liane suit le trajet, puis disparaît.
	var retour: Tween = liane.create_tween()
	retour.tween_method(_tendre_la_liane.bind(liane, cible), 1.0, 1.0, FOUET_DUREE_DU_RETOUR)
	retour.tween_property(liane, "scale:x", 0.0, 0.1)
	retour.tween_callback(liane.queue_free)


func _creer_la_liane() -> MeshInstance3D:
	var forme := CylinderMesh.new()
	forme.top_radius = FOUET_EPAISSEUR
	forme.bottom_radius = FOUET_EPAISSEUR * 1.4
	forme.height = 1.0
	forme.radial_segments = 6
	forme.material = Ronces._matiere_du_bois()
	var liane := MeshInstance3D.new()
	liane.mesh = forme
	liane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	monde().add_child(liane)
	return liane


# Place la liane entre la main du héros et la cible ; `part` : jusqu'où elle
# est arrivée (0 = dans la main, 1 = sur la cible).
func _tendre_la_liane(part: float, liane: MeshInstance3D, cible: Ennemi) -> void:
	if not is_instance_valid(liane):
		return
	var main: Vector3 = heros.global_position + Vector3.UP * FOUET_HAUTEUR_DE_LA_MAIN
	var bout: Vector3 = main
	if is_instance_valid(cible):
		bout = main.lerp(cible.global_position + Vector3.UP * 1.0, part)
	var trajet: Vector3 = bout - main
	var longueur: float = maxf(trajet.length(), 0.01)
	var axe_y: Vector3 = trajet / longueur
	var axe_x: Vector3 = axe_y.cross(Vector3.UP)
	if axe_x.is_zero_approx():
		axe_x = Vector3.RIGHT
	axe_x = axe_x.normalized()
	var axe_z: Vector3 = axe_x.cross(axe_y).normalized()
	liane.global_transform = Transform3D(Basis(axe_x, axe_y * longueur, axe_z), (main + bout) * 0.5)


# --- V : Forêt de sang -------------------------------------------------------

func lancer_ultime() -> void:
	heros.jouer_le_geste_du_sort()
	var depart: Vector3 = heros.global_position
	var devant: Vector3 = heros.direction_regard()
	devant.y = 0.0
	devant = devant.normalized()
	var cote: Vector3 = devant.cross(Vector3.UP).normalized()

	# Les épines géantes, qui jaillissent du héros vers l'avant.
	var ronces: Ronces = Ronces.creer(monde(), depart)
	var distance: float = 1.0
	while distance <= FORET_LONGUEUR:
		for i: int in 3:
			var ecart: float = (i - 1) * FORET_DEMI_LARGEUR * 0.7 + randf_range(-0.3, 0.3)
			var pied: Vector3 = depart + devant * (distance + randf_range(-0.2, 0.2)) + cote * ecart
			var penche: Vector3 = (devant * 0.25 + cote * ecart * 0.12) * randf_range(0.6, 1.2)
			ronces.ajouter_epine(pied, randf_range(2.6, 4.2), penche,
					distance * FORET_VITESSE_DE_POUSSE, randf_range(0.22, 0.34))
		distance += FORET_ECART_ENTRE_EPINES
	ronces.lancer(FORET_DUREE)
	Rythme.secouer(FORET_SECOUSSE)
	Sons.jouer("impact_lourd", depart, 2.0)

	# Les ennemis du couloir sont embrochés et soulevés quand l'épine les atteint.
	for corps: Node3D in ZonesTouche.ligne(heros.get_world_3d(), depart, devant, FORET_LONGUEUR,
			FORET_DEMI_LARGEUR, ZonesTouche.MASQUE_ENNEMIS):
		var ennemi: Ennemi = corps as Ennemi
		if ennemi == null or ennemi.est_mort:
			continue
		var loin: float = (ennemi.global_position - depart).dot(devant)
		_embrocher_plus_tard(ennemi, maxf(0.0, loin) * FORET_VITESSE_DE_POUSSE)


func _embrocher_plus_tard(ennemi: Ennemi, retard: float) -> void:
	if not await attendre(retard + 0.05):
		return
	if not is_instance_valid(ennemi) or ennemi.est_mort:
		return
	pouvoirs.frapper(ennemi, FORET_DEGATS, Vector3.ZERO, 0.0, FORET_SONNE,
			FORET_HAUTEUR_PROJECTION, FORET_DUREE_PROJECTION)
	ennemi.saigner(SAIGNEE_PAR_SECONDE * 2.0, SAIGNEE_DUREE, heros.combat())
	Sons.jouer("magie_impact", ennemi.global_position, -2.0)
