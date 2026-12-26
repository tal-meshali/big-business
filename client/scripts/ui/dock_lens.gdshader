shader_type canvas_item;
// The glass that runs along the bottom tabs under a finger (DockSlide). What
// is behind it is a little larger, bends at the rim and blurs with `blur`.
render_mode unshaded;

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
// The whole quad and the glass inside it, in canvas px.
uniform vec2 quad = vec2(200.0);
uniform vec2 glass = vec2(160.0);
uniform float corner = 40.0;
// 0 clear, 1 fully frosted.
uniform float blur : hint_range(0.0, 1.0) = 0.0;
uniform float shown : hint_range(0.0, 1.0) = 1.0;
uniform vec4 rim : source_color = vec4(0.42, 0.30, 0.94, 1.0);

float box(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = (UV - 0.5) * quad;
	// Canvas px to screen UV, whatever the window's size.
	vec2 unit = vec2(dFdx(SCREEN_UV.x) / dFdx(p.x), dFdy(SCREEN_UV.y) / dFdy(p.y));
	vec2 half_size = glass * 0.5;
	float r = min(corner, min(half_size.x, half_size.y));
	float d = box(p, half_size, r);
	float inside = 1.0 - smoothstep(-0.75, 0.75, d);

	// Near the rim the glass is thick and pulls the picture outwards.
	float edge = smoothstep(-r * 0.3, 0.0, d);
	// It grows with the fade, or the tab would show twice while it goes.
	vec2 from = p * mix(1.0, mix(0.93, 1.1, edge * edge), shown);
	float spread = 11.0 * blur + edge * 3.0;
	// Softer copies of the screen fill the gaps between the samples.
	float lod = log2(1.0 + spread * 0.45);
	vec3 sum = textureLod(screen, SCREEN_UV + (from - p) * unit, lod).rgb * 1.5;
	float total = 1.5;
	for (int i = 0; i < 20; i++) {
		// A sunflower: even cover with few samples.
		float k = float(i) + 0.5;
		vec2 at = vec2(cos(k * 2.39996), sin(k * 2.39996)) * sqrt(k / 20.0);
		float w = 1.0 - 0.5 * k / 20.0;
		sum += textureLod(screen, SCREEN_UV + (from - p + at * spread) * unit, lod).rgb * w;
		total += w;
	}
	vec3 col = sum / total;
	// Lavender glass, lit from above. It tints the light and keeps the colours.
	float y = p.y / half_size.y;
	col *= vec3(0.91, 0.88, 1.0);
	col += 0.09 * (1.0 - smoothstep(-0.2, 0.0, y + 0.12 * p.x / half_size.x)) * (1.0 - edge);
	// A bright line inside the coloured rim, strongest at the top and foot.
	float line = smoothstep(-6.5, -4.0, d) * (1.0 - smoothstep(-4.0, -2.0, d));
	col = mix(col, vec3(1.0), line * (0.35 + 0.6 * abs(y)));
	col = mix(col, rim.rgb, smoothstep(-3.2, -1.8, d) * rim.a);

	float shadow = 0.30 * exp(-max(box(p - vec2(0.0, 5.0), half_size, r), 0.0) / 6.0);
	COLOR = vec4(mix(vec3(0.10, 0.07, 0.22), col, inside), mix(shadow, 1.0, inside) * shown);
}
