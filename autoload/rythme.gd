extends Node
## Rythme : les effets qui font « sentir » un coup.
##
## Ce script est un autoload : Godot le charge tout seul au lancement,
## et on peut l'appeler depuis n'importe quel script en écrivant `Rythme`.
##
## Il sait faire quatre choses, que tout le jeu peut demander :
##
##     Rythme.figer(0.05)     arrêt sur image : le jeu se fige un court instant
##     Rythme.ralentir(0.4)   ralenti : le temps passe à 20 % de sa vitesse (ou celle qu'on veut)
##     Rythme.secouer(0.25)   la caméra tremble
##     Rythme.zoomer(0.5)     la caméra « zoome » d'un coup, puis revient
##
## Pourquoi un autoload : le temps du jeu est le même pour tout le monde.
## Si le héros, une ombre et un boss voulaient chacun figer le jeu de leur
## côté, ils se marcheraient dessus. Ici, une seule horloge décide.
##
## Comment ça marche : `Engine.time_scale` est la vitesse du temps du jeu.
## 1 = normal, 0.2 = ralenti, 0 = figé. Mais attention : si le temps est
## figé, les chronos du jeu sont figés aussi ! Ce script compte donc avec
## la vraie horloge de l'ordinateur (`Time.get_ticks_usec`), qui ne s'arrête
## jamais.
##
## La caméra du héros lit `decalage_camera` et `zoom` à chaque image.

## Vitesse du temps pendant un ralenti (cahier des charges : 20 %).
const VITESSE_RALENTI: float = 0.2
## Un arrêt sur image ne dure jamais plus que ça, en secondes.
const ARRET_IMAGE_MAX: float = 0.2
## Le tremblement et le zoom s'éteignent à cette vitesse (par seconde).
const VITESSE_RETOUR_TREMBLEMENT: float = 3.0
const VITESSE_RETOUR_ZOOM: float = 5.0
## Si l'ordinateur rame, on ne rattrape pas plus que ça d'un seul coup.
const DELTA_REEL_MAX: float = 0.1

## Réglages du joueur : 1 = normal, 0.5 = réduit, 0 = coupé.
var force_arret_image: float = 1.0
var force_tremblement: float = 1.0

## De combien décaler la caméra à cette image (x = côté, y = hauteur).
var decalage_camera: Vector2 = Vector2.ZERO
## Force du zoom en cours, de 0 (rien) à 1 (fort).
var zoom: float = 0.0

var _temps_fige: float = 0.0
var _temps_ralenti: float = 0.0
var _vitesse_du_ralenti: float = VITESSE_RALENTI
var _tremblement: float = 0.0
var _dernier_instant: int = 0


func _ready() -> void:
	# Ce script doit continuer à tourner même si le jeu est en pause.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dernier_instant = Time.get_ticks_usec()


func _process(_delta: float) -> void:
	# Le vrai temps écoulé depuis la dernière image (en secondes).
	var maintenant: int = Time.get_ticks_usec()
	var delta_reel: float = minf((maintenant - _dernier_instant) / 1000000.0, DELTA_REEL_MAX)
	_dernier_instant = maintenant

	_temps_fige = maxf(0.0, _temps_fige - delta_reel)
	_temps_ralenti = maxf(0.0, _temps_ralenti - delta_reel)
	_regler_vitesse_du_temps()

	_tremblement = maxf(0.0, _tremblement - VITESSE_RETOUR_TREMBLEMENT * delta_reel)
	zoom = maxf(0.0, zoom - VITESSE_RETOUR_ZOOM * delta_reel)
	var force: float = _tremblement * force_tremblement
	decalage_camera = Vector2(randf() - 0.5, randf() - 0.5) * force


## Arrêt sur image : fige le jeu pendant `duree` secondes.
func figer(duree: float) -> void:
	_temps_fige = maxf(_temps_fige, minf(duree, ARRET_IMAGE_MAX) * force_arret_image)
	_regler_vitesse_du_temps()


## Ralenti : pendant `duree` secondes (de vraie horloge), le temps passe à
## `vitesse` (20 % si on ne dit rien). Le dernier ralenti demandé décide.
func ralentir(duree: float, vitesse: float = VITESSE_RALENTI) -> void:
	_vitesse_du_ralenti = vitesse
	_temps_ralenti = maxf(_temps_ralenti, duree)
	_regler_vitesse_du_temps()


## Fait trembler la caméra. 0.25 = un coup normal, 0.5 = un critique, 0.8 = un contre.
func secouer(force: float) -> void:
	_tremblement = maxf(_tremblement, force)


## Petit coup de zoom de la caméra. 0.3 = léger, 0.7 = fort.
func zoomer(force: float) -> void:
	zoom = maxf(zoom, minf(force, 1.0))


## Vrai pendant un arrêt sur image.
func est_fige() -> bool:
	return _temps_fige > 0.0


func _regler_vitesse_du_temps() -> void:
	if _temps_fige > 0.0:
		Engine.time_scale = 0.0
	elif _temps_ralenti > 0.0:
		Engine.time_scale = _vitesse_du_ralenti
	else:
		Engine.time_scale = 1.0
