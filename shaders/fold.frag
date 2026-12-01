in vec3 lit_pigment;
out vec4 frag_color;
void main() {
  frag_color = vec4(lit_pigment, 1.0);
}
