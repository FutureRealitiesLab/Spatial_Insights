shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

// Band zur Kamera gedreht (pro Auge). Die Eckpunkte liegen in Weltkoordinaten (die Strichwurzel
// sitzt im Ursprung, ohne Drehung). NORMAL trägt die Strichrichtung, UV = (Seite -1/+1, Breite).
// Der Querverlauf (Mitte hell, Rand dunkel) hält zwei hintereinanderliegende Striche getrennt.

uniform vec3 albedo : source_color = vec3(1.0);

varying float v_side;

void vertex() {
	vec3 t = normalize(NORMAL);
	vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - VERTEX);
	vec3 s = cross(t, to_cam);
	float l = length(s);
	s = l > 0.0001 ? s / l : vec3(0.0, 1.0, 0.0);
	VERTEX += s * UV.x * UV.y * 0.5;
	v_side = UV.x;
}

void fragment() {
	float a = abs(v_side);
	float shade = mix(1.15, 0.45, smoothstep(0.3, 1.0, a));
	ALBEDO = albedo * shade;
}
