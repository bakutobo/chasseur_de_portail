extends Node
class_name PouvoirFruit
## PouvoirFruit : ce que tous les fruits ont en commun. Chaque fruit a son
## propre script (fruit_seuil.gd, fruit_echo.gd, fruit_ronce.gd,
## fruit_braise.gd, fruit_serment.gd) qui écrit
## `extends PouvoirFruit` et remplit ces cinq fonctions :
##
##   - `_commencer()` : le héros vient de manger le fruit (le passif s'allume) ;
##   - `_finir()` : il en mange un autre (le passif s'éteint) ;
##   - `lancer_pouvoir()` : la touche R ;
##   - `lancer_competence()` : la touche A ; répond vrai si elle a servi (et
##     doit donc se recharger) ;
##   - `lancer_ultime()` : la touche V, quand la jauge est pleine.
##
## Et des moments où le fruit est prévenu (pour les passifs, surtout) :
##   - `_quand_le_heros_frappe(coup, cible)` : un coup normal du héros touche ;
##   - `_quand_le_heros_esquive()` : le héros commence une esquive ;
##   - `_quand_le_heros_pare(attaquant)` : il vient de réussir une parade ;
##   - `_quand_le_heros_tombe()` : il est à 0 PV (arrêter les pouvoirs en cours).
##
## Le nœud est rangé sous `Pouvoirs`, dans le héros. Il disparaît quand le
## héros mange un autre fruit.

const SCENE_PORTAIL: PackedScene = preload("res://scenes/effets/portail/portail.tscn")

var heros: Heros = null
var pouvoirs: PouvoirsHeros = null
var couleur: Color = Color.WHITE
## Faux dès que le héros a mangé un autre fruit.
var est_actif: bool = true

## Un fruit remplacé attend un peu avant de disparaître : ses effets en cours
## (une attente, une animation) ont le temps de se terminer proprement.
const DELAI_AVANT_DE_DISPARAITRE: float = 15.0


func commencer(le_heros: Heros, les_pouvoirs: PouvoirsHeros, sa_couleur: Color) -> void:
	heros = le_heros
	pouvoirs = les_pouvoirs
	couleur = sa_couleur
	_commencer()


func finir() -> void:
	est_actif = false
	_finir()
	get_tree().create_timer(DELAI_AVANT_DE_DISPARAITRE).timeout.connect(queue_free)


# --- À réécrire dans chaque fruit -------------------------------------------

func lancer_pouvoir() -> void:
	pass


## Un deuxième appui sur R, avant la fin de la recharge : la suite du pouvoir,
## s'il en a une. Répond vrai si elle est partie. La barre est prévenue avec
## `Evenements.suite_du_pouvoir` (voir la percée du Fruit de Braise).
func enchainer_le_pouvoir() -> bool:
	return false


func lancer_competence() -> bool:
	return false


func lancer_ultime() -> void:
	pass


func _commencer() -> void:
	pass


func _finir() -> void:
	pass


func _quand_le_heros_frappe(_coup: Coup, _cible: Ennemi) -> void:
	pass


func _quand_le_heros_esquive() -> void:
	pass


func _quand_le_heros_pare(_attaquant: Node3D) -> void:
	pass


func _quand_le_heros_tombe() -> void:
	pass


## La fin d'un élan (Ruée, Charge) : sans ça, le héros lancé à pleine vitesse
## glisserait encore plusieurs mètres.
func couper_l_elan() -> void:
	var elan: Vector3 = Vector3(heros.velocity.x, 0.0, heros.velocity.z).limit_length(Heros.VITESSE_MARCHE)
	heros.velocity = Vector3(elan.x, heros.velocity.y, elan.z)


# --- Outils pour les fruits -------------------------------------------------

## Le monde où vit le héros (pour y poser des effets).
func monde() -> Node:
	return heros.get_parent()


## Les ennemis vivants à moins de `rayon` mètres de `centre`.
func ennemis_autour(centre: Vector3, rayon: float) -> Array[Ennemi]:
	var liste: Array[Ennemi] = []
	for corps: Node3D in ZonesTouche.cercle(heros.get_world_3d(), centre, rayon,
			ZonesTouche.MASQUE_ENNEMIS):
		var ennemi: Ennemi = corps as Ennemi
		if ennemi != null and not ennemi.est_mort:
			liste.append(ennemi)
	return liste


## La direction de `de` vers `vers`, à plat sur le sol (longueur 1).
func a_plat(de: Vector3, vers: Vector3, secours: Vector3 = Vector3.FORWARD) -> Vector3:
	var fleche: Vector3 = vers - de
	fleche.y = 0.0
	return fleche.normalized() if not fleche.is_zero_approx() else secours


## Ouvre un portail (la déchirure) à `position`, le laisse ouvert `duree`
## secondes, puis le referme. 0 = il reste ouvert (à refermer soi-même).
## `est_au_sol` : couché par terre, comme un trou.
func ouvrir_un_portail(position: Vector3, rayon: float, duree: float,
		est_au_sol: bool = false, duree_ouverture: float = 0.35) -> Portail:
	var portail: Portail = SCENE_PORTAIL.instantiate()
	portail.rayon = rayon
	portail.couleur = couleur
	portail.est_ouvert = false
	portail.est_au_sol = est_au_sol
	monde().add_child(portail)
	portail.global_position = position
	portail.ouvrir(duree_ouverture)
	if duree > 0.0:
		refermer_plus_tard(portail, duree)
	return portail


## Referme un portail dans `duree` secondes, puis l'enlève.
func refermer_plus_tard(portail: Portail, duree: float) -> void:
	var suite: Tween = portail.create_tween()
	suite.tween_interval(duree)
	suite.tween_callback(portail.fermer)
	suite.tween_interval(Portail.DUREE_FERMETURE + 0.1)
	suite.tween_callback(portail.queue_free)


## Attend `duree` secondes (au rythme du jeu). Répond faux si le fruit a été
## remplacé entre-temps : il faut alors s'arrêter.
func attendre(duree: float) -> bool:
	await get_tree().create_timer(duree, false, true).timeout
	return est_actif
