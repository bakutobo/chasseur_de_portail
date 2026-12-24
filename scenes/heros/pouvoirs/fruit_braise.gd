extends PouvoirFruit
## Le Fruit de Braise (orange brûlé) : le héros se bat avec le feu.
##
##   - Passif « Embrasement » : le 3e coup du combo met le feu à l'ennemi. Il
##     perd des PV quelques secondes, et s'il meurt en brûlant, le feu saute
##     sur ses voisins (une seule fois, voir `scenes/effets/feu/brulure.gd`).
##   - R « Lame ardente » : l'arme brûle quelques secondes et frappe plus fort.
##   - A « Ruée » : le héros fonce droit devant et laisse du feu derrière lui.
##     Les ennemis qui le touchent brûlent. Les murs l'arrêtent.
##   - V « Brasier » : une grande explosion de feu repousse et enflamme tout
##     autour du héros. Les grosses bêtes (Colosse) ne reculent pas : elles
##     chancellent.

## Lame ardente.
const LAME_DUREE: float = 7.0
const LAME_BONUS_DE_DEGATS: float = 1.5

## Ruée.
const RUEE_DISTANCE: float = 6.0
const RUEE_DUREE: float = 0.28
## Un foyer tous les tant de mètres.
const RUEE_ECART_ENTRE_FEUX: float = 1.1
const RUEE_SECOUSSE: float = 0.3

## Brasier.
const BRASIER_RAYON: float = 7.0
const BRASIER_DEGATS: int = 5
const BRASIER_DEGATS_LOURDS: int = 6
const BRASIER_RECUL: float = 15.0
const BRASIER_SONNE: float = 1.2
const BRASIER_HAUTEUR_PROJECTION: float = 1.0
const BRASIER_DUREE_PROJECTION: float = 0.55
const BRASIER_AVANT_L_EXPLOSION: float = 0.18
const BRASIER_SECOUSSE: float = 1.0

var _temps_lame: float = 0.0
var _feux_de_l_arme: Array[LameArdente] = []
# La Ruée en cours : le temps qu'il reste, et où le dernier feu a été posé.
var _temps_ruee: float = 0.0
var _dernier_feu: Vector3 = Vector3.INF


func _commencer() -> void:
	Feu.preparer()   # Maintenant : le premier feu ne ralentira pas le jeu.
	heros.combat().arme_changee.connect(_on_arme_changee)


func _finir() -> void:
	heros.combat().arme_changee.disconnect(_on_arme_changee)
	_eteindre_la_lame()
	_temps_ruee = 0.0
	# Les feux qui restent s'éteignent avec le fruit.
	for groupe: StringName in [FeuAuSol.GROUPE, Brulure.GROUPE]:
		for feu: Node in get_tree().get_nodes_in_group(groupe):
			feu.call(&"eteindre")


func _quand_le_heros_tombe() -> void:
	_eteindre_la_lame()
	_temps_ruee = 0.0


func _physics_process(delta: float) -> void:
	if not est_actif:
		return
	if _temps_lame > 0.0:
		_temps_lame -= delta
		if _temps_lame <= 0.0:
			_eteindre_la_lame()
	if _temps_ruee > 0.0:
		_temps_ruee -= delta
		_laisser_du_feu()
		if _temps_ruee <= 0.0:
			couper_l_elan()


# --- Passif : Embrasement ------------------------------------------------------

func _quand_le_heros_frappe(_coup: Coup, cible: Ennemi) -> void:
	if heros.combat().numero_coup == CombatHeros.NOMBRE_DE_COUPS:
		Brulure.enflammer(cible, heros.combat())


# --- R : Lame ardente -----------------------------------------------------------

func lancer_pouvoir() -> void:
	_temps_lame = LAME_DUREE
	heros.combat().multiplicateur_degats = LAME_BONUS_DE_DEGATS
	pouvoirs.allumer_la_lueur(true)
	_enflammer_l_arme(heros.combat().arme)
	Sons.jouer("braise_lame", heros.global_position)


# Les modèles de l'arme portent son nom, dans une main ou dans les deux.
func _enflammer_l_arme(arme: Arme) -> void:
	_eteindre_les_flammes_de_l_arme()
	for main: String in ["MainDroite", "MainGauche"]:
		var modele: Node3D = heros.get_node_or_null(
				"Modele/Visuel/Armes/%s/%s" % [main, arme.nom]) as Node3D
		if modele != null:
			_feux_de_l_arme.append(LameArdente.allumer(modele))


func _on_arme_changee(arme: Arme) -> void:
	if _temps_lame > 0.0:
		_enflammer_l_arme(arme)


func _eteindre_la_lame() -> void:
	_temps_lame = 0.0
	heros.combat().multiplicateur_degats = 1.0
	pouvoirs.allumer_la_lueur(false)
	_eteindre_les_flammes_de_l_arme()


func _eteindre_les_flammes_de_l_arme() -> void:
	for feu: LameArdente in _feux_de_l_arme:
		if is_instance_valid(feu):
			feu.eteindre()
	_feux_de_l_arme.clear()


# --- A : Ruée --------------------------------------------------------------------

func lancer_competence() -> bool:
	if not heros.peut_agir() or heros.est_en_cinematique:
		return false
	var devant: Vector3 = a_plat(Vector3.ZERO, heros.direction_regard())
	# `etre_tire_vers` le fait glisser comme quand il marche : les murs l'arrêtent.
	heros.etre_tire_vers(heros.global_position + devant * RUEE_DISTANCE, RUEE_DUREE)
	_temps_ruee = RUEE_DUREE
	_dernier_feu = Vector3.INF
	_laisser_du_feu()
	Rythme.secouer(RUEE_SECOUSSE)
	Sons.jouer("braise_ruee", heros.global_position)
	return true


# Un foyer là où il passe vraiment (contre un mur, il glisse ou s'arrête).
func _laisser_du_feu() -> void:
	var ici: Vector3 = heros.global_position
	if _dernier_feu != Vector3.INF and ici.distance_to(_dernier_feu) < RUEE_ECART_ENTRE_FEUX:
		return
	_dernier_feu = ici
	FeuAuSol.poser(monde(), ici, heros.combat())


# --- V : Brasier -----------------------------------------------------------------

func lancer_ultime() -> void:
	heros.jouer_le_geste_du_sort()
	pouvoirs.allumer_la_lueur(true)
	if not await attendre(BRASIER_AVANT_L_EXPLOSION):
		return
	if _temps_lame <= 0.0:
		pouvoirs.allumer_la_lueur(false)
	if heros.est_mort:
		return
	var centre: Vector3 = heros.global_position
	ExplosionDeFeu.lancer(monde(), centre, BRASIER_RAYON)
	Rythme.secouer(BRASIER_SECOUSSE)
	Sons.jouer("braise_brasier", centre, 3.0)
	for ennemi: Ennemi in ennemis_autour(centre, BRASIER_RAYON):
		# D'abord le feu : s'il meurt du coup, il passe aussi aux voisins.
		Brulure.enflammer(ennemi, heros.combat())
		if ennemi.est_lourde() or ennemi is Boss:
			pouvoirs.frapper(ennemi, BRASIER_DEGATS_LOURDS)
			ennemi.faire_chanceler(Vector3.ZERO)
		else:
			pouvoirs.frapper(ennemi, BRASIER_DEGATS, a_plat(centre, ennemi.global_position),
					BRASIER_RECUL, BRASIER_SONNE, BRASIER_HAUTEUR_PROJECTION, BRASIER_DUREE_PROJECTION)
