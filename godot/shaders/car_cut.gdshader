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
varying vec3 v_obj;

bool na_porta() {
	float xf = v_obj.y < pt_a.w ? pt_a.y : mix(pt_a.y, pt_b.y, (v_obj.y - pt_a.w) / (pt_b.x - pt_a.w));
	return v_obj.x > pt_a.x && v_obj.x < xf && v_obj.y > pt_a.z && v_obj.y < pt_b.x && abs(v_obj.z) > pt_b.z;
}

bool in_wheel(vec2 c) {
	vec2 d = v_obj.xy - c;
	// na metade de baixo apaga um pouco além do raio, para não sobrar borda do pneu antigo parada
	return length(d) < c.y * (d.y < 0.0 ? 1.09 : 1.0);
}

void vertex() { v_obj = VERTEX; }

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
	if (dentro) { ALBEDO = vec3(0.03, 0.03, 0.032); ROUGHNESS = 0.9; METALLIC = 0.0; CLEARCOAT = 0.0; }
}
