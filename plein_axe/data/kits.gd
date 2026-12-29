extends RefCounted
## Contraste des maillots. Les clés renvoyées sont des propriétés de TeamData.

## En dessous, deux maillots se confondent à l'écran.
const MIN_CONTRAST := 0.25

## Motifs où la seconde couleur couvre assez de surface pour tromper l'œil.
const TWO_TONE := ["stripes", "hoops", "halves", "checks", "gradient", "sash", "center_band"]


static func color_distance(a: Color, b: Color) -> float:
	# « redmean » : proche de la perception humaine, pour un coût dérisoire.
	var rm := (a.r + b.r) * 0.5
	var dr := a.r - b.r
	var dg := a.g - b.g
	var db := a.b - b.b
	return sqrt((2.0 + rm) * dr * dr + 4.0 * dg * dg + (3.0 - rm) * db * db) / 3.0


static func _mix(kit: Dictionary) -> Color:
	var share := 0.15
	var p: String = kit.get("pattern", "plain")
	if p in ["stripes", "hoops", "halves", "checks", "gradient"]:
		share = 0.5
	elif p != "plain":
		share = 0.3
	return (kit["c1"] as Color).lerp(kit["c2"], share)


static func contrast(a: Dictionary, b: Dictionary) -> float:
	var ca: Array[Color] = [a["c1"]]
	var cb: Array[Color] = [b["c1"]]
	if a.get("pattern", "plain") in TWO_TONE:
		ca.append(a["c2"])
	if b.get("pattern", "plain") in TWO_TONE:
		cb.append(b["c2"])
	var best := color_distance(_mix(a), _mix(b))
	if ca.size() == 1 or cb.size() == 1:
		# Un rayé face à un uni : la couleur commune gêne, l'autre moitié du maillot aide.
		var nearest := best
		for x in ca:
			for y in cb:
				nearest = minf(nearest, color_distance(x, y))
		best = (best + nearest) * 0.5
	else:
		# Deux maillots bicolores : une seule couleur commune (le blanc, souvent) ne les confond pas.
		best = maxf(best, minf(color_distance(a["c1"], b["c1"]), color_distance(a["c2"], b["c2"])))
	return best


## [clé domicile, clé extérieur] : maillots habituels si possible, sinon la paire la plus lisible.
static func kits_for(home: TeamData, away: TeamData) -> Array[String]:
	var best: Array[String] = ["kit_home", "kit_away"]
	var best_score := -1.0
	for pair in [["kit_home", "kit_home"], ["kit_home", "kit_away"], ["kit_away", "kit_home"], ["kit_away", "kit_away"]]:
		var c := contrast(home.get(pair[0]), away.get(pair[1]))
		if c >= MIN_CONTRAST:
			return [pair[0], pair[1]]
		if c > best_score:
			best_score = c
			best = [pair[0], pair[1]]
	return best
