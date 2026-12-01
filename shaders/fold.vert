// Each tile contains one folded paper ribbon in perspective. The depth
// excursion is intentionally small so that ports remain legible at hand size.
in vec3 position;
in vec3 normal;
in vec3 pigment;
in vec3 tile;
out vec3 lit_pigment;
void main() {
  float light = dot(normalize(normal), normalize(vec3(-0.36, -0.62, 0.74)));
  lit_pigment = pigment * (0.67 + 0.33 * light) + vec3(0.11) * max(light, 0.0);
  vec2 paper = position.xy + vec2(0.20, -0.30) * position.z;
  float w = 1.0 - 0.17 * position.z;
  gl_Position = vec4(tile.xy * w + paper * vec2(0.25, -tile.z), position.z * 0.1 * w, w);
}
