uniform int segment_count = 0;
uniform vec2 segment_states[16];

// Open fronts include their last tip. Ring callers wrap their duplicated seam.
vec2 front_segment(float u) {
	if (segment_count == 0) { return vec2(1.0, 0.0); }
	int index = clamp(int(floor(u * float(segment_count))), 0, segment_count - 1);
	return segment_states[index];
}
