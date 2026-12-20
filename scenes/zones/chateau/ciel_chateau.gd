extends Node3D
class_name CielChateau
## CielChateau : le ciel, les montagnes et les corbeaux autour du château.
##
## - Le ciel est un shader (`ciel_chateau.gdshader`) posé dans l'Environment
##   de `chateau.tscn` : la photo d'un vrai crépuscule (HDRI Poly Haven), la
##   lune, des étoiles pâles et des nuages qui défilent. Ce script tourne la
##   photo pour que la lueur du couchant soit exactement du côté du soleil
##   (le DirectionalLight3D `Soleil`) : il suffit de tourner le soleil dans la
##   scène, le ciel suit.
## - Les montagnes : quatre rangées en anneau autour du château, fabriquées
##   ici au chargement (bruit « en crêtes »), de la plus proche (sombre,
##   détaillée) à la plus lointaine (pâle, bleutée, enneigée). Leur brume prend
##   la couleur du ciel derrière elles (`montagnes_chateau.gdshader`).
## - Les corbeaux : quelques silhouettes qui tournent au-dessus des tours.
##
## Les anciennes montagnes de Blender (`Decor_Lointain`) sont cachées.

## La direction de la lueur la plus forte dans la photo : sa colonne dans
## l'image (0 à 1), mesurée sur `crepuscule_qwantani_4k.hdr` (u = 0,604).
const COLONNE_LUEUR_PHOTO: float = 0.604
## Le centre des anneaux de montagnes (le milieu du château).
const CENTRE: Vector3 = Vector3(0, 0, -50)
const DOSSIER_ROCHE: String = "res://assets/textures/chateau/"
const SHADER_MONTAGNES: Shader = preload("res://scenes/zones/chateau/montagnes_chateau.gdshader")
const SHADER_CORBEAUX: Shader = preload("res://scenes/zones/chateau/corbeau.gdshader")
## Les réglages du ciel recopiés dans les montagnes, pour que la brume ait
## la couleur exacte du ciel.
const REGLAGES_PARTAGES: Array[String] = ["ciel_hdr", "rotation_ciel", "exposition", "teinte",
	"desaturation", "zenith_sombre"]

## Les rangées de montagnes, de la plus proche à la plus lointaine :
## rayons (m), hauteur des sommets (m), base (m), finesse du maillage,
## fréquence du relief, brume, neige.
const RANGEES: Array[Dictionary] = [
	{"rayon_min": 95.0, "rayon_max": 330.0, "hauteur": 110.0, "base": -20.0, "colonnes": 1440, "rangs": 34,
		"frequence": 0.0085, "brume_max": 0.42, "demi_distance": 700.0, "neige": 0.0,
		"teinte": Color(0.62, 0.64, 0.7), "graine": 11},
	{"rayon_min": 340.0, "rayon_max": 520.0, "hauteur": 190.0, "base": -30.0, "colonnes": 1024, "rangs": 18,
		"frequence": 0.006, "brume_max": 0.7, "demi_distance": 450.0, "neige": 0.0,
		"teinte": Color(0.48, 0.5, 0.58), "graine": 23},
	{"rayon_min": 560.0, "rayon_max": 820.0, "hauteur": 300.0, "base": -45.0, "colonnes": 720, "rangs": 14,
		"frequence": 0.0042, "brume_max": 0.84, "demi_distance": 450.0, "neige": 0.6,
		"teinte": Color(0.52, 0.55, 0.63), "graine": 37},
	{"rayon_min": 880.0, "rayon_max": 1350.0, "hauteur": 470.0, "base": -70.0, "colonnes": 560, "rangs": 12,
		"frequence": 0.0028, "brume_max": 0.92, "demi_distance": 450.0, "neige": 0.8,
		"teinte": Color(0.56, 0.59, 0.68), "graine": 53},
]
## Le plus petit détail du relief : au moins ce nombre de fois l'écart entre
## deux sommets du maillage (sinon les crêtes deviennent des dents de scie).
const DETAIL_MINIMUM: float = 4.0
## La première rangée descend dans la vallée près de la plaine de l'approche
## et du château (deux rectangles : [x max, z min, z max]), pour ne jamais
## les traverser. Elle remonte sur DISTANCE_DU_PIED mètres.
const PLAINE_APPROCHE: Vector3 = Vector3(72, 2, 92)
const EMPRISE_CHATEAU: Vector3 = Vector3(26, -194, 4)
const DISTANCE_DU_PIED: float = 70.0
const FOND_DE_VALLEE: float = -45.0

