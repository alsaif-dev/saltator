// pixel: everything in 6px blocks
vec4 screen(vec2 uv) {
  vec2 b = 6.0 / umbriel_size;
  return umbriel_sample((floor(uv / b) + 0.5) * b);
}
