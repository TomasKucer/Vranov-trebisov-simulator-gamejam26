shader_type spatial;
render_mode unshaded, cull_back;

// Animovaný "obsah" na televízii / monitore.
// - Horizontálne pruhy, ktoré pomaly scrollujú nahor (simulujú feed)
// - Blokový pattern v každom pruhu (simuluje thumbnaily / posty)
// - CRT scanlines
// - Statický šum a občasné flikery
//
// Použiteľné ako ShaderMaterial na MeshInstance3D pre obrazovku.

uniform float time_scale : hint_range(0.0, 5.0) = 1.0;
uniform vec3 color_a : source_color = vec3(0.12, 0.55, 1.0);
uniform vec3 color_b : source_color = vec3(1.0, 0.45, 0.2);
uniform float emission_energy : hint_range(0.0, 20.0) = 4.0;
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.35;
uniform float noise_strength : hint_range(0.0, 1.0) = 0.12;
uniform float scroll_speed : hint_range(0.0, 3.0) = 0.4;
uniform float band_count : hint_range(2.0, 30.0) = 10.0;
uniform float block_count : hint_range(2.0, 20.0) = 7.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float t = TIME * time_scale;
	vec2 uv = UV;

	// Scrolling horizontálne pruhy — každý pruh má vlastnú farbu, ktorú občas mení
	float row = floor((uv.y - t * scroll_speed * 0.1) * band_count);
	float row_seed = hash(vec2(row, floor(t * 0.4)));
	vec3 band_color = mix(color_a, color_b, row_seed);

	// Bloky vnútri pruhu (simulácia thumbnailov / textových blokov)
	float col_seed = hash(vec2(floor(uv.x * block_count), row));
	float block_visible = step(0.55, col_seed);
	vec3 content = band_color * mix(0.25, 1.0, block_visible);

	// CRT scanlines (jemný oscilujúci útlm)
	float scanline = sin((uv.y - t * 0.3) * 200.0) * 0.5 + 0.5;
	content *= mix(1.0, scanline, scanline_strength);

	// Statický šum (TV signal)
	float sn = hash(uv * 80.0 + vec2(t * 60.0, t * 41.0));
	content = mix(content, vec3(sn), noise_strength);

	// Občasný flicker / dropout (krátka chvíľa stmavnutia)
	float flicker_seed = hash(vec2(floor(t * 6.0), 13.0));
	float flicker = 1.0 - step(0.93, flicker_seed) * 0.4;
	content *= flicker;

	// Vinetácia okolo okrajov pre CRT pocit
	vec2 vig = uv - 0.5;
	float vignette = 1.0 - dot(vig, vig) * 1.2;
	vignette = clamp(vignette, 0.4, 1.0);
	content *= vignette;

	ALBEDO = content;
	EMISSION = content * emission_energy;
}
