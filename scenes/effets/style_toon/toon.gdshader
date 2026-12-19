shader_type spatial;
// Le style « dessin animé » : des aplats de couleur au lieu d'un dégradé.
//
// Un rendu normal éclaire une boule en dégradé, du clair au sombre.
// Ici, on coupe ce dégradé en DEUX : un côté éclairé, un côté à l'ombre,
// avec une frontière nette entre les deux. C'est tout le secret du style.
//
// On ne pose pas ce shader à la main : `StyleToon.appliquer(noeud)` le fait
// pour tous les modèles (voir style_toon.gd), en recopiant leurs couleurs.

// La couleur de la matière (recopiée depuis le modèle).
uniform vec4 couleur : source_color = vec4(1.0);
uniform sampler2D texture_couleur : source_color, hint_default_white;
// Les parties qui brillent toutes seules (yeux, runes, cœur du boss).
uniform vec3 lueur : source_color = vec3(0.0);
uniform float force_lueur = 0.0;
// 0 = mat, 1 = métal poli : un reflet net apparaît.
uniform float brillance : hint_range(0.0, 1.0) = 0.0;

// Où tombe la frontière entre lumière et ombre (0 = au milieu de la boule).
uniform float seuil_ombre : hint_range(-1.0, 1.0) = 0.1;
// La largeur de la frontière. 0.01 = trait net, 0.3 = presque un dégradé.
uniform float douceur : hint_range(0.005, 0.5) = 0.03;
// La force du liseré clair sur le bord des formes, du côté de la lumière.
uniform float force_lisere : hint_range(0.0, 1.0) = 0.3;

void fragment() {
	ALBEDO = couleur.rgb * texture(texture_couleur, UV).rgb;
	EMISSION = lueur * force_lueur;
	// On coupe les reflets réalistes : c'est `light()` qui dessine les nôtres.
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	METALLIC = 0.0;
}

// Appelée une fois par lumière qui touche ce point.
void light() {
	// 1 si la surface regarde la lumière en face, 0 de profil, -1 de dos.
	float face_a_la_lumiere = dot(NORMAL, LIGHT);
	// La coupure : en dessous du seuil c'est l'ombre, au-dessus la lumière.
	float eclaire = smoothstep(seuil_ombre - douceur, seuil_ombre + douceur, face_a_la_lumiere);
	DIFFUSE_LIGHT += eclaire * ATTENUATION * LIGHT_COLOR / PI;

	// Le liseré : une fine bande claire là où la forme tourne le dos à la caméra.
	float bord = 1.0 - dot(NORMAL, VIEW);
	float lisere = smoothstep(0.66, 0.70, bord) * eclaire;
	DIFFUSE_LIGHT += lisere * force_lisere * ATTENUATION * LIGHT_COLOR / PI;

	// Le reflet du métal : une tache nette, pas un dégradé.
	float vers_le_reflet = dot(NORMAL, normalize(LIGHT + VIEW));
	float reflet = smoothstep(0.955, 0.965, vers_le_reflet) * eclaire;
	SPECULAR_LIGHT += reflet * brillance * 0.6 * ATTENUATION * LIGHT_COLOR;
}
