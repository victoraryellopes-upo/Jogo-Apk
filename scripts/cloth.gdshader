shader_type spatial;
// Corpo vestido: pele vem da textura; roupa é desenhada pela posição de repouso (UV2 + COLOR.r).
uniform sampler2D skin_tex : source_color, filter_linear_mipmap;
uniform vec3 skin_mul = vec3(1.0);
uniform vec3 shirt : source_color;
uniform vec3 pants : source_color;
uniform vec3 shoes : source_color;
uniform vec3 accent : source_color;
uniform int pattern = 0;
uniform float neck_y = 1.52;
uniform float shoulder_x = 0.21;
uniform float waist_y = 1.02;
uniform float sleeve_x = 0.40;
uniform float leg_y = 0.12;
varying vec3 rest;

void vertex() { rest = vec3(UV2, (COLOR.r - 0.5) * 0.5); }

float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }

void fragment() {
	float ax = abs(rest.x);
	float y = rest.y;
	vec3 col = texture(skin_tex, UV).rgb * skin_mul;
	float rough = 0.65;
	bool arm = ax > shoulder_x - 0.01 && y > neck_y - 0.27;
	float collar = neck_y - 0.015 - max(0.0, 0.075 - ax) * 0.55 * step(0.0, rest.z);
	bool top = arm ? ax < sleeve_x : (y > waist_y && (y < collar || (ax > 0.085 && y < neck_y + 0.03)));
	bool legs = !arm && y <= waist_y && y > leg_y && ax < 0.34;
	bool feet = y < 0.105 && ax < 0.34;
	float weave = 0.92 + 0.16 * hash(floor(rest * 260.0));
	if (top) {
		col = shirt;
		if (pattern == 1 && fract(y * 14.0) < 0.3) col = accent;
		if (pattern == 2 && (arm ? ax > sleeve_x - 0.05 : (ax > (neck_y > 1.5 ? 0.158 : 0.128) && y < neck_y - 0.22))) col = accent;
		if (pattern == 2 && !arm && rest.z < 0.0 && abs(y - neck_y + 0.22) < 0.085 && ax < 0.06 && !(ax < 0.028 && abs(y - neck_y + 0.22) < 0.055)) col = accent;
		if (pattern == 3) col = mix(col, accent, 0.3 * step(0.78, fract(y * 17.0)) + 0.3 * step(0.78, fract(rest.x * 17.0)));
		if (pattern == 4 && ax < 0.018 && rest.z > 0.0) col = accent;
		if ((arm && ax > sleeve_x - 0.018) || (!arm && y < waist_y + 0.022)) col *= 0.78;      // bainha
		if (!arm && y > collar - 0.018 && ax < 0.085) col *= 0.75;                              // gola
		col *= weave * (1.0 - 0.18 * smoothstep(0.06, 0.0, abs(y - neck_y + 0.2)) * step(shoulder_x - 0.07, ax));
		rough = 0.92;
	} else if (legs) {
		col = pants * weave;
		col *= 1.0 + 0.16 * smoothstep(0.0, 0.08, rest.z) * smoothstep(0.25, 0.0, abs(y - 0.68));  // desgaste
		if (y > waist_y - 0.045) col = pants * 0.45;                                           // cós/cinto
		if (rest.z > 0.0 && ax < 0.009 && y > waist_y - 0.17) col *= 0.7;                       // braguilha
		if (abs(ax - 0.155) < 0.006) col *= 0.8;                                                // costura
		if (y < leg_y + 0.02) col *= 0.75;
		rough = 0.9;
	}
	if (feet) {
		col = shoes;
		if (y < 0.028) col = vec3(0.55, 0.53, 0.5);
		else if (rest.z > 0.02 && ax > 0.07 && ax < 0.15 && fract(rest.z * 45.0) < 0.3 && y > 0.07) col = accent;
		rough = 0.55;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
}
