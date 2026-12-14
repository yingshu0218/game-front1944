shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D grain:repeat_enable,filter_linear_mipmap;
uniform float time_local=0.;
uniform vec3 sky=vec3(1.,0.,0.);
uniform vec2 focus=vec2(0.);
varying vec2 drift;
varying float shade;
void vertex(){
	vec4 seed=INSTANCE_CUSTOM;
	vec3 center=MODEL_MATRIX[3].xyz;
	center.x-=sin(time_local*.041+seed.x*11.)*11.;
	center.z+=sin(time_local*.067+seed.z*9.)*5.;
	vec2 size=vec2(27.+seed.z*48.,3.7+seed.w*8.);
	vec3 sx=INV_VIEW_MATRIX[0].xyz;
	vec3 sy=INV_VIEW_MATRIX[1].xyz;
	vec3 q=center+sx*(VERTEX.x*size.x)+sy*(VERTEX.y*size.y);
	q.y=max(q.y,.06);
	VERTEX=q-MODEL_MATRIX[3].xyz;
	drift=seed.xz+vec2(time_local*.0017,-time_local*.00063);
	shade=(sky.y*.115+sky.z*.298)*smoothstep(6.,22.,distance(center.xz,focus));
}
void fragment(){
	float a=texture(grain,UV*vec2(.225,.053)+drift).r;
	float b=texture(grain,UV*vec2(.043,.023)-drift*.51).r;
	float alpha=1.-smoothstep(.13,.5,length(UV-.5));
	ALBEDO=mix(vec3(.608,.689,.72),vec3(.848,.848,.764),sky.z);
	ALPHA=alpha*shade*(.31+.46*a+.37*b);
}
