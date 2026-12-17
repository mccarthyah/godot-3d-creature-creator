// Adapted from SO FLUFFY / ShellFurSystem (MIT); see LICENSE.txt.
shader_type spatial;
render_mode cull_back;
uniform float h = 0.5;
uniform float fur_length = 0.025;
uniform vec3 part_scale = vec3(1.0);
uniform vec3 color : source_color = vec3(1.0);
uniform sampler2D albedo_texture : source_color, repeat_enable, filter_linear_mipmap;
uniform float texture_scale = 1.5;
uniform bool use_vertex_tint = false;
uniform float density = 110.0;
varying vec3 root_position;
varying vec3 root_normal;
// Gold Noise hash from the supplied SO FLUFFY shader.
float gold_noise(vec2 p) {
 vec3 p3 = fract(vec3(p.xyx) * .1031);
 p3 += dot(p3, p3.yzx + 33.33);
 return fract((p3.x + p3.y) * p3.z);
}
void vertex() {
 root_position = VERTEX;
 vec3 n = normalize(NORMAL / part_scale);
 root_normal = n;
 vec3 flow = vec3(0.0, -0.45, 1.0);
 vec3 tangent = flow - n * dot(flow, n);
 // Short outward lift, longer tangential sweep. Keep the root fixed.
 VERTEX += (n * h * 0.32 + tangent * h * h * 0.85) * fur_length / part_scale;
}
float strand(vec2 p) {
 vec2 cell = p * density;
 float len = mix(0.35, 1.0, gold_noise(floor(cell)));
 float radius = mix(0.48, 0.12, h);
 return step(h, len) * step(length(fract(cell) - 0.5), radius);
}
void fragment() {
 vec3 w = pow(abs(normalize(root_normal)), vec3(8.0));
 w /= max(dot(w, vec3(1.0)), 0.0001);
 vec3 p = root_position * part_scale;
 float mask = strand(p.yz)*w.x + strand(p.xz)*w.y + strand(p.xy)*w.z;
 if (mask < 0.28) { discard; }
 vec3 q = root_position * texture_scale;
 vec3 tex = texture(albedo_texture,q.yz).rgb*w.x + texture(albedo_texture,q.xz).rgb*w.y + texture(albedo_texture,q.xy).rgb*w.z;
 ALBEDO = (use_vertex_tint ? COLOR.rgb : color) * tex * mix(0.91, 1.0, h);
 ROUGHNESS = 0.88;
}
