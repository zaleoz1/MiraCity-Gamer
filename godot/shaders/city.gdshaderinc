// Materiais do DeCarlo Boyz portados de src/materials/shader.js (licença em city/LICENSE-DeCarloBoyz.txt).
// Uma textura em camadas + tabela de parâmetros por superfície: cada bloco da cidade é desenhado de uma vez.
uniform sampler2DArray tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable; // cor + altura
uniform sampler2DArray tex_n : filter_linear_mipmap_anisotropic, repeat_enable; // normal xy, aspereza, metal
uniform sampler2DArray tex_d : filter_linear_mipmap, repeat_enable; // microtextura
uniform sampler2D tex_m : filter_linear_mipmap, repeat_enable; // variação ampla
uniform sampler2D tex_p : filter_nearest, repeat_disable; // parâmetros
uniform float ganho = 1.6;
uniform float noite = 0.0;
uniform float longe = 90.0; // metros até onde vai o detalhe fino

varying vec3 wp;
varying vec3 wn;
varying vec4 mk;      // desgaste, sujeira, sombra, altura do chão
varying flat int sid;

#define PR(i) texelFetch(tex_p, ivec2(i, sid), 0)

void vertex() {
	vec3 n = normalize(CUSTOM0.xyz * (255.0 / 127.0) - 1.0);
	NORMAL = n;
	sid = int(CUSTOM1.a * 255.0 + 0.5);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.1;
	wn = normalize(mat3(MODEL_MATRIX) * n);
	mk.rgb = CUSTOM1.rgb;
#ifdef COPIA
	mk.rgb = max(mk.rgb, INSTANCE_CUSTOM.rgb);
	mk.a = wp.y - INSTANCE_CUSTOM.a;
#else
	mk.a = CUSTOM0.a * 12.75 - 0.5;
#endif
#ifdef FOLHA
	mk.a = 9.0;
#endif
}

