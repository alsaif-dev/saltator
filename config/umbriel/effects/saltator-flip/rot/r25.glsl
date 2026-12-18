// saltator: the screen turned 187.5 degrees (one frame of `saltator flip` / `saltator roll`)
vec4 screen(vec2 uv) {
  float a = 3.272492;
  vec2 px = (uv - 0.5) * umbriel_size;
  float c = cos(a), s = sin(a);
  float k = max(umbriel_size.x / umbriel_size.y, umbriel_size.y / umbriel_size.x);
  vec2 st = (mat2(c, s, -s, c) * px * (abs(c) + abs(s) * k)) / umbriel_size + 0.5;
  if (st.x < 0.0 || st.y < 0.0 || st.x > 1.0 || st.y > 1.0) return vec4(0.0, 0.0, 0.0, 1.0);
  return umbriel_sample(st);
}
