extends ProgressBar
class_name LigneBouclier
## LigneBouclier : la fine ligne sous la vie, qui montre la force qu'il reste
## dans le bras du bouclier (voir `FatigueBouclier`).
##
## Elle n'apparaît que bouclier levé, ou quand le bras vient de céder, et
## s'efface peu après. Pleine = bras reposé. Elle devient rouge quand le bras
## va bientôt céder, et bat quand il a cédé.

const COULEUR: Color = StyleJeu.LAITON_CLAIR
const DUREE_APPARITION: float = 0.1
## Elle reste un instant après avoir baissé le bouclier : on voit le bras se reposer.
const DUREE_AVANT_DE_S_EFFACER: float = 0.7
const DUREE_POUR_S_EFFACER: float = 0.35
const BATTEMENTS_PAR_SECONDE: float = 5.0

var _est_utile: bool = false
var _est_ouvert: bool = false
var _temps_sans_servir: float = 999.0

@onready var _remplissage: StyleBoxFlat = StyleJeu.habiller_barre(self, COULEUR, 0)


func _ready() -> void:
	modulate.a = 0.0
	Evenements.fatigue_bouclier_changee.connect(_on_fatigue_bouclier_changee)


func _process(delta: float) -> void:
	_temps_sans_servir = 0.0 if _est_utile else _temps_sans_servir + delta
	var se_voit: bool = _temps_sans_servir < DUREE_AVANT_DE_S_EFFACER
	modulate.a = move_toward(modulate.a, 1.0 if se_voit else 0.0,
			delta / (DUREE_APPARITION if se_voit else DUREE_POUR_S_EFFACER))
	if _est_ouvert:
		var battement: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * BATTEMENTS_PAR_SECONDE)
		_remplissage.bg_color = StyleJeu.SANG_VIF.lerp(StyleJeu.SANG, battement)


func _on_fatigue_bouclier_changee(fatigue: float, est_leve: bool, est_ouvert: bool) -> void:
	value = 1.0 - fatigue
	_est_ouvert = est_ouvert
	_est_utile = est_leve or est_ouvert
	_remplissage.bg_color = COULEUR.lerp(StyleJeu.SANG_VIF,
			smoothstep(0.3, FatigueBouclier.SEUIL_PRESQUE_A_BOUT + 0.1, fatigue))
