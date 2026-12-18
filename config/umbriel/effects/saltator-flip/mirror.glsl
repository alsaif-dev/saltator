// mirror: left is right
vec4 screen(vec2 uv) { return umbriel_sample(vec2(1.0 - uv.x, uv.y)); }
