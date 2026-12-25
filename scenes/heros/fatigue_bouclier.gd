extends RefCounted
class_name FatigueBouclier
## FatigueBouclier : la fatigue du bras qui tient le bouclier.
##
## Chaque coup arrêté fatigue le bras selon sa force. À bout, le bras cède : la
## moitié de ce dernier coup passe, et le héros reste OUVERT une seconde, sans
## bouclier, ni attaque, ni pouvoir. Il peut esquiver un peu avant la fin.
##
## Trois gros coups à la suite suffisent (ceux du Contremaître). Un bras reposé
## tient les trois coups du Chevalier du Néant, mais pas un quatrième.
##
## Bouclier baissé, le bras se repose vite ; levé, presque pas. On ne peut donc
## plus attendre derrière : il faut le baisser entre deux attaques, esquiver, ou
## parer au bon moment (une parade ne fatigue pas).
##
## C'est `CombatHeros` qui le tient, et `Heros.recevoir_coup` qui le charge.

## La somme des dégâts que le bras arrête avant de céder.
const FORCE_DU_BRAS: float = 64.0
## À partir de cette fatigue, ça se voit et ça s'entend : le bras tremble, le
## bruit du choc change, la ligne sous la vie rougit.
const SEUIL_PRESQUE_A_BOUT: float = 0.6
## Le bras commence à se reposer ce temps après le dernier coup arrêté.
const DELAI_AVANT_LE_REPOS: float = 0.8
## La part de fatigue qui s'en va par seconde.
const REPOS_BOUCLIER_BAISSE: float = 0.5
const REPOS_BOUCLIER_LEVE: float = 0.03
## Quand le bras a cédé : combien de temps le héros reste ouvert, et quand il
## peut de nouveau esquiver.
const DUREE_OUVERT: float = 1.0
const OUVERT_AVANT_D_ESQUIVER: float = 0.4

## De 0 (bras reposé) à 1 (il cède).
var fatigue: float = 0.0
## Vrai pendant la seconde où le bras a cédé.
var est_ouvert: bool:
	get:
		return _temps_ouvert > 0.0
## Faux seulement au tout début de cette seconde.
var peut_esquiver: bool:
	get:
		return _temps_ouvert <= DUREE_OUVERT - OUVERT_AVANT_D_ESQUIVER
## Vrai quand un ou deux coups de plus vont le faire céder.
var est_presque_a_bout: bool:
	get:
		return est_ouvert or fatigue >= SEUIL_PRESQUE_A_BOUT

var _temps_ouvert: float = 0.0
var _temps_avant_le_repos: float = 0.0


## Le bouclier vient d'arrêter un coup. Répond vrai si le bras cède.
func arreter_un_coup(degats: int) -> bool:
	fatigue = minf(1.0, fatigue + degats / FORCE_DU_BRAS)
	_temps_avant_le_repos = DELAI_AVANT_LE_REPOS
	if fatigue < 1.0:
		return false
	_temps_ouvert = DUREE_OUVERT
	_temps_avant_le_repos = 0.0  # Le bras pend : il se repose tout de suite.
	return true


## À appeler à chaque image de physique.
func avancer(delta: float, est_leve: bool) -> void:
	_temps_ouvert = maxf(0.0, _temps_ouvert - delta)
	if _temps_avant_le_repos > 0.0:
		_temps_avant_le_repos -= delta
		return
	fatigue = maxf(0.0, fatigue - (REPOS_BOUCLIER_LEVE if est_leve else REPOS_BOUCLIER_BAISSE) * delta)


## Le bras est comme neuf (nouvelle salle, le héros recommence).
func oublier() -> void:
	fatigue = 0.0
	_temps_ouvert = 0.0
	_temps_avant_le_repos = 0.0
