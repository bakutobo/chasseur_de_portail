extends Node
class_name RetoursCombat
## RetoursCombat : fait apparaître les chiffres de dégâts et les onomatopées.
##
## Ce nœud ne connaît ni le héros ni les ennemis. Il écoute les annonces
## d'`Evenements` (ARCHITECTURE.md, section 4, 3e façon de se parler) :
##   - `coup_porte` : un chiffre de dégâts et un mot (« POW ! ») au-dessus de la cible ;
##   - `heros_blesse` : un chiffre rouge au-dessus du héros ;
##   - `or_lache` : « +5 » doré là où une créature vient de mourir.
##
## Il est dans la scène principale, donc il marche dans toutes les zones.
## C'est un simple `Node` (pas un `Node3D`) exprès : les textes qu'on lui accroche
## gardent ainsi leur position du monde.
##
## Pour changer un mot ou une couleur, tout est dans les constantes ci-dessous.

const SCENE_TEXTE: PackedScene = preload("res://scenes/effets/texte_volant/texte_volant.tscn")

## Où apparaissent les textes, au-dessus des pieds de la cible.
const HAUTEUR_CHIFFRE: float = 2.3
const HAUTEUR_MOT: float = 1.6
## À quel point un texte est écarté au hasard (en mètres), pour ne pas tout superposer.
const ECART_CHIFFRE: float = 0.3
const ECART_MOT: float = 0.9

## Tailles de police (64 = normal).
const TAILLE_CHIFFRE: int = 44
const TAILLE_CRITIQUE: int = 60
const TAILLE_MORT: int = 68
const TAILLE_MOT: int = 44
const TAILLE_MOT_FORT: int = 72

## Mettre `true` pour revoir les mots de bande dessinée (« POW ! », « AÏE ! »)
## à chaque coup. Ils sont éteints : le jeu se veut plus réaliste.
const MOTS_VISIBLES: bool = false

const COULEUR_CHIFFRE: Color = StyleJeu.TEXTE
const COULEUR_CRITIQUE: Color = StyleJeu.LAITON_CLAIR
const COULEUR_CONTRE: Color = StyleJeu.LAITON_CLAIR
const COULEUR_MORT: Color = StyleJeu.LAITON_CLAIR
const COULEUR_HEROS_BLESSE: Color = StyleJeu.SANG_VIF
const COULEUR_OR: Color = Color(1.0, 0.82, 0.32)
const TAILLE_OR: int = 46
const HAUTEUR_OR: float = 2.9
const DUREE_OR: float = 1.3

const MOT_CRITIQUE: Array[String] = ["CRAAC !", "KRAK !", "BOUM !"]
const MOT_CONTRE: String = "BLAM !"
const MOT_MORT: String = "K.O. !"
const MOT_HEROS_BLESSE: String = "AÏE !"
## Un mot par arme, choisi au hasard. Clé = le nom de l'arme dans `armes.gd`.
const MOTS_PAR_ARME: Dictionary = {
	"Poings": ["POW !", "BAM !", "PAF !"],
	"Dague": ["TCHAK !", "SHK !", "ZIP !"],
	"Epee": ["SHING !", "ZWIP !", "SWISH !"],
	"Arc": ["TCHAK !", "THUNK !"],
	"Lance": ["FWOUSH !", "TCHAK !", "SPLATCH !"],
}
const MOTS_PAR_DEFAUT: Array[String] = ["PAF !"]


func _ready() -> void:
	Evenements.coup_porte.connect(_on_coup_porte)
	Evenements.heros_blesse.connect(_on_heros_blesse)
	Evenements.or_lache.connect(_on_or_lache)


func _on_or_lache(quantite: int, position_monde: Vector3) -> void:
	var volant: TexteVolant = SCENE_TEXTE.instantiate()
	add_child(volant)
	volant.global_position = position_monde + Vector3(0.0, HAUTEUR_OR, 0.0)
	volant.lancer("+%d or" % quantite, COULEUR_OR, TAILLE_OR, DUREE_OR)


func _on_coup_porte(coup: Coup, cible: Node3D) -> void:
	var est_mort: bool = cible is Ennemi and (cible as Ennemi).est_mort

	# Le chiffre : plus grand et plus voyant pour un critique, un contre ou le coup final.
	var couleur: Color = COULEUR_CHIFFRE
	var taille: int = TAILLE_CHIFFRE
	var texte: String = str(coup.degats)
	if coup.est_critique:
		couleur = COULEUR_CRITIQUE
		taille = TAILLE_CRITIQUE
		texte += " !"
	if coup.est_contre:
		couleur = COULEUR_CONTRE
		taille = TAILLE_CRITIQUE
	if est_mort:
		couleur = COULEUR_MORT
		taille = TAILLE_MORT
	_creer_texte(texte, cible.global_position, HAUTEUR_CHIFFRE, ECART_CHIFFRE, couleur, taille)

	# Le mot : le coup fait « POW ! », le critique et le K.O. font plus de bruit.
	var mot: String = _choisir_mot(coup, est_mort)
	var taille_mot: int = TAILLE_MOT_FORT if (coup.est_critique or coup.est_contre or est_mort) else TAILLE_MOT
	_creer_texte(mot, cible.global_position, HAUTEUR_MOT, ECART_MOT, couleur, taille_mot)


func _on_heros_blesse(coup: Coup) -> void:
	var heros: Node3D = get_tree().get_first_node_in_group("heros")
	if heros == null:
		return
	_creer_texte("-%d" % coup.degats, heros.global_position, HAUTEUR_CHIFFRE, ECART_CHIFFRE,
			COULEUR_HEROS_BLESSE, TAILLE_CRITIQUE)
	_creer_texte(MOT_HEROS_BLESSE, heros.global_position, HAUTEUR_MOT, ECART_MOT,
			COULEUR_HEROS_BLESSE, TAILLE_MOT)


# Quel mot pour ce coup ? Du plus important au moins important.
func _choisir_mot(coup: Coup, est_mort: bool) -> String:
	if est_mort:
		return MOT_MORT
	if coup.est_contre:
		return MOT_CONTRE
	if coup.est_critique:
		return MOT_CRITIQUE.pick_random()

	# L'arme du héros se lit sur celui qui a frappé.
	var combat: CombatHeros = coup.attaquant as CombatHeros
	if combat != null and combat.arme != null and MOTS_PAR_ARME.has(combat.arme.nom):
		var mots: Array = MOTS_PAR_ARME[combat.arme.nom]
		return mots.pick_random()
	return MOTS_PAR_DEFAUT.pick_random()


# Pose un texte volant près de `position_monde`, avec un petit décalage au hasard.
func _creer_texte(texte: String, position_monde: Vector3, hauteur: float, ecart: float,
		couleur: Color, taille: int) -> void:
	# Les mots sont ceux qui ne commencent ni par un chiffre ni par « - ».
	if not MOTS_VISIBLES and not (texte[0].is_valid_int() or texte[0] == "-"):
		return
	var volant: TexteVolant = SCENE_TEXTE.instantiate()
	add_child(volant)
	volant.global_position = position_monde + Vector3(
			randf_range(-ecart, ecart), hauteur, randf_range(-ecart, ecart))
	volant.lancer(texte, couleur, taille)
