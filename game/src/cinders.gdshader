shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// One compact ring buffer of existing effect cues. The event clock stops on pause.
uniform float clock=0.;
uniform float winter=0.;
uniform sampler2D flecks:repeat_enable,filter_linear_mipmap;
varying vec4 layer;
varying vec2 drift;
void vertex(){
	vec4 e=INSTANCE_CUSTOM;
	float t=clock-e.x;
	float k=e.y;
	float m=fract(k*19.873);
	float n=fract(k*57.13);
	float angle=k*TAU*13.76;
	vec3 right=INV_VIEW_MATRIX[0].xyz;
	vec3 up=INV_VIEW_MATRIX[1].xyz;
	vec3 radial=vec3(cos(angle),0.,sin(angle));
	vec3 center=vec3(0.);
	vec3 sx=right;
	vec3 sy=up;
	float type=e.z;
	float size=e.w;
	float duration=.65;
	float visible=1.;
	if(type<.25){
		// Elongated amber flecks follow the curved arc of the visual debris.
		duration=.51+.564*m;
		float dist=(2.08+7.86*n)*size;
		float h=(4.83+9.91*m)*size;
		center=radial*dist*t*(1.9-.83*t);
		center.y=.54+t*(h-9.78*t);
		vec3 tangent=radial*(1.9-1.66*t)*dist+vec3(.0,h-19.56*t,.0);
		vec2 proj=vec2(dot(tangent,right),dot(tangent,up));
		vec2 dir=proj/max(.001,length(proj));
		float len=(.89+2.17*n)*(1.-smoothstep(.0,.48,t))+.091;
		sx=(right*dir.y-up*dir.x)*(.134+.108*n)*size;
		sy=(up*dir.y+right*dir.x)*len*size;
		visible=smoothstep(.03,.46,center.y);
	}else if(type<.66){
		// Low, wind-blown snow or dry soil.
		duration=1.36+.84*m;
		center=radial*size*(.62+(.93+3.16*n)*(1.-exp(-4.1*t)));
		center+=vec3(-.71,.29+.65*m,.25)*t;
		center.y+=.36;
		sx*=size*(1.53+2.35*t);
		sy*=size*(.83+t*1.76);
		visible=smoothstep(.0,.158,t)*.78;
	}else{
		duration=.275+.272*n;
		center=radial*size*(.125+3.12*t)+vec3(.0,.69+t*(2.2+3.8*m)*size,.0);
		sx*=size*(2.36+3.96*t);
		sy*=size*(2.32+4.66*t);
	}
	float life=clamp(t/duration,0.,1.);
	float fade=(1.-smoothstep(.125,1.,life))*visible;
	if(size<.01 || t<.0 || t>=duration){sx=vec3(0.);sy=vec3(0.);fade=0.;}
	VERTEX=center+sx*VERTEX.x+sy*VERTEX.y;
	layer=vec4(life,type,fade,n);
	drift=vec2(k*2.7+.026*t,n-.021*t);
}
void fragment(){
	vec2 p=UV*2.-1.;
	float d=length(p);
	float a=1.;
	vec3 c=vec3(1.);
	if(layer.y<.25){
		a=(1.-smoothstep(.0,.949,abs(p.x)))*(1.-smoothstep(.08,1.,abs(p.y)));
		c=mix(vec3(1.,.945,.622),vec3(1.,.335,.06),smoothstep(.0,.79,layer.x));
	}else{
		float r=texture(flecks,drift+UV*.046).r-.5;
		float p1=texture(flecks,UV*.108-drift).r-.5;
		float v=r*.96+p1*.51;
		float plume=1.-smoothstep(.03,1.,d+v);
		a=plume*(1.-smoothstep(.654,1.,d));
		if(layer.y<.66){
			c=mix(vec3(.453,.387,.302),vec3(.823,.89,.954),winter)*(.939+.249*v);
			a*=.672;
		}else{
			float h=clamp(.598+plume-.969*layer.x+.46*v,.0,1.);
			c=mix(vec3(.93,.217,.015),vec3(1.,.958,.818),h*h);
			a=clamp(a*1.73,.0,1.);
		}
	}
	ALBEDO=c;
	ALPHA=a*layer.z;
}
