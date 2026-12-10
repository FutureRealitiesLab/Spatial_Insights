shader_type spatial;
// Neuronen-Meshes (N3m) mit Aktivitaet je Neuron (N3a).
// NORMAL: Normale, CUSTOM0.x: Neuronen-Index (float).
// Aktivitaet: R8-Textur, Zeitschritt f liegt in Block f / act_rows (nebeneinander,
// je act_neurons Spalten breit), Zeile f % act_rows.
render_mode unshaded, cull_back;

#include "res://colormap.gdshaderinc"
uniform sampler2D act_tex : filter_nearest, repeat_disable;
uniform int act_neurons = 1;
uniform int act_rows = 1;
uniform int act_steps = 0;          // 0 = keine Aktivitaet
uniform float act_frame = 0.0;      // Zeitschritt (mit Nachkomma, wird interpoliert)
uniform vec3 base_color : source_color = vec3(0.55, 0.6, 0.68);
uniform float glow = 2.5;

varying float activity;
varying vec3 view_normal;

float act_at(int neuron, int step) {
	int block = step / act_rows;
	return texelFetch(act_tex, ivec2(block * act_neurons + neuron, step - block * act_rows), 0).r;
}

void vertex() {
	view_normal = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	activity = 0.0;
	if (act_steps > 0) {
		int neuron = clamp(int(CUSTOM0.x + 0.5), 0, act_neurons - 1);
		float f = mod(act_frame, float(act_steps));
		int f0 = int(floor(f));
		int f1 = (f0 + 1) % act_steps;
		activity = mix(act_at(neuron, f0), act_at(neuron, f1), fract(f));
	}
}

void fragment() {
	vec3 n = normalize(view_normal);
	// Licht aus Blickrichtung: zur Kamera zeigende Flaechen hell, Raender dunkler (billig, plastisch).
	float facing = abs(n.z);
	float shade = 0.25 + 0.75 * facing;
	float rim = pow(1.0 - facing, 3.0);
	float a = map_value(activity);
	vec3 col = apply_colormap(activity).rgb;
	vec3 body = mix(base_color, col, smoothstep(0.05, 0.6, a)) * shade + rim * 0.25;
	ALBEDO = body + col * a * a * glow * 0.4;
}
