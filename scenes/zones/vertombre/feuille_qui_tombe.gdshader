// Une feuille qui tombe en tournoyant (les particules d'`AmbianceVertombre`).
// Sa forme est dessinée ici ; sa couleur vient de la particule.
shader_type spatial;
render_mode cull_disabled, shadows_disabled, diffuse_lambert;

uniform vec3 lueur : source_color = vec3(0.0);

void vertex() {
	// Elle tourne sur elle-même, chacune à sa vitesse, en se balançant.
	float graine = fract(float(INSTANCE_ID) * 0.61803);
	float a = TIME * mix(1.3, 3.4, graine) + graine * 60.0;
	float b = sin(TIME * mix(0.9, 1.9, graine) + graine * 40.0) * 1.1;
	mat3 tour = mat3(vec3(cos(a), 0.0, -sin(a)), vec3(0.0, 1.0, 0.0), vec3(sin(a), 0.0, cos(a)));
	mat3 penche = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(b), sin(b)), vec3(0.0, -sin(b), cos(b)));
	VERTEX = tour * penche * VERTEX;
	NORMAL = tour * penche * NORMAL;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float large = 0.52 * (1.0 - p.y * p.y) * (1.0 + 0.22 * sin(p.y * 15.0));
	float dedans = step(abs(p.x), large);
	float queue = step(abs(p.x), 0.05) * step(0.6, p.y);
	if (max(dedans, queue) * COLOR.a < 0.5 || -VERTEX.z < 0.7) {
		discard;
	}
	float nervure = smoothstep(0.0, 0.07, abs(p.x));
	ALBEDO = COLOR.rgb * (0.7 + 0.3 * nervure);
	EMISSION = lueur * COLOR.rgb;
	BACKLIGHT = COLOR.rgb * 0.5;
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
}
