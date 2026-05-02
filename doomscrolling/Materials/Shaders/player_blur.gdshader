shader_type canvas_item;

uniform float blur_strength : hint_range(0.0, 1.0) = 0.0;
uniform float desaturate : hint_range(0.0, 1.0) = 0.0;

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;

void fragment() {
	vec4 screen_tex = textureLod(SCREEN_TEXTURE, SCREEN_UV, 0.0);

	// --- BLUR ---
	vec4 blur = vec4(0.0);
	float offset = blur_strength * 0.002;

	blur += textureLod(SCREEN_TEXTURE, SCREEN_UV + vec2(offset, offset), 0.0);
	blur += textureLod(SCREEN_TEXTURE, SCREEN_UV + vec2(-offset, offset), 0.0);
	blur += textureLod(SCREEN_TEXTURE, SCREEN_UV + vec2(offset, -offset), 0.0);
	blur += textureLod(SCREEN_TEXTURE, SCREEN_UV + vec2(-offset, -offset), 0.0);

	blur *= 0.25;

	vec3 blurred = mix(screen_tex.rgb, blur.rgb, blur_strength);

	// --- GRAYSCALE ---
	float gray = dot(blurred, vec3(0.299, 0.587, 0.114));
	vec3 final_rgb = mix(blurred, vec3(gray), desaturate);

	COLOR = vec4(final_rgb, 1.0);
}