shader_type spatial;
render_mode cull_disabled;
// Um único material para a cidade. Camadas PBR (ambientCG, CC0) em texture arrays:
// 0 asfalto, 1 placas, 2 pedra, 3 terra, 4 grama, 5 capim, 6 telha, 7 tijolo, 8 reboco, 9 cimento.
uniform sampler2DArray albedo_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray normal_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float night = 0.0;
uniform float wet = 0.0;
varying vec3 wpos;
varying vec3 wnrm;
varying flat float kind;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	kind = floor(UV2.x + 0.5);
}

float rect(vec2 p, vec2 a, vec2 b) {
	vec2 s = step(a, p) * step(p, b);
	return s.x * s.y;
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

// cor em sRGB -> linear (rugosidade fica no alfa). A conversão é feita aqui porque
// o renderizador Compatibility não a aplica a texture arrays.
vec4 tex(vec2 uv, float l) {
	vec4 t = texture(albedo_tex, vec3(uv, l));
	return vec4(pow(t.rgb, vec3(2.2)), t.a);
}

void fragment() {
	int k = int(kind);
	float g = texture(grain, wpos.xz * 0.11 + wpos.y * 0.07).r;
	float g2 = texture(grain, wpos.xz * 0.013).r;
	vec3 col = COLOR.rgb;
	float rough = 0.9;
	float metal = 0.0;
	float spec = 0.4;
	vec3 emit = vec3(0.0);
	vec2 u = UV;
	vec3 N = normalize(wnrm);
	bool flat_ = abs(N.y) > 0.6;
	vec2 suv = flat_ ? wpos.xz : u;   // coordenadas em metros
	float layer = -1.0;               // camada do mapa de normais
	vec2 nuv = vec2(0.0);
	float bump = 1.0;
	float dist = -VERTEX.z;     // longe, o relevo e a segunda amostra não aparecem

	if (k == 1) { // asfalto: duas escalas para quebrar a repetição
		nuv = wpos.xz / 4.0; layer = 0.0;
		vec4 a = tex(nuv, 0.0);
		vec3 b = dist < 60.0 ? tex(wpos.zx / 17.0 + 0.37, 0.0).rgb : a.rgb;
		col = mix(a.rgb, b, 0.35) * COLOR.rgb * (1.05 + g2 * 0.5);
		col *= 1.0 - smoothstep(0.66, 0.72, g2) * 0.14; // remendos
		rough = mix(a.a, 0.18, wet);
		col *= 1.0 - wet * 0.35;
	} else if (k == 2 || k == 12 || k == 13 || k == 14) {
		layer = k == 2 ? 1.0 : k == 12 ? 9.0 : k == 13 ? 2.0 : 4.0;
		nuv = suv / (k == 2 ? 2.4 : k == 12 ? 3.0 : k == 13 ? 2.2 : 3.0);
		vec4 a = tex(nuv, layer);
		float boost = k == 2 ? 1.9 : k == 12 ? 2.0 : k == 13 ? 1.7 : 1.15;
		col = a.rgb * COLOR.rgb * boost * (0.85 + g2 * 0.3);
		rough = mix(a.a, 0.35, wet);
		if (k == 14) { rough = 1.0; spec = 0.1; }
	} else if (k == 15) { // tinta de sinalização, um pouco gasta
		col *= 0.78 + tex(wpos.xz / 2.0, 0.0).r * 1.6;
		rough = mix(0.65, 0.2, wet);
	} else if (k == 0 || (k >= 3 && k <= 5)) {
		layer = 8.0; nuv = suv / 3.0; bump = 0.7;
		col *= mix(vec3(1.0), tex(nuv, 8.0).rgb / 0.52, 0.7) * (0.9 + g * 0.16);
		if (k >= 3) {
			float bay = k == 5 ? 2.6 : 3.0;
			float floor_h = k == 4 ? 3.8 : 3.2;
			vec2 cell = vec2(floor(u.x / bay), floor(u.y / floor_h));
			vec2 p = vec2(mod(u.x, bay), mod(u.y, floor_h));
			col *= 1.0 - (1.0 - smoothstep(0.0, 0.7, u.y)) * 0.3;
			float frame = rect(p, vec2(0.7, 0.95), vec2(bay - 0.7, 2.45));
			float win = rect(p, vec2(0.8, 1.05), vec2(bay - 0.8, 2.35));
			if (k == 4) {
				vec2 q = p - vec2(bay * 0.5, 2.35);
				float arch = step(length(q), bay * 0.5 - 0.8) * step(0.0, q.y);
				win = max(win, arch);
				frame = max(frame, step(length(q), bay * 0.5 - 0.68) * step(0.0, q.y));
			}
			col = mix(col, vec3(0.6), frame * (1.0 - win));
			col *= 1.0 - rect(p, vec2(0.7, 0.8), vec2(bay - 0.7, 0.95)) * 0.3; // sombra do peitoril
			if (win > 0.5) {
				float bar = step(abs(p.x - bay * 0.5), 0.04) + step(abs(p.y - 1.7), 0.04);
				col = bar > 0.0 ? vec3(0.45) : vec3(0.03, 0.06, 0.09) + p.y * 0.012;
				rough = 0.12;
				metal = 0.35;
				layer = -1.0;
				emit = vec3(1.0, 0.72, 0.35) * night * step(0.55, hash(cell + floor(wpos.xz * 0.2))) * 0.9 * (bar > 0.0 ? 0.0 : 1.0);
			}
			col *= 1.0 - step(floor_h - 0.12, p.y) * 0.14;
		}
	} else if (k == 6) { // torre envidraçada
		vec2 p = fract(u / vec2(1.4, 3.2));
		vec2 cell = floor(u / vec2(1.4, 3.2));
		float line = 1.0 - rect(p, vec2(0.05, 0.08), vec2(0.95, 0.96));
		col = mix(vec3(0.05, 0.13, 0.2) + hash(cell) * 0.04, vec3(0.4), line);
		rough = 0.1;
		metal = 0.6 * (1.0 - line);
		emit = vec3(0.9, 0.8, 0.55) * night * step(0.68, hash(cell)) * (1.0 - line) * 0.8;
	} else if (k == 7) { // tijolo aparente
		layer = 7.0; nuv = u / 2.0;
		col = tex(nuv, 7.0).rgb * (0.85 + g * 0.25);
	} else if (k == 8) { // telha colonial
		layer = 6.0; nuv = u / 2.5;
		float row = fract(u.y / 0.42);
		float ch = sin(u.x * 24.0) * 0.5 + 0.5;
		float lum = dot(tex(nuv, 6.0).rgb, vec3(0.333)) / 0.17;
		col *= lum * (0.68 + row * 0.42) * (0.75 + ch * 0.42) * (0.75 + g2 * 0.45);
		rough = 0.75;
	} else if (k == 9) { // loja: vitrine e letreiro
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
			col = h < 0.25 ? vec3(0.3, 0.02, 0.02) : h < 0.5 ? vec3(0.02, 0.08, 0.26) : h < 0.75 ? vec3(0.35, 0.14, 0.0) : vec3(0.02, 0.14, 0.05);
			emit = col * night * 0.8;
		}
	} else if (k == 10) {
		emit = col * (0.1 + night * 2.5);
	} else { // terreno: terra, grama, capim e cimentado com bordas irregulares
		vec2 w = wpos.xz;
		float big = texture(grain, w * 0.0016).r;          // manchas de dezenas de metros
		float mid = texture(grain, w * 0.011 + 0.31).r;
		float fine = texture(grain, w * 0.19).r;
		float grass = smoothstep(0.30, 0.78, COLOR.r + (big - 0.5) * 1.1 + (fine - 0.5) * 0.3);
		float dry = smoothstep(0.25, 0.80, COLOR.g + (0.5 - big) * 0.8 + (fine - 0.5) * 0.3);
		float paved = smoothstep(0.38, 0.62, COLOR.b + (mid - 0.5) * 0.7);
		vec4 dirt = mix(tex(w / 4.0, 3.0), tex(w.yx / 15.0 + 0.21, 3.0), 0.4);
		dirt.rgb = mix(vec3(dot(dirt.rgb, vec3(0.333))), dirt.rgb, 0.85) * vec3(1.55, 1.36, 1.14); // solo arenoso claro
		vec4 c = dirt;
		// capim seco puxado para o tom da terra, sem contraste duro
		vec4 straw = tex(w / 4.5, 5.0);
		straw.rgb = mix(straw.rgb, dirt.rgb, 0.45);
		c = mix(c, straw, dry);
		vec4 lawn = mix(tex(w / 3.0, 4.0), tex(w.yx / 11.0, 4.0), 0.35);
		lawn.rgb = mix(lawn.rgb * vec3(1.45, 1.45, 1.15), dirt.rgb, 0.12);
		c = mix(c, lawn, grass);
		// piso cimentado: textura atenuada para não formar manchas claras
		vec3 conc = mix(vec3(0.34, 0.31, 0.27), tex(w / 3.5, 9.0).rgb, 0.3) * (0.9 + fine * 0.2);
		c.rgb = mix(c.rgb, conc, paved);
		col = c.rgb * (0.9 + big * 0.2);
		rough = mix(1.0, 0.6, wet);
		spec = mix(0.1, 0.5, wet);
		bump = 0.6;
		layer = paved > 0.5 ? 9.0 : grass > 0.5 ? 4.0 : dry > 0.5 ? 5.0 : 3.0;
		nuv = w / (paved > 0.5 ? 3.5 : grass > 0.5 ? 3.0 : dry > 0.5 ? 4.5 : 4.0);
	}

	if (layer >= 0.0 && dist < 45.0) {
		vec2 nm = texture(normal_tex, vec3(nuv, layer)).rg * 2.0 - 1.0;
		nm *= bump * (1.0 - smoothstep(32.0, 45.0, dist)); // some aos poucos
		vec3 t = flat_ ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), N));
		vec3 bt = flat_ ? vec3(0.0, 0.0, -1.0) : vec3(0.0, 1.0, 0.0);
		vec3 n = normalize(N + t * nm.x + bt * nm.y);
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz) * (FRONT_FACING ? 1.0 : -1.0);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	EMISSION = emit;
}