## Les corbeaux : [centre du cercle, rayon, vitesse (tours en radians par
## seconde ; négatif = l'autre sens), décalage].
const CORBEAUX: Array = [
	[Vector3(0, 41, -46), 18.0, 0.32, 0.0],
	[Vector3(0, 43, -46), 24.0, 0.27, 2.1],
	[Vector3(0, 38, -46), 14.0, 0.38, 4.0],
	[Vector3(2, 46, -50), 28.0, -0.22, 1.0],
	[Vector3(8, 34, -18), 16.0, -0.3, 3.2],
	[Vector3(8, 36, -18), 21.0, -0.26, 5.1],
	[Vector3(-26, 52, -78), 20.0, 0.2, 0.7],
	[Vector3(-26, 55, -78), 26.0, 0.18, 2.9],
	[Vector3(30, 48, -110), 22.0, -0.24, 1.7],
]
const ENVERGURE_CORBEAU: float = 1.25
const INCLINAISON_CORBEAU: float = 0.38

@export var soleil: DirectionalLight3D
@export var environnement: WorldEnvironment

var _corbeaux: MultiMesh


func _ready() -> void:
	_cacher_l_ancien_lointain()
	var ciel: ShaderMaterial = environnement.environment.sky.sky_material as ShaderMaterial
	ciel.set_shader_parameter("rotation_ciel", _rotation_du_ciel())
	for i: int in RANGEES.size():
		_creer_la_rangee(RANGEES[i], ciel, i == 0)
	_creer_les_corbeaux()


func _process(_delta: float) -> void:
	var t: float = Time.get_ticks_msec() / 1000.0
	for i: int in CORBEAUX.size():
		_corbeaux.set_instance_transform(i, _place_du_corbeau(CORBEAUX[i], t))


# La photo tourne pour que sa lueur la plus forte soit du côté du soleil.
func _rotation_du_ciel() -> float:
	var vers_soleil: Vector3 = soleil.global_transform.basis.z
	var azimut_lueur: float = (COLONNE_LUEUR_PHOTO - 0.5) * TAU
	return azimut_lueur - atan2(vers_soleil.x, -vers_soleil.z)


func _cacher_l_ancien_lointain() -> void:
	var zone: Node = get_parent()
	for maillage: Node in zone.find_children("Decor_Lointain*", "MeshInstance3D", true, false):
		(maillage as MeshInstance3D).visible = false


