extends Creature
class_name Colosse
## Colosse : lent et très solide. Il lève ses deux poings, puis frappe le sol :
## tout ce qui est autour de lui est touché, pas seulement devant.
##
## Il réécrit `_frapper` : au lieu d'une part de tarte devant lui, sa zone est
## un cercle entier. S'éloigner pendant l'avertissement (1 seconde) suffit à
## l'éviter ; passer dans son dos ne sert à rien.
##
## Son coup arrache aussi les ronces de la Roncière (voir `RonceACasser`).
##
## Il recule très peu quand on le frappe : `facteur_recul = 0.2` dans sa scène.

const SECOUSSE_FRAPPE: float = 0.5
const ETINCELLES_FRAPPE: int = 16
const COULEUR_FRAPPE: Color = Color("ff3b6b")


func _frapper() -> void:
	# -1.0 = le cercle entier (voir `ZonesTouche.cone`). On dessine un anneau.
	_montrer_trace(portee_attaque, -1.0, DEBUT_ANNEAU)
	_creer_impact(COULEUR_FRAPPE, ETINCELLES_FRAPPE)
	Rythme.secouer(SECOUSSE_FRAPPE)
	get_tree().call_group(RonceACasser.GROUPE, &"recevoir_un_coup_lourd", global_position, portee_attaque)
	_blesser(ZonesTouche.cercle(get_world_3d(), global_position, portee_attaque,
			ZonesTouche.MASQUE_HEROS))
