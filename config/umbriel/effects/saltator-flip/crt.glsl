// old CRT monitor: curved glass, scanlines, a little color fringing, dark corners
vec4 screen(vec2 uv) {
  vec2 p = uv * 2.0 - 1.0;
  p *= 1.0 + 0.045 * dot(p.yx, p.yx);
  vec2 st = p * 0.5 + 0.5;
  if (st.x < 0.0 || st.y < 0.0 || st.x > 1.0 || st.y > 1.0) return vec4(0.0, 0.0, 0.0, 1.0);
  float off = 1.2 / umbriel_size.x;
  vec3 col = vec3(umbriel_sample(st + vec2(off, 0.0)).r, umbriel_sample(st).g, umbriel_sample(st - vec2(off, 0.0)).b);
  float line = 0.9 + 0.1 * sin(st.y * umbriel_size.y * 3.14159);
  float vig = smoothstep(1.5, 0.8, length(p));
  float flick = 0.985 + 0.015 * sin(umbriel_time * 60.0);
  return vec4(col * line * vig * flick * 1.08, 1.0);
}
