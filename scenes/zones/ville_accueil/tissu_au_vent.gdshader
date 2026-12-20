// Les tissus de la ville (bannières, auvents, linge) qui bougent au vent.
//
// Dans Blender, chaque sommet de tissu a reçu un « poids » de vent, rangé
// dans sa couleur (rouge) : 0 là où il est cousu ou pincé, 1 là où il pend
// librement. Ici, des vagues qui avancent avec le temps poussent chaque
// sommet le long de sa normale, d'autant plus qu'il est libre. On penche aussi
// la normale pour que la lumière glisse sur les plis.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform vec3 couleur : source_color = vec3(0.5, 0.1, 0.1);
uniform sampler2D texture_tissu : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normale_tissu : hint_normal, filter_linear_mipmap, repeat_enable;
// La taille de la trame : une image couvre 1 / echelle mètres.
uniform float echelle = 2.0;
uniform float force_du_vent = 0.16;
uniform float vitesse_du_vent = 1.0;
// Le vent pousse aussi un peu tout le tissu dans ce sens.
uniform vec3 sens_du_vent = vec3(0.8, 0.0, -0.35);
uniform float poussee = 0.06;

varying vec3 position_avant;
varying vec3 normale_monde;

void vertex() {
	vec3 monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	position_avant = monde;
	float poids = COLOR.r;
	float t = TIME * vitesse_du_vent;
	float phase = dot(monde.xz, vec2(0.7, 0.45));
	// Deux vagues qui descendent le tissu, et une rafale lente.
	float rafale = 0.65 + 0.35 * sin(t * 0.45 + phase * 0.3);
	float a1 = t * 2.6 + monde.y * 2.2 + phase * 1.9;
	float a2 = t * 4.1 - monde.y * 3.3 + monde.x * 1.1 + monde.z * 0.8;
	float onde = (sin(a1) * 0.65 + sin(a2) * 0.35) * rafale;
	float pente = (cos(a1) * 2.2 * 0.65 - cos(a2) * 3.3 * 0.35) * rafale;
	vec3 vent_local = (inverse(MODEL_MATRIX) * vec4(normalize(sens_du_vent), 0.0)).xyz;
	// Toutes les bandes d'un même auvent doivent onduler ensemble, même si
	// Blender a tourné leurs faces dans des sens différents : on remet chaque
	// normale du même côté avant de pousser.
	vec3 normale_monde_avant = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 pousse = dot(normale_monde_avant, vec3(0.3, 1.0, 0.2)) < 0.0 ? -NORMAL : NORMAL;
	VERTEX += pousse * onde * poids * force_du_vent;
	VERTEX += vent_local * poids * poussee * (0.6 + 0.4 * sin(t * 1.3 + phase));
	NORMAL = normalize(NORMAL - vec3(0.0, 1.0, 0.0) * pente * poids * force_du_vent * 0.8);
	normale_monde = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// La trame est projetée sur le plan le plus en face du tissu.
	vec3 n = abs(normale_monde);
	vec2 uv = n.x > n.z ? position_avant.zy : position_avant.xy;
	if (n.y > max(n.x, n.z)) {
		uv = position_avant.xz;
	}
	uv *= echelle;
	vec3 trame = texture(texture_tissu, uv).rgb;
	ALBEDO = couleur * trame * 1.35;
	NORMAL_MAP = texture(normale_tissu, uv).xyz;
	NORMAL_MAP_DEPTH = 0.6;
	ROUGHNESS = 0.92;
	// Un peu de lumière passe à travers la toile, comme au soleil.
	BACKLIGHT = couleur * 0.35;
}
