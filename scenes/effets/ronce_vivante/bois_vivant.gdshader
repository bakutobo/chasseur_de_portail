shader_type spatial;
// Le bois du Fruit de Ronce : une écorce sombre et crevassée qui POUSSE. Chaque
// point du modèle connaît le centre de sa branche et son moment
// (`ronce_vivante.py`) : avant ce moment, la branche n'a aucune épaisseur ;
// après, elle grossit, se tord, puis se pose.
//
// La sève volée bat au fond des crevasses et court vers le pied (`seve`).
// Quand c'est fini, le bois sèche, pâlit et tombe en miettes (`fletri`).
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D ecorce : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte = vec3(0.52, 0.39, 0.36);
uniform vec3 couleur_seve : source_color = vec3(0.85, 0.045, 0.08);
uniform float force_seve = 5.0;
// Un soupçon de lumière à lui : on lit sa forme même dans le noir.
uniform float lueur = 0.15;
// Combien de mètres couvre la photo de l'écorce.
uniform float taille = 0.9;
// La clarté moyenne de la photo : ce qui est plus sombre est une crevasse.
uniform float clarte_moyenne = 0.19;
// Tout près de la caméra, le bois s'efface en pointillés : il ne bouche pas l'écran.
uniform float camera_pres = 0.7;
uniform float camera_loin = 1.8;

instance uniform float pousse : instance_index(0) = 1.0;     // 0 : sous terre, 1 : tout est sorti.
instance uniform float seve : instance_index(2) = 0.0;       // 0 : du bois, 1 : la sève bat.
instance uniform float fletri : instance_index(1) = 0.0;     // 1 : tombé en miettes.

varying float moment;
varying float abri;
varying float nuance;
varying float pointe;
varying vec3 ici;

void vertex() {
	float age = pousse * (1.0 + UV2.y + 0.02) - UV2.x;
	float k = smoothstep(0.0, 1.0, clamp(age / UV2.y, 0.0, 1.0));
	k *= 1.0 - 0.45 * fletri;
	vec3 centre = CUSTOM0.xyz;
	vec3 p = centre + (VERTEX - centre) * k;
	// Il se tord tant qu'il pousse, puis se calme.
	float vif = CUSTOM0.w * (1.0 - smoothstep(0.1, 0.75, age));
	float quand = TIME * 13.0 + UV2.x * 17.0;
	p += vec3(sin(quand + centre.y * 2.0), sin(quand * 0.8 + 2.0), cos(quand * 1.1 + centre.z)) * vif;
	VERTEX = p;
	ici = p;
	moment = UV2.x;
	abri = COLOR.r;
	nuance = COLOR.g;
	pointe = COLOR.b;
}

void fragment() {
	float seuil = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (smoothstep(camera_pres, camera_loin, -VERTEX.z) < seuil) {
		discard;
	}
	vec2 uv = UV / taille + vec2(floor(nuance * 7.0) * 0.5, nuance * 3.7);
	vec4 grand = texture(bruit, UV * 0.13 + nuance);
	vec4 fin = texture(bruit, UV * vec2(1.1, 0.7) + nuance * 2.0);
	// Il tombe en miettes par plaques, les pointes d'abord.
	float reste = fin.r * 0.6 + grand.g * 0.4 + 0.25 - pointe * 0.25;
	float mort = fletri * 1.35 - reste;
	if (mort > 0.0) {
		discard;
	}
	vec3 photo = texture(ecorce, uv).rgb;
	float clair = dot(photo, vec3(0.3, 0.5, 0.2)) / clarte_moyenne;
	float creux = 1.0 - smoothstep(0.30, 0.95, clair);
	vec3 couleur = photo * teinte * (0.55 + 0.75 * grand.r) * (0.75 + 0.5 * nuance) * vec3(0.94, 1.02, 0.9);
	couleur = mix(couleur, couleur * vec3(1.5, 1.28, 1.12), pointe * 0.6);     // Le bois neuf est plus clair.
	float sec = smoothstep(0.0, 0.45, fletri);
	couleur = mix(couleur, vec3(dot(couleur, vec3(0.4))) * vec3(1.5, 1.4, 1.25) + 0.012, sec * 0.85);
	couleur *= 1.0 - 0.75 * smoothstep(-0.10, 0.0, mort) * sec;               // Le bord des trous est brûlé.
	ALBEDO = couleur * (1.0 - 0.45 * abri);
	NORMAL_MAP = texture(relief, uv).rgb;
	NORMAL_MAP_DEPTH = 1.6;
	ROUGHNESS = mix(0.72, 0.95, sec);
	SPECULAR = 0.32;
	AO = (1.0 - 0.55 * creux) * (1.0 - 0.5 * abri);

	// La sève : au fond des crevasses, par vagues qui descendent vers le pied.
	float vague = fract(moment * 2.6 + TIME * 1.5 + grand.b * 0.35);
	vague = smoothstep(0.0, 0.25, vague) * (1.0 - smoothstep(0.35, 0.95, vague));
	float veine = smoothstep(0.35, 0.95, creux) * smoothstep(0.30, 0.62, grand.a * 0.5 + fin.g * 0.5);
	float vie = seve * (1.0 - sec);
	EMISSION = couleur_seve * force_seve * vie * veine * (0.16 + vague * 1.25)
			+ couleur_seve * vie * vague * 0.012
			+ couleur * lueur * (0.4 + 1.6 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0));
}
