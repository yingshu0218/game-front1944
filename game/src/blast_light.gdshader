shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
varying vec4 cue;
void vertex() {
	cue = INSTANCE_CUSTOM;
	vec3 span = MODEL_MATRIX[0].xyz;
	vec3 p = MODEL_MATRIX[3].xyz;
	if (cue.z > .5) {
		vec3 side = cross(span, INV_VIEW_MATRIX[2].xyz);
		p += span * VERTEX.x + side / max(.0001,length(side)) * cue.y * VERTEX.y;
	} else {
		p += (INV_VIEW_MATRIX[0].xyz*VERTEX.x + INV_VIEW_MATRIX[1].xyz*VERTEX.y) * length(span);
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p,1.);
}
void fragment(){
	vec2 q = UV*2.-1.;
	float strength;
	if(cue.z > .5) {
		float u = abs(q.y) / (.28+.72*UV.x);
		strength = (.55+.45*UV.x) * (1.-smoothstep(.67,1.,UV.x)) * smoothstep(.0,.25,UV.x);
		strength *= .94*(1.-smoothstep(.08,.41,u))+.37*(1.-smoothstep(.03,1.,u));
	} else {
		float d = dot(q,q);
		strength = exp(-6.*d)*.54 + exp(-45.*d)*.72 + exp(-172.*d)*cue.y;
	}
	ALBEDO = mix(vec3(1.,.28,.034),vec3(1.,.89,.63),cue.w);
	ALPHA = clamp(strength*cue.x,0.,1.);
}