func _creer_la_rangee(fiche: Dictionary, ciel: ShaderMaterial, est_la_premiere: bool) -> void:
	var colonnes: int = fiche["colonnes"]
	var rangs: int = fiche["rangs"]
	var rayon_min: float = fiche["rayon_min"]
	var rayon_max: float = fiche["rayon_max"]
	var hauteur: float = fiche["hauteur"]
	var base: float = fiche["base"]
	var frequence: float = fiche["frequence"]
	# Autant d'octaves que le maillage peut en montrer.
	var ecart: float = TAU * (rayon_min + rayon_max) * 0.5 / colonnes
	var octaves: int = clampi(int(log(1.0 / (frequence * DETAIL_MINIMUM * ecart)) / log(2.1)) + 1, 2, 6)
	var relief := FastNoiseLite.new()
	relief.seed = fiche["graine"]
	relief.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	relief.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	relief.fractal_octaves = octaves
	relief.fractal_lacunarity = 2.1
	relief.fractal_gain = 0.5
	relief.frequency = frequence
	relief.domain_warp_enabled = true
	relief.domain_warp_amplitude = 30.0 / (frequence * 200.0)
	relief.domain_warp_frequency = frequence * 0.5
	var masse := FastNoiseLite.new()
	masse.seed = int(fiche["graine"]) + 100
	masse.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	masse.fractal_octaves = 3
	masse.frequency = frequence * 0.3

	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in rangs + 1:
		var t: float = float(i) / rangs
		var rayon: float = lerpf(rayon_min, rayon_max, t)
		var pied: float = smoothstep(0.0, 0.35, t)
		for j: int in colonnes:
			var angle: float = TAU * j / colonnes
			var x: float = CENTRE.x + cos(angle) * rayon
			var z: float = CENTRE.z + sin(angle) * rayon
			var crete: float = clampf(relief.get_noise_2d(x, z) * 0.5 + 0.5, 0.0, 1.0)
			var gros: float = clampf(masse.get_noise_2d(x, z) * 0.6 + 0.5, 0.0, 1.0)
			# Les grands massifs (masse) portent les crêtes (relief).
			var y: float = base + pied * hauteur * (0.15 + 0.85 * gros) * (0.2 + 0.8 * pow(crete, 1.2))
			if est_la_premiere:
				var loin: float = smoothstep(0.0, DISTANCE_DU_PIED, _distance_a_la_plaine(x, z))
				y = lerpf(FOND_DE_VALLEE, y, loin)
			# UV.x : la hauteur dans la rangée (0 au pied, 1 aux plus hauts
			# sommets) ; le shader n'allume que le haut des pentes.
			outil.set_uv(Vector2(clampf((y - base) / (hauteur * 0.75), 0.0, 1.0), 0.0))
			outil.add_vertex(Vector3(x, y, z))
	for i: int in rangs:
		for j: int in colonnes:
			var a: int = i * colonnes + j
			var b: int = i * colonnes + (j + 1) % colonnes
			var c: int = a + colonnes
			var d: int = b + colonnes
			# Godot montre les faces dont les sommets tournent dans le sens des
			# aiguilles d'une montre, vues de face.
			outil.add_index(a)
			outil.add_index(c)
			outil.add_index(b)
			outil.add_index(b)
			outil.add_index(c)
			outil.add_index(d)
	outil.generate_normals()

	var matiere := ShaderMaterial.new()
	matiere.shader = SHADER_MONTAGNES
	for nom: String in REGLAGES_PARTAGES:
		matiere.set_shader_parameter(nom, ciel.get_shader_parameter(nom))
	matiere.set_shader_parameter("roche", load(DOSSIER_ROCHE + "pierre_brute_albedo.jpg"))
	matiere.set_shader_parameter("roche_relief", load(DOSSIER_ROCHE + "pierre_brute_normal.jpg"))
	matiere.set_shader_parameter("teinte_roche", fiche["teinte"])
	matiere.set_shader_parameter("neige", fiche["neige"])
	matiere.set_shader_parameter("altitude_neige", base + hauteur * 0.62)
	matiere.set_shader_parameter("brume_max", fiche["brume_max"])
	matiere.set_shader_parameter("demi_distance", fiche["demi_distance"])
	matiere.set_shader_parameter("direction_soleil", soleil.global_transform.basis.z)
	matiere.set_shader_parameter("taille_roche", 14.0 if est_la_premiere else 30.0)

	var montagne := MeshInstance3D.new()
	montagne.name = "Montagnes%d" % RANGEES.find(fiche)
	montagne.mesh = outil.commit()
	montagne.material_override = matiere
	montagne.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	montagne.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(montagne)


