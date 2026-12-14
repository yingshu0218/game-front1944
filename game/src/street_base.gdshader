shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
varying vec2 world;
varying vec2 half_size;
void vertex(){
	half_size=INSTANCE_CUSTOM.xy;
	world=VERTEX.xz*(2.*half_size+vec2(2.9,3.0))-vec2(.34,.38);
	VERTEX.xz=world;
}
float box_sdf(vec2 p){
	vec2 d=abs(p)-half_size+vec2(.117);
	return length(max(d,vec2(.0)))+min(max(d.x,d.y),.0)-.117;
}
void fragment(){
	float contact=1.-smoothstep(-.068,.43,box_sdf(world));
	float shadow=0.;
	for(int j=0;j<5;j++){
		float d=box_sdf(world+vec2(.196,.249)*float(j));
		shadow=max(shadow,1.-smoothstep(-.124,.141,d));
	}
	ALBEDO=vec3(.086,.098,.119);
	ALPHA=.46*contact+.235*shadow;
}
