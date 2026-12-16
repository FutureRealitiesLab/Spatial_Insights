shader_type spatial;
// Synapsen (N3s) als Kugeln. INSTANCE_CUSTOM.r: Index der sendenden Zelle (praesynaptisch),
// .g: der empfangenden Zelle. Die Kugel leuchtet und waechst, wenn die sendende Zelle aktiv ist.
render_mode unshaded, cull_back;

#include "res://colormap.gdshaderinc"
#include "res://neuron_activity.gdshaderinc"
uniform vec3 base_color : source_color = vec3(0.45, 1.0, 0.95);   // tuerkis, hebt sich vom Grau der Zellen ab
uniform float grow = 1.2;

varying float activity;
varying vec3 view_normal;

void vertex() {
	activity = neuron_activity(INSTANCE_CUSTOM.r);
	VERTEX *= 1.0 + grow * activity;
	view_normal = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float facing = abs(normalize(view_normal).z);
	float a = map_value(activity);
	vec3 col = apply_colormap(activity).rgb;
	ALBEDO = mix(base_color * (0.45 + 0.55 * facing), col * (1.2 + a), smoothstep(0.05, 0.5, a));
}
