// Aktivitaet je Neuron (N3a) fuer neuron.gdshader und synapse.gdshader.
// R8-Textur, Zeitschritt f liegt in Block f / act_rows (Bloecke nebeneinander, je
// act_neurons Spalten breit), Zeile f % act_rows. Werte zwischen zwei Schritten interpoliert.
uniform sampler2D act_tex : filter_nearest, repeat_disable;
uniform int act_neurons = 1;
uniform int act_rows = 1;
uniform int act_steps = 0;          // 0 = keine Aktivitaet
uniform float act_frame = 0.0;      // Zeitschritt (mit Nachkomma)

float act_at(int neuron, int step) {
	int block = step / act_rows;
	return texelFetch(act_tex, ivec2(block * act_neurons + neuron, step - block * act_rows), 0).r;
}

float neuron_activity(float index) {
	if (act_steps <= 0) {
		return 0.0;
	}
	int neuron = clamp(int(index + 0.5), 0, act_neurons - 1);
	float f = mod(act_frame, float(act_steps));
	int f0 = int(floor(f));
	int f1 = (f0 + 1) % act_steps;
	return mix(act_at(neuron, f0), act_at(neuron, f1), fract(f));
}
