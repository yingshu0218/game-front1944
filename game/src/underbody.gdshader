shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
uniform vec3 skies=vec3(1.,0.,0.);
uniform float winter=0.;
uniform vec2 radius=vec2(3.21,1.58);
varying vec2 point;
varying vec2 shift;
void vertex(){
	point=VERTEX.xz;
	vec3 b=vec3(-.794,0.,-1.018)*(1.+winter*.289);
	shift=vec2(dot(b,MODEL_MATRIX[0].xyz),dot(b,MODEL_MATRIX[2].xyz))*1.12;
}
float shadow(vec2 p,vec2 width,float blur){
	vec2 q=abs(p)-width;
	return 1.-smoothstep(-blur,blur,length(max(q,0.))+min(.0,max(q.x,q.y)));
}
void fragment(){
	float occlusion=shadow(point,radius*vec2(.992,.916),.617);
	float body=max(shadow(point-shift*.815,radius,.295),shadow(point-shift*1.72,radius*vec2(.873,.886),.324));
	ALBEDO=mix(vec3(.081,.069,.056),vec3(.153,.198,.28),winter);
	ALPHA=occlusion*.56+body*(1.-occlusion*.56)*dot(skies,vec3(.42,.134,.21));
}
