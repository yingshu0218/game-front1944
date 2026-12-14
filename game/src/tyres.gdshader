shader_type spatial;
render_mode cull_disabled,unshaded,depth_draw_never;
uniform sampler2D flecks:repeat_enable,filter_linear_mipmap;
uniform float winter=0.;
varying vec2 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;}
void fragment(){
	float noise=texture(flecks,world*.147).r-.5;
	float rim=abs(UV.x-.5)*2.;
	float cut=1.-smoothstep(.82,.978,rim+.18*noise);
	float phase=UV.y*5.61+rim*.36;
	float teeth=smoothstep(.02,.469,abs(fract(phase)-.5));
	teeth=mix(teeth,.46,smoothstep(.33,1.,fwidth(phase)));
	vec3 rut=mix(vec3(.172,.127,.072),vec3(.186,.235,.293),winter);
	float bank=smoothstep(.61,.95,rim)*step(.5,UV.x);
	ALBEDO=mix(rut,vec3(.974,.984,1.),bank*winter);
	ALPHA=cut*clamp((.18+teeth*.19+.149*winter)+noise*.31,.11,.73);
}
