extends RefCounted
class_name GelDeCoup
## GelDeCoup : l'arrêt sur image d'un coup, pour les deux combattants seulement.
##
## AVANT. Chaque coup figeait le jeu entier (`Engine.time_scale = 0`, voir
## `Rythme.figer`) : les autres créatures, les effets, tout s'arrêtait. Sur un
## écran rapide, ça donnait une petite saccade à chaque coup.
##
## L'IDÉE (Monster Hunter, Smash Bros) : seuls celui qui frappe et celui qui
## est touché se figent, pendant le même temps ; le reste du monde continue.
## Plus le coup est fort, plus le gel est long. Pendant le gel, celui qui est
## touché tremble un peu (voir `creature.gd`).
##
## Comment ça marche : un personnage figé
##   - ne fait plus rien dans son `_physics_process` (il le demande lui-même
##     avec `GelDeCoup.est_fige(self)`, tout en haut) ;
##   - a ses gestes en pause : ses AnimationPlayer passent en mode « manuel »
##     (ils n'avancent plus tout seuls), puis reprennent leur mode à la fin.
## Le gel se compte avec la vraie horloge de l'ordinateur, comme dans `Rythme`.
## Le réglage du joueur `Rythme.force_arret_image` s'applique aussi ici.
##
## Utilisation :
##     GelDeCoup.figer([heros, creature], 0.05)
##     if GelDeCoup.est_fige(self): return     # tout en haut de _physics_process

## Un gel ne dure jamais plus que ça, en secondes.
const DUREE_MAX: float = 0.2

# Quand finit le gel de chaque personnage : { identifiant : instant en µs }.
static var _fin_du_gel: Dictionary = {}
# Le mode d'origine de chaque AnimationPlayer mis en pause : { identifiant : mode }.
static var _modes_d_origine: Dictionary = {}


## Fige ces personnages pendant `duree` secondes.
static func figer(personnages: Array, duree: float) -> void:
	duree = minf(duree, DUREE_MAX) * Rythme.force_arret_image
	if duree <= 0.0:
		return
	var fin: int = Time.get_ticks_usec() + roundi(duree * 1000000.0)
	for personnage: Variant in personnages:
		if not (personnage is Node) or not is_instance_valid(personnage):
			continue
		var noeud: Node = personnage
		var id: int = noeud.get_instance_id()
		_fin_du_gel[id] = maxi(int(_fin_du_gel.get(id, 0)), fin)
		for joueur: Node in noeud.find_children("*", "AnimationPlayer", true, false):
			var cle: int = joueur.get_instance_id()
			if not _modes_d_origine.has(cle):
				_modes_d_origine[cle] = (joueur as AnimationPlayer).callback_mode_process
				(joueur as AnimationPlayer).callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


## Vrai tant que ce personnage est figé. À la fin du gel, ses gestes reprennent.
static func est_fige(personnage: Node) -> bool:
	var id: int = personnage.get_instance_id()
	if not _fin_du_gel.has(id):
		return false
	if Time.get_ticks_usec() < int(_fin_du_gel[id]):
		return true
	_fin_du_gel.erase(id)
	_liberer(personnage)
	return false


## Quelle part du gel reste (1 = il commence, 0 = fini). Sert au tremblement.
static func part_restante(personnage: Node, duree_du_gel: float) -> float:
	var id: int = personnage.get_instance_id()
	if not _fin_du_gel.has(id) or duree_du_gel <= 0.0:
		return 0.0
	var reste: float = (int(_fin_du_gel[id]) - Time.get_ticks_usec()) / 1000000.0
	return clampf(reste / duree_du_gel, 0.0, 1.0)


static func _liberer(personnage: Node) -> void:
	for joueur: Node in personnage.find_children("*", "AnimationPlayer", true, false):
		var cle: int = joueur.get_instance_id()
		if _modes_d_origine.has(cle):
			(joueur as AnimationPlayer).callback_mode_process = _modes_d_origine[cle]
			_modes_d_origine.erase(cle)
