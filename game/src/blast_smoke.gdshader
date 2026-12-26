shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D noise_map : repeat_enable,filter_linear_mipmap;
uniform float clock;
varying vec4 tint;
varying vec4 data;
void vertex(){
	vec2 size=vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz));
	vec4 centre=VIEW_MATRIX*vec4(MODEL_MATRIX[3].xyz,1.);
	centre.xy+=VERTEX.xy*size;
	POSITION=PROJECTION_MATRIX*centre;
	tint=COLOR;
	data=INSTANCE_CUSTOM;
}
void fragment(){
	vec2 p=UV*2.-1.;
	float a=data.x+data.y*.47;
	vec2 uv=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*p;
	vec2 adv=vec2(data.x*.29,clock*.036+data.x*.67);
	float mass=texture(noise_map,uv*.142+adv).r;
	float detail=texture(noise_map,uv*.42-adv+mass*.08).r;
	float haze=mass*.69+detail*.31;
	float border=dot(p,p)+(.51-haze)*.98;
	float opacity=1.-smoothstep(.02,.96,border);
	float relief=(.64+.59*haze-.24*p.y);
	ALBEDO=tint.rgb*relief+vec3(1.,.42,.08)*data.z*max(.0,1.-border);
	ALPHA=clamp(tint.a*opacity*(.4+haze*.91),0.,1.);
}