# La distance (en mètres, à plat) entre ce point et la plaine de l'approche
# ou le château.
func _distance_a_la_plaine(x: float, z: float) -> float:
	var d1 := Vector2(maxf(absf(x) - PLAINE_APPROCHE.x, 0.0),
		maxf(maxf(PLAINE_APPROCHE.y - z, z - PLAINE_APPROCHE.z), 0.0))
	var d2 := Vector2(maxf(absf(x) - EMPRISE_CHATEAU.x, 0.0),
		maxf(maxf(EMPRISE_CHATEAU.y - z, z - EMPRISE_CHATEAU.z), 0.0))
	return minf(d1.length(), d2.length())


func _creer_les_corbeaux() -> void:
	_corbeaux = MultiMesh.new()
	_corbeaux.transform_format = MultiMesh.TRANSFORM_3D
	_corbeaux.use_custom_data = true
	_corbeaux.mesh = _maillage_du_corbeau()
	_corbeaux.instance_count = CORBEAUX.size()
	for i: int in CORBEAUX.size():
		_corbeaux.set_instance_custom_data(i, Color(randf(), randf(), 0.0, 0.0))
		_corbeaux.set_instance_transform(i, _place_du_corbeau(CORBEAUX[i], 0.0))
	var instance := MultiMeshInstance3D.new()
	instance.name = "Corbeaux"
	instance.multimesh = _corbeaux
	var matiere := ShaderMaterial.new()
	matiere.shader = SHADER_CORBEAUX
	instance.material_override = matiere
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-200, -50, -300), Vector3(400, 200, 500))
	add_child(instance)


# Un corbeau vu de dessus, l'avant vers -Z : un corps en losange, une queue en
# éventail, deux ailes. UV.x : la distance au corps (le bout des ailes bat).
func _maillage_du_corbeau() -> ArrayMesh:
	var e: float = ENVERGURE_CORBEAU * 0.5
	var points: Array[Vector3] = [
		# Le corps et la tête.
		Vector3(0, 0, -0.42), Vector3(0.07, 0, -0.1), Vector3(0, 0, 0.3),
		Vector3(0, 0, -0.42), Vector3(0, 0, 0.3), Vector3(-0.07, 0, -0.1),
		# La queue.
		Vector3(0, 0, 0.18), Vector3(0.13, 0, 0.5), Vector3(-0.13, 0, 0.5),
		# L'aile droite (deux morceaux : le bras, puis la main aux plumes écartées).
		Vector3(0.05, 0, -0.14), Vector3(e * 0.5, 0, -0.12), Vector3(0.05, 0, 0.14),
		Vector3(e * 0.5, 0, -0.12), Vector3(e, 0, 0.08), Vector3(e * 0.45, 0, 0.16),
		Vector3(0.05, 0, 0.14), Vector3(e * 0.5, 0, -0.12), Vector3(e * 0.45, 0, 0.16),
	]
	# L'aile gauche : le miroir de la droite.
	for k: int in range(9, 18):
		points.append(Vector3(-points[k].x, 0, points[k].z))
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for point: Vector3 in points:
		outil.set_uv(Vector2(absf(point.x) / e, 0.0))
		outil.set_normal(Vector3.UP)
		outil.add_vertex(point)
	return outil.commit()


func _place_du_corbeau(fiche: Array, t: float) -> Transform3D:
	var centre: Vector3 = fiche[0]
	var rayon: float = fiche[1]
	var vitesse: float = fiche[2]
	var angle: float = t * vitesse + float(fiche[3])
	var point: Vector3 = centre + Vector3(cos(angle) * rayon, sin(angle * 2.0 + float(fiche[3])) * 1.6,
		sin(angle) * rayon)
	var devant: Vector3 = Vector3(-sin(angle), 0.0, cos(angle)) * signf(vitesse)
	var base := Basis.looking_at(devant, Vector3.UP)
	# Il penche vers l'intérieur du cercle.
	base = base.rotated(devant, -INCLINAISON_CORBEAU * signf(vitesse))
	return Transform3D(base, point)
