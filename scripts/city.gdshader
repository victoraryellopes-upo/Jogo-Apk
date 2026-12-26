shader_type spatial;
render_mode cull_disabled;
// Um único material: janelas, portas, asfalto, calçada e telhas são desenhados aqui.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float night = 0.0;
uniform float wet = 0.0;
varying vec3 wpos;
varying flat float kind;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	kind = floor(UV2.x + 0.5);
}

float rect(vec2 p, vec2 a, vec2 b) {
	vec2 s = step(a, p) * step(p, b);
	return s.x * s.y;
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	int k = int(kind);
	float g = texture(grain, wpos.xz * 0.11 + wpos.y * 0.07).r;
	float g2 = texture(grain, wpos.xz * 0.013).r;
	vec3 col = COLOR.rgb;
	float rough = 0.9;
	float metal = 0.0;
	vec3 emit = vec3(0.0);
	vec2 u = UV;
	if (k == 0) {
		col *= 0.9 + g * 0.2;
	} else if (k == 1) { // asfalto com remendos
		col *= 0.75 + g * 0.5;
		col *= 1.0 - step(0.68, g2) * 0.18;
		rough = mix(0.95, 0.18, wet);
		col *= 1.0 - wet * 0.35;
	} else if (k == 2) { // calçada em placas
		vec2 t = fract(wpos.xz / 1.2);
		col *= 0.88 + g * 0.24;
		col *= 1.0 - (1.0 - rect(t, vec2(0.03), vec2(0.97))) * 0.3;
		rough = mix(0.9, 0.35, wet);
	} else if (k == 3 || k == 4 || k == 5) { // fachadas
		float bay = k == 5 ? 2.6 : 3.0;
		float floor_h = k == 4 ? 3.8 : 3.2;
		vec2 cell = vec2(floor(u.x / bay), floor(u.y / floor_h));
		vec2 p = vec2(mod(u.x, bay), mod(u.y, floor_h));
		col *= 0.9 + g * 0.16;
		col *= 1.0 - (1.0 - smoothstep(0.0, 0.5, u.y)) * 0.35;
		float frame = rect(p, vec2(0.7, 0.95), vec2(bay - 0.7, 2.45));
		float win = rect(p, vec2(0.8, 1.05), vec2(bay - 0.8, 2.35));
		if (k == 4) {
			vec2 q = p - vec2(bay * 0.5, 2.35);
			float arch = step(length(q), bay * 0.5 - 0.8) * step(0.0, q.y);
			win = max(win, arch);
			frame = max(frame, step(length(q), bay * 0.5 - 0.68) * step(0.0, q.y));
		}
		col = mix(col, vec3(0.75), frame * (1.0 - win));
		if (win > 0.5) {
			float bar = step(abs(p.x - bay * 0.5), 0.04) + step(abs(p.y - 1.7), 0.04);
			col = bar > 0.0 ? vec3(0.55) : vec3(0.03, 0.06, 0.09) + p.y * 0.012;
			rough = 0.12;
			metal = 0.35;
			emit = vec3(1.0, 0.72, 0.35) * night * step(0.55, hash(cell + floor(wpos.xz * 0.2))) * 0.9 * (bar > 0.0 ? 0.0 : 1.0);
		}
		col *= 1.0 - step(floor_h - 0.12, p.y) * 0.18;
	} else if (k == 6) { // torre envidraçada
		vec2 p = fract(u / vec2(1.4, 3.2));
		vec2 cell = floor(u / vec2(1.4, 3.2));
		float line = 1.0 - rect(p, vec2(0.05, 0.08), vec2(0.95, 0.96));
		col = mix(vec3(0.05, 0.13, 0.2) + hash(cell) * 0.04, vec3(0.4), line);
		rough = 0.1;
		metal = 0.6 * (1.0 - line);
		emit = vec3(0.9, 0.8, 0.55) * night * step(0.68, hash(cell)) * (1.0 - line) * 0.8;
	} else if (k == 7) { // tijolo aparente
		vec2 b = u / vec2(0.4, 0.18);
		b.x += mod(floor(b.y), 2.0) * 0.5;
		float mortar = 1.0 - rect(fract(b), vec2(0.05, 0.1), vec2(0.95, 0.9));
		col = mix(vec3(0.38, 0.1, 0.05) * (0.8 + hash(floor(b)) * 0.4), vec3(0.35, 0.32, 0.28), mortar);
	} else if (k == 8) { // telha colonial
		float row = fract(u.y / 0.45);
		float ch = sin(u.x * 22.0) * 0.5 + 0.5;
		col *= (0.65 + row * 0.45) * (0.82 + ch * 0.3) * (0.85 + g * 0.3);
		rough = 0.75;
	} else if (k == 9) { // loja: vitrine e letreiro
		float idx = floor(u.x / 3.6);
		vec2 p = vec2(mod(u.x, 3.6), u.y);
		float door = rect(p, vec2(0.3, 0.05), vec2(3.3, 2.6));
		col *= 0.9 + g * 0.15;
		if (door > 0.5) {
			float mull = step(abs(p.x - 1.8), 0.05) + step(abs(p.y - 2.2), 0.04);
			col = mull > 0.0 ? vec3(0.1) : mix(vec3(0.03, 0.05, 0.07), vec3(0.2, 0.14, 0.08), step(p.y, 1.1) * hash(floor(p * 5.0)));
			rough = 0.15;
			metal = 0.25;
			emit = vec3(1.0, 0.82, 0.5) * night * 0.45 * (mull > 0.0 ? 0.0 : 1.0);
		}
		float sign_ = rect(u, vec2(0.25, 3.0), vec2(1e4, 3.75));
		if (sign_ > 0.5) {
			float h = hash(floor(wpos.xz * 0.12));
			col = h < 0.25 ? vec3(0.45, 0.02, 0.02) : h < 0.5 ? vec3(0.02, 0.1, 0.38) : h < 0.75 ? vec3(0.5, 0.2, 0.0) : vec3(0.02, 0.2, 0.06);
			emit = col * night * 0.8;
		}
	} else if (k == 10) {
		emit = col * (0.1 + night * 2.5);
	} else { // terreno
		// terra, capim e pedrisco misturados
		float patch_ = texture(grain, wpos.xz * 0.031).r;
		float tuft = texture(grain, wpos.xz * 0.37).r;
		col = mix(col, vec3(0.09, 0.17, 0.035), smoothstep(0.48, 0.75, patch_) * (0.25 + tuft * 0.45));
		col = mix(col, vec3(0.27, 0.25, 0.22), smoothstep(0.55, 0.85, g2) * 0.4);
		col *= 0.72 + g * 0.35 + g2 * 0.25;
		rough = mix(1.0, 0.6, wet);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = emit;
}
