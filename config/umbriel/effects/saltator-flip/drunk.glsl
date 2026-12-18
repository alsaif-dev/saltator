// drunk: the screen sways and sees double
vec4 screen(vec2 uv) {
  float t = umbriel_time;
  vec2 sway = vec2(sin(t * 0.9 + uv.y * 3.0) * 0.006, cos(t * 0.7 + uv.x * 2.0) * 0.005);
  vec2 ghost = vec2(sin(t * 0.5) * 0.012, cos(t * 0.4) * 0.006);
  vec4 a = umbriel_sample(uv + sway);
  vec4 b = umbriel_sample(uv + sway + ghost);
  return vec4(mix(a.rgb, b.rgb, 0.35), 1.0);
}
