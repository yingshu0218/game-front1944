shader_type spatial;
render_mode diffuse_burley, specular_disabled;
varying vec3 world;
float grain(vec2 p) {
	vec3 v=fract(p.xyx*vec3(.1031,.1030,.0973));
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
void vertex(){
	world=VERTEX;
}
void fragment(){
	vec2 p=vec2(world.x*.61+world.z,world.y+world.x*.13);
	float mottling=grain(floor(p*8.))*.064+grain(floor(p*51.))*.092;
	float fading=1.-smoothstep(.028,.12,fwidth(p.y));
	float ao=mix(.53,.96,smoothstep(.0,.68,world.y));
	vec3 pigment=COLOR.rgb*vec3(.942,.948,.954);
	vec3 dust=mix(vec3(.215,.209,.191),pigment,.61+.39*smoothstep(.0,.26,world.y));
	ALBEDO=dust*ao*(1.+fading*(mottling-.08));
	ROUGHNESS=.96;
}
