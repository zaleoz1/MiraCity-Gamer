shader_type spatial;
// Brilho redondo e suave em volta do farol ou da lanterna, sempre virado para a câmera
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 cor : source_color = vec4(1.0);
uniform float forca = 1.0;
uniform float lado = 1.0; // 1 ilumina para a frente do carro, -1 para trás
varying float ve;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz; vec3 v = CAMERA_POSITION_WORLD - c; float d = length(v); v /= max(d, 0.001);
	float s = length(MODEL_MATRIX[0].xyz);
	ve = smoothstep(0.0, 0.75, dot(normalize(MODEL_MATRIX[0].xyz) * lado, v));
	float t = s * (0.55 + 0.45 * ve) * (1.0 + clamp(d / 500.0, 0.0, 1.6)); // de longe o brilho encolhe menos que o carro
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), v)); vec3 u = cross(v, r);
	// vem um pouco para perto da câmera para não ser cortado pela lataria
	vec3 w = c + v * min(1.6, d * 0.3) + (r * VERTEX.x + u * VERTEX.y) * t;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}

void fragment() {
	float r = length(UV - 0.5) * 2.0; float a = max(0.0, 1.0 - r);
	ALBEDO = cor.rgb * forca;
	ALPHA = (a * a * a * 0.55 + pow(a, 9.0) * 0.6) * ve;
}
