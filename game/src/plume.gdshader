shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D flecks:repeat_enable,filter_linear_mipmap;
uniform float time_field=0.;
uniform float shower=0.;
uniform vec2 wind=vec2(.76,-.32);
uniform float fade=1.;
varying vec4 layer;
varying vec2 drift;
void vertex(){
	vec4 k=INSTANCE_CUSTOM;
	float t=time_field;
	float s=k.w;
	vec3 right=INV_VIEW_MATRIX[0].xyz;
	vec3 up=INV_VIEW_MATRIX[1].xyz;
	float bend=sin(t*.72+MODEL_MATRIX[3].x);
	float a=fract(t*(.094+.022*k.y)+k.x);
	float m=k.z;
	float opacity=1.;
	vec3 origin=vec3(0.);
	vec2 size=vec2(1.);
	if(m<.35){
		// Plumes rise vertically at first, then roll off the eaves.
		float r=a*(1.+a*1.6)+.24;
		origin.y=.63+16.*a;
		origin.xz=wind*(a*a*15.+a*2.7)*(1.+shower*.39);
		origin.xz+=r*vec2(cos(k.y*47.+t*.73),sin(t*1.4+k.x*24.))*.81;
		origin.x+=bend*.73*a;
		size=vec2(3.21+10.*a,4.14+8.81*a)*(.87+.25*k.y);
		opacity=smoothstep(.0,.11,a)*(1.-smoothstep(.19,.984,a))*(.673-shower*.18);
	}else if(m<.75){
		a=fract(t*(.74+.46*k.y)+k.x);
		float angle=k.x*37.;
		origin=vec3(cos(angle)*.93-.21*a,.66+a*(1.63+.54*k.y),sin(angle)*.88);
		origin.x+=.23*bend;
		origin.xz+=wind*a*.37;
		size=vec2(1.673,2.357)*(1.02-.36*a)*(1.-shower*.276);
		opacity=smoothstep(.0,.094,a)*(1.-smoothstep(.37,1.,a));
	}else{
		a=fract(t*(.211+k.y*.209)+k.x);
		origin=vec3(sin(k.x*39.+t*2.)*a*1.6,1.08+5.2*a,cos(k.y*23.+t)*a*.9);
		origin.xz+=wind*2.7*a*a;
		size=vec2(.053,.133)*(1.+k.y);
		opacity=(1.-a)*(1.-shower*.67);
	}
	VERTEX=s*(origin+right*VERTEX.x*size.x+up*VERTEX.y*size.y);
	layer=vec4(m,a,opacity*fade,k.y);
	drift=k.xy+vec2(.0029*t,.0082*t);
}
void fragment(){
	vec2 p=UV*2.-1.;
	float d=length(p);
	float n=texture(flecks,UV*.037+drift).r-.5;
	float g=texture(flecks,UV*.105-drift).r-.5;
	float age=layer.y;
	float a=1.;
	vec3 light;
	if(layer.x<.35){
		float fold=n*.67+g*.34;
		float ramp=smoothstep(-.19,.47,fold+age*.21+.146*(1.-UV.y));
		light=mix(vec3(.085,.079,.077),vec3(.454,.442,.42),ramp);
		light+=vec3(.524,.149,.015)*(1.-smoothstep(.017,.168,age));
		a=(1.-smoothstep(.16,1.04,d+fold*.75))*(1.-smoothstep(.72,1.,d))*(.83+g*.6);
	}else if(layer.x<.75){
		float tongue=texture(flecks,UV*vec2(.078,.034)+drift*1.47).r-.5;
		float heat=1.-length(vec2(p.x*(1.-.52*p.y)+n*.85,p.y*.84))+.91*g-.22*age+.861*tongue;
		light=mix(vec3(1.,.135,.018),vec3(1.,.904,.362),smoothstep(.14,.83,heat));
		a=smoothstep(.0,.494,heat)*(1.-smoothstep(.65,1.,d));
	}else{
		light=vec3(1.,.601,.091);
		a=1.-smoothstep(.29,1.,d);
	}
	ALBEDO=light;
	ALPHA=a*layer.z;
}
