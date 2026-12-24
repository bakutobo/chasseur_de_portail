extends Marchand
class_name MarchandBrumefer
## MarchandBrumefer : un `Marchand` de Brumefer (même touche, même boutique).
## Vertombre, la ville de la forêt, s'en sert aussi.
##
## En plus du marchand du bourg :
##   - `titre_boutique` : le titre en haut de la boutique ;
##   - `replique_rallumee` : ce que dit l'habitant quand la ville est
##     sauvée, donc quand sa zone répond vrai à `est_sauvee()` (vide : il dit toujours `replique`) ;
##   - la bulle reste assez longtemps pour lire deux phrases.

const DUREE_DE_LECTURE: float = 6.5

@export var titre_boutique: String = "Le forgeron"
@export_multiline var replique_rallumee: String = ""


func _ouvrir_la_boutique() -> void:
	_rappel.visible = false
	_boutique = BOUTIQUE.new() as Boutique
	_boutique.titre = titre_boutique
	get_tree().root.add_child(_boutique)
	_boutique.fermee.connect(func() -> void: _rappel.visible = _heros_proche)
	_faire_parler(2.0)
	Sons.jouer("bonjour_marchand", global_position)


func _dire(texte: String) -> void:
	if _bulle.visible:
		return
	var zone: Node = Partie.zone_actuelle
	if replique_rallumee != "" and zone != null and zone.has_method(&"est_sauvee") and zone.call(&"est_sauvee"):
		texte = replique_rallumee
	_bulle.text = texte
	_bulle.visible = true
	_bulle.modulate.a = 1.0
	_rappel.visible = false
	_faire_parler(DUREE_DE_LECTURE)
	Sons.jouer("bonjour_marchand", global_position)
	var effacement: Tween = create_tween()
	effacement.tween_interval(DUREE_DE_LECTURE)
	effacement.tween_property(_bulle, "modulate:a", 0.0, 0.4)
	effacement.tween_callback(func() -> void:
		_bulle.visible = false
		_rappel.visible = _heros_proche)
