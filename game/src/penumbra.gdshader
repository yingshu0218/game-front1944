shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// A ground projection of the interpolated posture. This soft shadow is also
// available in the Web and lightweight renderers without a shadow-map pass.
uniform float winter=0.;
uniform vec3 skies=vec3(1.,0.,0.);
varying vec2 world;
varying vec4 shape;
varying vec2 cast_axis;
void vertex(){
	shape=INSTANCE_CUSTOM;
	cast_axis=mix(vec2(-.794,-1.018),vec2(-1.028,-1.315),winter);
	float height=shape.w;
	vec2 size=vec2(2.73+.58*(1.-smoothstep(.43,1.28,height)))+abs(cast_axis)*height;
	world=VERTEX.xz*size+cast_axis*(height*.49);
	VERTEX.xz=world;
}
float bone(vec2 p,vec2 a,vec2 b,float radius,float blur){
	vec2 ab=b-a;
	float u=clamp(dot(p-a,ab)/max(.0001,dot(ab,ab)),0.,1.);
	return 1.-smoothstep(radius-blur,radius+blur,length(p-a-u*ab));
}
void fragment(){
	vec2 dir=shape.xy;
	vec2 across=vec2(-dir.y,dir.x);
	float tall=shape.w;
	float lean=1.-smoothstep(1.47,1.9,tall);
	float flatness=1.-smoothstep(.41,1.28,tall);
	vec2 ankle=dir*shape.z+across*.163;
	vec2 hip=cast_axis*tall*.49-dir*flatness*.26;
	vec2 neck=cast_axis*tall*.813+dir*(.064+.23*lean+.412*flatness);
	vec2 head=cast_axis*tall*.941+dir*(.093+.224*lean+.71*flatness);
	float aa=clamp(fwidth(world.x)+fwidth(world.y),.012,.224);
	float haze=.071+aa*.73;
	float limb=max(bone(world,ankle-dir*flatness,hip,.128,haze),bone(world,-ankle-dir*flatness,hip,.128,haze));
	float torso=bone(world,hip-dir*.13,neck-dir*.18,.317,haze+.063);
	float shoulders=bone(world,neck+across*.206,neck-across*.206,.193,haze+.04);
	float cap=bone(world,neck,head,.176,haze+.05);
	float cast_mask=max(max(limb,cap),max(shoulders,torso));
	float shadow=cast_mask*dot(skies,vec3(.474,.118,.218));
	float root=1.-smoothstep(.06,.791+flatness*.213,length(world-dir*flatness*.16));
	float base=bone(world,-dir*.89,dir*.866,.329,.28)*flatness;
	float contact=max(root*root*.514,base*.447);
	ALBEDO=mix(vec3(.108,.105,.087),vec3(.189,.257,.368),winter);
	ALPHA=contact+shadow*(1.-contact);
}
