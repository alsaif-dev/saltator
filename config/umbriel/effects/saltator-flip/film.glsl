// old film: sepia, grain, flicker, a scratch now and then
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
vec4 screen(vec2 uv) {
  float t = umbriel_time;
  vec3 c = umbriel_sample(uv).rgb;
  float g = dot(c, vec3(0.299, 0.587, 0.114));
  vec3 sep = vec3(g * 1.07, g * 0.94, g * 0.76);
  float grain = (hash(uv * umbriel_size + fract(t) * 100.0) - 0.5) * 0.12;
  float flick = 0.93 + 0.07 * hash(vec2(floor(t * 18.0), 1.0));
  float sx = hash(vec2(floor(t * 3.0), 7.0));
  float scratch = step(0.7, hash(vec2(floor(t * 3.0), 3.0))) * smoothstep(0.0015, 0.0, abs(uv.x - sx)) * 0.35;
  vec2 p = uv - 0.5;
  float vig = smoothstep(0.85, 0.3, length(p));
  return vec4((sep + grain + scratch) * flick * vig, 1.0);
}
