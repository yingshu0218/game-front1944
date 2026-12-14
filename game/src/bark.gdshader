shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D flecks: repeat_enable,filter_linear_mipmap;
uniform float breeze=0.;
uniform float winter=1.;
uniform vec3 skies=vec3(1.,0.,0.);
uniform vec4 subject=vec4(0.);
uniform vec4 glow=vec4(0.);
varying vec3 world_pos;
varying float height;
void vertex(){
	world_pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float phase=dot(world_pos.xz,vec2(.13,.21))+breeze*1.6;
	float high=smoothstep(1.3,10.,world_pos.y);
	VERTEX.xz+=high*vec2(sin(phase),.39*cos(phase*1.22))*(.073+.124*skies.y);
	height=VERTEX.y;
}
void fragment(){
	if(subject.w>.01){
		vec3 rel=(VIEW_MATRIX*vec4(world_pos-subject.xyz,0.)).xyz;
		float fade=(1.-smoothstep(.48,1.,length(rel.xy/vec2(6.7,3.8))))*smoothstep(.21,1.3,rel.z);
		if(fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(.06711,.005837))))<fade*subject.w)discard;
	}
	vec2 uv=world_pos.xz+world_pos.y*vec2(.23,-.33);
	float grain=texture(flecks,uv*.169).r-.5;
	float patch=texture(flecks,uv*.024).r-.5;
	vec3 c=pow(max(COLOR.rgb,vec3(.001)),vec3(.4545));
	float snow=smoothstep(.55,.79,c.r);
	float frost=1.-smoothstep(.0,.47,height+patch*.531);
	float root=1.-smoothstep(.0,2.38,height);
	c*=1.+grain*.53+patch*.33-root*.264;
	c=mix(c,vec3(.634,.695,.726),frost*.65);
	float light=smoothstep(.64,1.,dot(NORMAL,mat3(VIEW_MATRIX)*vec3(.0,1.,.0)));
	NORMAL=normalize(mix(NORMAL,mat3(VIEW_MATRIX)*vec3(.0,1.,.0),.19+snow*.50));
	ALBEDO=c*vec3(.84,.868,.917);
	float amber=glow.w*(1.-smoothstep(.0,glow.z,length(world_pos-vec3(glow.x,1.,glow.y))));
	EMISSION=vec3(.054,.063,.078)*snow*(.4+light*.61)+vec3(1.,.42,.12)*amber*.52;
}