float h11(float x) { float p = fract(x * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
vec3 h32(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yxz + 33.33); return fract((q.xxy + q.yzz) * q.zyx); }

vec3 runoff(float s, float y, float wob) {
	float u = s * 1.55; float cell = floor(u); float r0 = h11(cell * 1.37 + 3.1); float r1 = h11(cell * 2.71 + 11.7);
	float bell = sin(fract(u) * PI);
	float src = smoothstep(0.30, 0.62, r0) * (0.55 + 0.45 * r1) * bell * bell * (0.8 + 0.45 * r0);
	float j = r1 * 1.2 + r0 * 0.5;
	float below = (floor((y + j) / 2.85) + 1.0) * 2.85 - j + wob * 0.2 - y;
	return vec3(clamp(smoothstep(0.0, 0.15, below) * (1.0 - smoothstep(0.15, 1.65, below)) * src, 0.0, 1.0), r1, below);
}

void fragment() {
	vec4 P0 = PR(0); vec4 P15 = PR(15); vec4 P16 = PR(16); vec4 P17 = PR(17);
	vec3 n = normalize(wn) * (FRONT_FACING ? 1.0 : -1.0);
	if (P16.a > 2.5) { // lâmpadas e letreiros
		ALBEDO = vec3(0.02); ROUGHNESS = 0.45;
#ifdef BRILHO
		ALBEDO = P16.rgb; ALPHA = mk.r * PR(18).a * 5.0 * noite * noite;
#else
		EMISSION = P16.rgb * (P15.a + P17.b * noite) * 1.1;
#endif
	} else {
	vec4 P1 = PR(1); vec4 P2 = PR(2); vec4 P5 = PR(5); vec4 P6 = PR(6); vec4 P9 = PR(9); vec4 P11 = PR(11); vec4 P14 = PR(14); vec4 P18 = PR(18); vec3 dustC = PR(13).rgb;
	float dist = length(VERTEX) * 0.1;
	vec3 an = abs(n); vec3 s = mix(vec3(-1.0), vec3(1.0), step(vec3(0.0), n));
	vec2 uv; vec3 T; vec3 B;
	if (an.x > an.y && an.x > an.z) { uv = vec2(-wp.z * s.x, wp.y); T = vec3(0.0, 0.0, -s.x); }
	else if (an.y > an.z && an.y >= an.x) { uv = vec2(wp.x, -wp.z * s.y); T = vec3(1.0, 0.0, 0.0); }
	else { uv = vec2(wp.x * s.z, wp.y); T = vec3(s.z, 0.0, 0.0); }
#ifdef FOLHA
	if (P0.b > 1.5) uv = UV;
#endif
	uv *= P0.y; T = normalize(T - n * dot(n, T)); B = cross(n, T);
	vec4 a = texture(tex_a, vec3(uv, P0.x));
	vec4 q = texture(tex_n, vec3(uv, P0.x));
#ifdef FOLHA
	if (P18.b > 0.0) {
		vec2 ts = fwidth(uv) * 1024.0;
		if (a.a * (1.0 + 0.3 * max(0.0, 0.5 * log2(max(dot(ts, ts), 1e-6)))) < P18.b + 0.12) discard;
	}
#endif
	vec2 nt = (q.xy * 2.0 - 1.0) * P1.a; float ro = q.z; float me = q.w; float ao = 1.0;
	vec2 muv = an.y > 0.62 ? wp.xz : vec2(wp.x + wp.z * 0.63, wp.y);
	vec4 m1 = texture(tex_m, muv * P5.x); vec4 m2 = texture(tex_m, muv * P5.x * 0.211 + 0.37);
	if (P0.a > 0.0) { // quebra a repetição da textura
		vec2 u2 = vec2(uv.x * 0.803 - uv.y * 0.596, uv.x * 0.596 + uv.y * 0.803) * 0.617 + vec2(0.37, 0.71);
		vec4 a2 = texture(tex_a, vec3(u2, P0.x)); vec4 q2 = texture(tex_n, vec3(u2, P0.x));
		float t = clamp((texture(tex_m, (wp.xz + wp.y * 0.7) * P5.x * 1.7 + 0.21).g - 0.42) * 3.4, 0.0, 1.0) * P0.a;
		float wa = (1.0 - t) + a.a * 0.6; float wb = t + a2.a * 0.6; float k = max(wa, wb) - 0.18; wa = max(wa - k, 0.0); wb = max(wb - k, 0.0);
		float iv = 1.0 / max(wa + wb, 1e-4); a = (a * wa + a2 * wb) * iv; nt = (nt * wa + (q2.xy * 2.0 - 1.0) * P1.a * wb) * iv; ro = (ro * wa + q2.z * wb) * iv; me = (me * wa + q2.w * wb) * iv;
	}
	vec3 c = a.rgb; float hS = a.a;
	if (dist < longe) {
		vec4 P3 = PR(3); vec4 P4 = PR(4); mat2 R = mat2(vec2(P18.x, P18.y), vec2(-P18.y, P18.x));
		vec2 du = R * uv * P3.x; float f = 1.0 - smoothstep(P3.a * 0.45, P3.a, dist);
		if (f > 0.0) {
			vec4 d = texture(tex_d, vec3(du, P2.a)); float mi = d.a * 2.0 - 1.0;
			nt += ((d.xy * 2.0 - 1.0) * R) * P3.y * f; c *= 1.0 + (mi * 0.95 + (d.z - 0.5) * 1.25) * P3.z * f;
			ao *= 1.0 - max(-mi, 0.0) * 0.30 * P3.z * f; hS = clamp(hS + mi * 0.16 * f, 0.0, 1.0); ro -= mi * 0.07 * f;
		}
		vec4 e = texture(tex_d, vec3(du * P4.x, P2.a)); float mh = e.a * 2.0 - 1.0;
		nt += ((e.xy * 2.0 - 1.0) * R) * P4.y; c *= 1.0 + (mh * 0.9 + (e.z - 0.5) * 1.1) * P4.z; ro = clamp(ro - mh * P4.w, 0.0, 1.0);
	}
	float mac = clamp((m1.r * 0.55 + m2.b * 0.45 - 0.5) * P6.x + 0.5, 0.0, 1.0);
	c *= mix(1.0, 0.55 + 0.92 * mac, P5.y);
	if (P6.y > 0.0) {
		float big = clamp((texture(tex_m, muv * P6.z).r * 0.62 + texture(tex_m, muv * P6.z * 0.37 + 0.61).b * 0.38 - 0.5) * 2.3, -1.0, 1.0);
		c *= 1.0 + big * P6.y; ro = clamp(ro - big * P6.y * 0.55, 0.0, 1.0);
	}
	c *= mix(vec3(1.0), vec3(1.05, 1.0, 0.93), (m2.r - 0.5) * P5.a);
	ro = clamp(ro + (m1.g - 0.5) * P5.z + (m1.a - 0.5) * 0.16, 0.0, 1.0);
	float vert = smoothstep(0.72, 0.34, an.y); float sx = wp.z * n.x - wp.x * n.z; float up = clamp(n.y, 0.0, 1.0);
	if (P6.a > 0.0) c *= 1.0 - (m1.b - 0.5) * 0.12;
	vec4 P7 = PR(7);
	if (P7.x > 0.0 && dist < longe) { // remendos de reboco
		vec2 pc = vec2(sx, wp.y) / max(P7.y, 0.4) + (m2.rg - 0.5) * 0.35; vec2 ci = floor(pc); vec2 cf = pc - ci;
		float r0 = h11(ci.x * 7.31 + ci.y * 13.77 + 5.1); float r1 = h11(ci.x * 3.17 + ci.y * 9.41 + 21.3); float r2 = h11(ci.x * 11.93 + ci.y * 4.73 + 37.7); float r3 = h11(ci.x * 5.51 + ci.y * 17.29 + 53.9);
		vec2 lo = vec2(0.05 + r1 * 0.30, 0.05 + r2 * 0.30); vec2 hi = vec2(0.95 - r2 * 0.26, 0.95 - r3 * 0.26); float fe = 0.028 + 0.030 * r1;
		vec2 a0 = smoothstep(lo, lo + fe, cf) * (1.0 - smoothstep(hi - fe, hi, cf)); float pm = a0.x * a0.y * step(1.0 - P7.x, r0) * vert;
		float sg = r3 > 0.48 ? 1.0 : -1.0; c *= (1.0 + sg * P7.z * pm) * mix(vec3(1.0), sg > 0.0 ? vec3(0.975, 0.988, 1.02) : vec3(1.03, 1.008, 0.968), pm) * (1.0 + pm * (1.0 - pm) * 0.52);
		ro = clamp(ro + P7.w * pm, 0.0, 1.0);
	}
	// poeira em cima, escorridos na parede, barrado de terra embaixo
	float dust = up * up * P9.x * smoothstep(0.30, 0.80, m1.b * 0.7 + m2.g * 0.5);
	c = mix(c, dustC, dust * 0.75); ro = clamp(ro + dust * 0.30, 0.0, 1.0); me *= 1.0 - dust * 0.85;
	if (P9.y > 0.0 && dist < longe * 1.6) {
		float sN = texture(tex_m, vec2(sx * 0.46, wp.y * 0.155)).a; float sF = texture(tex_m, vec2(sx * 1.35 + 0.4, wp.y * 0.42)).g; vec3 rf = runoff(sx, wp.y, sN - 0.5);
		float st = clamp(P9.y * 2.2, 0.0, 1.15) * vert * rf.x * smoothstep(0.30, 0.66, sN * 0.72 + sF * 0.38);
		st = clamp(st * (0.45 + 0.75 * clamp(mk.g * 1.5 + mk.b * 0.6, 0.0, 1.0)) + smoothstep(0.58, 0.98, mk.g) * vert * (0.55 + 0.45 * smoothstep(0.20, 0.70, sN * 0.6 + sF * 0.55)), 0.0, 1.0);
		float ru = clamp(step(0.86, rf.y) * 0.9 + me * 0.5, 0.0, 1.0) * (0.30 + 0.70 * (1.0 - smoothstep(0.1, 0.9, rf.z)));
		c = mix(c, mix(mix(c * 0.72, P14.rgb, 0.26), mix(c * 0.94, P15.rgb, 0.5), ru), st); ro = clamp(ro + st * 0.09, 0.0, 1.0); me *= 1.0 - st * 0.35;
	}
	if (P9.z > 0.0) {
		float band = 1.0 - smoothstep(0.02, 0.22, mk.a); float sp = 1.0 - smoothstep(0.10, P9.z, mk.a);
		float w = vert * max(band, sp * sp * 0.85) * (0.55 + 0.45 * smoothstep(0.25, 0.72, m1.b * 0.7 + m2.g * 0.4));
		c = mix(c * (1.0 - w * 0.35), mix(P14.rgb, dustC * 0.9, 0.35), w * 0.42); ro = clamp(ro + w * 0.16, 0.0, 1.0); me *= 1.0 - w * 0.7;
		float wh = 0.26 + 0.18 * (m1.r * 0.6 + m2.b * 0.7); float g = vert * (1.0 - smoothstep(wh * 0.25, wh, mk.a)); g = clamp(g * g * (0.7 + 0.5 * smoothstep(0.2, 0.8, m2.g)), 0.0, 1.0); c = mix(c, dustC, g * 0.46);
	}
	float cav = 1.0 - hS;
	c = mix(c, P14.rgb, cav * cav * P9.a); ao *= 1.0 - cav * P9.a * 0.5;
	float we = clamp(mk.r * P11.x * (0.55 + 0.45 * smoothstep(0.30, 0.80, hS)) * (0.25 + 1.15 * smoothstep(0.25, 0.85, m1.b * 0.65 + m2.a * 0.55)), 0.0, 1.0);
	vec4 P12 = PR(12); c = mix(c, P12.rgb, we * PR(13).a); ro = mix(ro, P11.a, we); me = mix(me, P12.a, we);
	float gm = mk.g * P11.y * (0.35 + 0.65 * cav) * (0.45 + 0.9 * m2.g); c = mix(c, P14.rgb, gm * 0.8); ro = clamp(ro + gm * 0.22, 0.0, 1.0); me *= 1.0 - gm * 0.8;
	ao *= 1.0 - mk.b * P11.z;
	if (P17.a < 1.0) c *= mix(1.0, P17.a, smoothstep(0.10, -0.70, n.y));
#ifdef FOLHA
	if (P18.b > 0.0) { vec3 cd = floor(wp * 1.7); vec3 lr = h32(cd.xz + cd.y * 3.7); c *= 0.80 + 0.42 * lr.x; c *= mix(vec3(1.0), vec3(1.10, 0.98, 0.86), (lr.y - 0.4) * 0.55); }
#endif
	c *= P1.rgb; ro = clamp(ro * P2.x + P2.y, max(P2.z, 0.05), 1.0);
	vec4 P8 = PR(8);
	if (P8.x > 0.0) { // cada trecho de quarteirão com sua cor e fuligem
		vec2 zp = wp.xz / max(P8.y, 1.0) + (texture(tex_m, wp.xz * 0.017).rg - 0.5) * 0.9; vec2 zi = floor(zp); vec2 zf = zp - zi; vec2 zc = zi; float zd = 1e9;
		for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) { vec2 zo = vec2(float(i), float(j)); vec2 v = zf - zo - 0.15 - h32(zi + zo + 0.5).xy * 0.70; float d = dot(v, v); if (d < zd) { zd = d; zc = zi + zo; } }
		vec3 z0 = h32(zc * 1.37 + 4.7); vec3 z1 = h32(zc * 2.71 + 19.3); float am = P8.x * vert;
		c *= (1.0 + (z0.x - 0.5) * 0.32 * am) * mix(vec3(1.0), vec3(1.07, 0.994, 0.914), (z0.y - 0.5) * 1.3 * am);
		float so = clamp(smoothstep(0.70, 0.99, z1.x) * P8.a * am * (0.42 + 0.85 * smoothstep(0.12, 0.86, m2.g * 0.6 + m1.r * 0.55)), 0.0, 1.0); c = mix(c, mix(c * 0.44, P14.rgb, 0.5), so * 0.6);
		float pa = step(1.0 - P8.z, z1.y) * clamp(am, 0.0, 1.0) * (1.0 - 0.9 * smoothstep(0.60, 0.92, m1.b * 0.6 + m2.a * 0.6));
		vec3 pc = vec3(0.30 + 0.44 * z1.z, 0.28 + 0.38 * z0.z, 0.24 + 0.34 * z0.x); c = mix(c, mix(pc, vec3(dot(pc, vec3(0.3333))), 0.42), pa * 0.88); ro = mix(ro, 0.58 + 0.22 * z1.z, pa * 0.75);
	}
	vec4 P10 = PR(10);
	if (P10.x > 0.0) {
		float g = clamp(P10.x * clamp((1.0 - smoothstep(0.0, max(P10.y, 0.05), mk.a)) * 0.55 + cav * cav * P10.z + up * up * P10.w, 0.0, 1.0) * (0.45 + 0.85 * smoothstep(0.22, 0.78, m1.b * 0.6 + m2.g * 0.6)), 0.0, 1.0);
		c = mix(c, P14.rgb, g * 0.72); ro = clamp(ro + g * 0.30, 0.0, 1.0); me *= 1.0 - g * 0.85;
	}
	c = max(c, vec3(0.0));
	ALBEDO = min(pow(c, vec3(0.86)) * ganho, vec3(0.92));
	ROUGHNESS = ro; METALLIC = clamp(me * P14.a, 0.0, 1.0); SPECULAR = 0.5; AO = ao; AO_LIGHT_AFFECT = 0.25;
	vec3 nm = normalize(vec3(nt, 1.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(T * nm.x + B * nm.y + n * nm.z, 0.0)).xyz);
#ifdef VIDRO
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0); ALPHA = clamp(P17.x + fr * 0.4, 0.0, 1.0); METALLIC = 0.0; ROUGHNESS = min(ro, 0.25); SPECULAR = 0.8;
#endif
#ifdef FOLHA
	BACKLIGHT = ALBEDO * P18.a * 0.8;
#endif
	if (P16.a > 0.5) {
		vec3 e = P16.rgb * P15.a;
		if (P16.a < 1.5) { // salas acesas, cada janela com seu brilho
			e *= 0.22 + 2.4 * noite; float bay = floor(wp.x * 0.021 + wp.z * 0.017); float yf = wp.y * 0.3279; float fl = floor(yf);
			float n0 = fract(sin(dot(vec2(fl, bay), vec2(12.9898, 78.233))) * 43758.5453); float n1 = fract(sin(dot(vec2(fl + 1.0, bay), vec2(12.9898, 78.233))) * 43758.5453);
			float N = mix(n0, n1, smoothstep(0.85, 1.0, fract(yf))); float cu = 1.0 - smoothstep(0.20, 0.32, N);
			e *= mix(0.62, 1.28, N * 0.68 + (0.5 + 0.5 * sin(wp.x * 0.86 + wp.z * 0.63 + N * TAU)) * 0.32) * mix(1.0, 0.42, cu) * mix(vec3(1.0), vec3(1.14, 0.94, 0.72), cu) * (1.0 - 0.85 * mk.b);
			float pk = max(e.r, max(e.g, e.b)); if (pk > 0.30) e *= (0.30 + (pk - 0.30) / (1.0 + (pk - 0.30) / 0.32)) / pk;
			e *= 2.4;
		} else e *= 0.22 + 2.6 * noite;
		EMISSION = e;
	}
	}
}
