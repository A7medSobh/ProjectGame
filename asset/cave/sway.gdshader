shader_type canvas_item;
// Makes plants sway, and bend away when the player walks past.
// The sprite's origin must be where the plant is attached.
uniform float strength = 0.05;
uniform float bend = 0.5;
uniform vec2 player_position = vec2(-10000.0);

void vertex() {
	vec2 root = MODEL_MATRIX[3].xy;
	float lean = sin(TIME * 1.3 + root.x * 0.06) * strength + sin(TIME * 2.9 + root.x * 0.13) * strength * 0.4;
	vec2 away = root - player_position;
	float closeness = 1.0 - smoothstep(6.0, 26.0, length(away * vec2(1.0, 0.6)));
	lean += sign(away.x) * closeness * bend;
	VERTEX.x += lean * abs(VERTEX.y);
}
