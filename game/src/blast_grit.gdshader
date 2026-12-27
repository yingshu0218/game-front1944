shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
varying vec4 grain;

// Each instance is the whole spray around one jet. The mesh supplies
// stable per-grain launch speeds and spread instead of per-frame randoms.
void vertex() {
	float age = INSTANCE_CUSTOM.x;
	float scale = INSTANCE_CUSTOM.y;
	float seed = INSTANCE_CUSTOM.z;
	vec3 dir = MODEL_MATRIX[0].xyz;
	vec3 center = MODEL_MATRIX[3].xyz;
	float phase = VERTEX.y + seed;
	vec3 side = vec3(sin(phase),VERTEX.z,cos(phase));
	vec3 p = center + (1.0-exp(-age*8.3))*dir*VERTEX.x;
	p += side * scale * (.14+age*3.74);
	p.y -= age * age * 5.8;
	vec2 q = UV * 2.-1.;
	float size = (.012+.039*COLOR.r*COLOR.r) * scale;
	p += (INV_VIEW_MATRIX[0].xyz*q.x*1.45 + INV_VIEW_MATRIX[1].xyz*q.y) * size;
	POSITION = PROJECTION_MATRIX*VIEW_MATRIX*vec4(p,1.);
	float hot = smoothstep(.74,.96,COLOR.g)*(1.-smoothstep(.12,.52,age));
	vec3 dirt = mix(vec3(.059,.038,.021),vec3(.48,.4,.31),COLOR.b);
	float opacity = (.64+.36*COLOR.r)*(1.-smoothstep(.25,.69,age));
	vec3 hue = mix(dirt,vec3(1.,.59,.21),hot);
	if(INSTANCE_CUSTOM.w>.5) {
		hue = mix(vec3(.66,.78,.85),vec3(1.),COLOR.b);
		opacity = (.71+.29*COLOR.r)*(1.-smoothstep(.24,1.1,age));
	}
	grain = vec4(hue, opacity);
}
void fragment() {
	ALBEDO = grain.rgb;
	ALPHA = grain.a * (1.-smoothstep(.68,1.,length(UV*2.-1.)));
}
