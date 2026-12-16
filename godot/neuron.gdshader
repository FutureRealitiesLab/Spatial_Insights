shader_type spatial;
// Neuronen-Meshes (N3m) mit Aktivitaet je Neuron (N3a).
// NORMAL: Normale, CUSTOM0.x: Neuronen-Index (float).
// Aktivitaet: neuron_activity.gdshaderinc.
render_mode unshaded, cull_back;

#include "res://colormap.gdshaderinc"
#include "res://neuron_activity.gdshaderinc"
uniform vec3 base_color : source_color = vec3(0.55, 0.6, 0.68);
uniform float glow = 2.5;

varying float activity;
varying vec3 view_normal;

void vertex() {
	view_normal = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	activity = neuron_activity(CUSTOM0.x);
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
