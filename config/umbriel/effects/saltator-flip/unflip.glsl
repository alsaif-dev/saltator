// saltator upside down: the whole screen (apps included) turns back from 180°, shrinking while it's sideways so nothing is
// cut off. umbriel_time counts from when the effect was selected.
vec4 screen(vec2 uv) {
  float t = 1.0 - smoothstep(0.0, 2.4, umbriel_time);
  float a = 3.14159265 * t;
  vec2 px = (uv - 0.5) * umbriel_size;
  float c = cos(a), s = sin(a);
  float k = max(umbriel_size.x / umbriel_size.y, umbriel_size.y / umbriel_size.x);
  float zoom = abs(c) + abs(s) * k;
  vec2 q = mat2(c, s, -s, c) * px * zoom;
  vec2 st = q / umbriel_size + 0.5;
  if (st.x < 0.0 || st.y < 0.0 || st.x > 1.0 || st.y > 1.0) return vec4(0.0, 0.0, 0.0, 1.0);
  return umbriel_sample(st);
}
