shader_type spatial;
// Lataria com a região das rodas originais apagada: no lugar entram as rodas que giram (wheels.gd)
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float normal_k = 0.45;
uniform float rough_k = 1.0;
uniform float metal_k = 0.28;
uniform float coat = 0.0;
uniform float coat_rough = 0.13;
uniform vec4 wh_a; // x traseira, raio, x dianteira, raio
uniform vec2 wh_z; // |z| interno e externo
// porta da frente: x trás, x frente, y baixo, y do vidro / y de cima, x da coluna em cima, |z| mínimo
uniform vec4 pt_a = vec4(9.0);
uniform vec3 pt_b = vec3(0.0);
// 0 fechada; 1, 2 ou 3: lataria sem a esquerda, a direita ou as duas; -1, -2: só aquela porta
instance uniform int porta = 0;
// farol e lanterna em (|z|, y): quatro cantos, ou elipse (centro, raios). Tipo: (elipse?, máscara, pinta?)
uniform vec2 lp_f[4];
uniform vec2 lp_t[4];
uniform ivec3 lp_fk = ivec3(0);
uniform ivec3 lp_tk = ivec3(0);
instance uniform float luz = 0.0;
varying vec3 v_obj;
varying float v_nx;

// 1 dentro do vidro, com a borda suave
float vidro(vec2 p, vec2 q[4], int elipse) {
	if (elipse == 1) return 1.0 - smoothstep(0.88, 1.04, length((p - q[0]) / max(q[1], vec2(0.0001))));
	float d = 1.0;
	for (int i = 0; i < 4; i++) {
		vec2 a = q[i]; vec2 e = normalize(q[(i + 1) % 4] - a);
		if (a.x < 0.0001 && q[(i + 1) % 4].x < 0.0001) continue; // meio do carro: os dois lados se emendam
		d = min(d, e.x * (p.y - a.y) - e.y * (p.x - a.x));
	}
	return smoothstep(-0.0012, 0.003, d);
}

bool na_porta() {
	float xf = v_obj.y < pt_a.w ? pt_a.y : mix(pt_a.y, pt_b.y, (v_obj.y - pt_a.w) / (pt_b.x - pt_a.w));
	return v_obj.x > pt_a.x && v_obj.x < xf && v_obj.y > pt_a.z && v_obj.y < pt_b.x && abs(v_obj.z) > pt_b.z;
}

bool in_wheel(vec2 c) {
	vec2 d = v_obj.xy - c;
	// na metade de baixo apaga um pouco além do raio, para não sobrar borda do pneu antigo parada
	return length(d) < c.y * (d.y < 0.0 ? 1.09 : 1.0);
}

void vertex() { v_obj = VERTEX; v_nx = NORMAL.x; }

void fragment() {
	float z = abs(v_obj.z);
	if (z > wh_z.x - 0.0001 && z < wh_z.y && (in_wheel(wh_a.xy) || in_wheel(wh_a.zw))) discard;
	bool dentro = false;
	if (porta != 0) {
		bool np = na_porta(); int ld = v_obj.z < 0.0 ? 1 : 2;
		if (porta > 0 ? (np && (porta & ld) != 0) : !(np && -porta == ld)) discard;
		dentro = !FRONT_FACING;
	}
	ALBEDO = texture(albedo_tex, UV).rgb * tint.rgb;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_k;
	ROUGHNESS = texture(rough_tex, UV).r * rough_k;
	METALLIC = metal_k;
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = coat_rough;
	if (abs(v_obj.x) > 0.2) {
		bool fr = v_obj.x > 0.0; ivec3 lk = fr ? lp_fk : lp_tk;
		float g = vidro(vec2(z, v_obj.y), fr ? lp_f : lp_t, lk.x) * smoothstep(0.08, 0.3, fr ? v_nx : -v_nx);
		if (g > 0.0) {
			vec3 t = ALBEDO; float cl = dot(t, vec3(0.3, 0.6, 0.1));
			if (lk.y == 1) g *= smoothstep(0.18, 0.45, cl);
			if (lk.y == 2) g *= smoothstep(0.08, 0.25, t.r - max(t.g, t.b));
			if (lk.z == 1) { ALBEDO = mix(ALBEDO, vec3(0.28, 0.012, 0.01), g); ROUGHNESS = mix(ROUGHNESS, 0.25, g); }
			EMISSION = luz * g * (fr ? vec3(1.0, 0.93, 0.76) * (1.1 + 1.6 * cl) : vec3(1.0, 0.045, 0.02) * (1.0 + 1.6 * t.r));
		}
	}
	if (dentro) { ALBEDO = vec3(0.03, 0.03, 0.032); ROUGHNESS = 0.9; METALLIC = 0.0; CLEARCOAT = 0.0; }
}
