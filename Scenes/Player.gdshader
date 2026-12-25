shader_type canvas_item;

uniform vec4 rim_color : source_color = vec4(1.0, 1.0, 0.9, 1.0);
uniform float rim_strength : hint_range(0.0, 2.0) = 0.6;
uniform float rim_size : hint_range(0.0, 5.0) = 1.5;

void fragment() {
	vec4 color = texture(TEXTURE, UV);

	// Don't affect transparent pixels
	if (color.a < 0.01) {
		discard;
	}

	vec2 pixel = TEXTURE_PIXEL_SIZE * rim_size;

	float left  = texture(TEXTURE, UV + vec2(-pixel.x, 0.0)).a;
	float right = texture(TEXTURE, UV + vec2( pixel.x, 0.0)).a;
	float up    = texture(TEXTURE, UV + vec2(0.0, -pixel.y)).a;
	float down  = texture(TEXTURE, UV + vec2(0.0,  pixel.y)).a;

	float edge = (4.0 - (left + right + up + down));

	color.rgb += rim_color.rgb * edge * rim_strength;

	COLOR = color;
}
