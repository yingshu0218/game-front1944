shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform float winter=0.;
uniform float time_local=0.;
uniform vec3 stand=vec3(0.,18.,0.);
uniform float span=25.;
uniform float aspect=1.78;
uniform vec3 sky=vec3(1.,0.,0.);
varying vec4 tint;
void vertex(){
	vec4 seed=INSTANCE_CUSTOM;
	float t=time_local+seed.w*73.;
	float rain=sky.y;
	vec3 right=INV_VIEW_MATRIX[0].xyz;
	vec3 up=INV_VIEW_MATRIX[1].xyz;
	vec3 wind=vec3(-2.27,-12.7,.79);
	float gust=sin(.91*time_local+seed.z*3.1);
	vec3 fall=wind*(.74+.38*seed.z);
	float period=stand.y;
	vec2 size=vec2(span*aspect*1.35,span*1.99);
	vec2 offset=vec2(t*.026,.37*cos(t*.76))*(1.-rain)+fall.xz*time_local*rain;
	vec2 center=stand.xz;
	vec2 diff=mod(seed.xy*size+offset-center+size*.5,size)-size*.5;
	float a=fract(seed.y+seed.z+seed.x);
	float y=mod(a*period+time_local*fall.y,period);
	float h=mix(.12+(.12+.57*seed.y)*min(4.3,span)+.39*gust,y,rain);
	vec3 place=vec3(center.x+diff.x,h,center.y+diff.y);
	vec3 tangent=normalize(mix(up,fall,rain));
	float thickness=max(.0014,span*.00093)*(.64+.81*seed.w);
	float high=mix(thickness*1.97,clamp(.19+.008*span,.2,.93)*(.76+.43*seed.y),rain);
	if(winter>.5){
		vec3 drift=vec3(-.337-.58*rain,-.715-.41*rain,.266)*(.691+seed.z*.74);
		float flutter=.19*sin(time_local*1.36+seed.w*73.);
		offset=drift.xz*time_local+vec2(.34*sin(.73*t)+flutter,.27*cos(.67*t));
		diff=mod(seed.xy*size+offset-center+size*.5,size)-size*.5;
		y=mod(a*period+time_local*drift.y,period);
		h=y;
		place=vec3(center.x+diff.x,h,center.y+diff.y);
		float size0=clamp(.0028*span,.0083,.11)*(.51+.931*seed.w*seed.w);
		thickness=size0;
		tangent=normalize(up+right*(.38+.23*rain+flutter));
		high=size0*(1.3+.33*rain);
	}
	vec3 v=place+tangent*VERTEX.y*high+right*VERTEX.x*thickness*1.26;
	VERTEX=v;
	float fade=(1.-smoothstep(.37,.5,abs(diff.x/size.x)))*(1.-smoothstep(.32,.5,abs(diff.y/size.y)));
	fade*=1.-smoothstep(85.,146.,span);
	float cover=1.-smoothstep(1.5,4.7,h);
	float dry=sky.x*(.47+.31*gust)*cover*(1.-smoothstep(20.,57.,span));
	float wet=rain*(.25+.39*seed.w)*smoothstep(.0,.27,y)*(1.-smoothstep(.77,1.,y/period));
	tint=vec4(mix(vec3(1.,.83,.47),vec3(.764,.851,.903),rain),(dry+wet)*fade);
	if(winter>.5){
		float shine=(.21+.53*rain+.114*sky.z)*smoothstep(.015,.39,y)*(1.-smoothstep(.83,1.,y/period));
		tint=vec4(.932,.964,1.,fade*shine*(.68+seed.w*.56));
	}
}
void fragment(){
	vec2 p=UV*2.-1.;
	float soft=(1.-smoothstep(.11,.97,abs(p.x)))*(1.-smoothstep(.04,1.,abs(p.y)));
	if(winter>.5)soft=1.-smoothstep(.13+.33*soft,.98,length(p));
	ALBEDO=tint.rgb;
	ALPHA=soft*tint.a;
}
