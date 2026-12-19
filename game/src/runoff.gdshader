shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D grain:repeat_enable,filter_linear_mipmap;
uniform sampler2D bank:repeat_disable,filter_linear_mipmap;
uniform float clock=0.;
uniform bool closeup=false;
uniform vec4 ripples[12];
varying vec2 surface;
void vertex(){
	surface=VERTEX.xz;
}
void fragment(){
	float t=clock;
	vec2 p=surface;
	vec2 mask_uv=p/432.+.5;
	vec3 snow=texture(bank,mask_uv).rgb;
	float grit=texture(grain,p*.277).r-.5;
	float gravel=texture(grain,p*.071).r-.5;
	float margin=abs(UV.y)+.44*gravel+.32*grit+.074*sin(p.x*5.6+UV.y*3.);
	float depth=1.-smoothstep(.49,1.03,margin);
	float line=UV.x-t*.91;
	// Two sheets of ripples under a moving, broken reflection of the sky.
	vec2 v=vec2(line*.057,UV.y*.061);
	float drift=texture(grain,v).r-.5;
	float current=texture(grain,vec2((UV.x-t*.65)*.077,UV.y*.118+.04*drift)).r-.5;
	float eddy=texture(grain,vec2(line*.016,p.y*.023)).r-.5;
	float wave=.52*sin(line*12.7+UV.y*3.1+current*5.+eddy*18.);
	wave+=.42*sin(line*7.24-UV.y*4.27+drift*6.+eddy*11.);
	float wake=0.;
	if(closeup){
		for(int i=0;i<12;i++){
			vec4 ring=ripples[i];
			float age=t-ring.z;
			if(age>=0. && age<.85){
				vec2 ray=p-ring.xy-vec2(.326*age,0.);
				float r=length(ray);
				float d=r-age*.926;
				float a=(1.-smoothstep(.0,.127,abs(d)))*(1.-age/.85);
				wake+=a*ring.w*cos(d*38.);
			}
		}
	}
	float shine=smoothstep(.149,.419,current+.51*drift+.068*wave+.38*wake);
	float shelter=texture(bank,mask_uv+vec2(.00052,.00188+.00046*current)).g;
	float shadow=clamp(.81*snow.g+.24*shelter,0.,1.);
	vec3 bed=mix(vec3(.24,.204,.157),vec3(.118,.194,.226),depth)+.112*grit+.069*gravel;
	vec3 sky=mix(vec3(.446,.573,.63),vec3(.163,.226,.278),shadow)+.04*wave+.15*eddy;
	float mirror=clamp(.37+.33*depth+.57*drift+.31*current-.14*shelter+.146*wake,.0,.92);
	vec3 wet=mix(bed,sky,mirror);
	wet*=.89+.072*wave+.135*gravel;
	float glimmer=smoothstep(.234,.433,drift+current+.067*wave);
	wet+=vec3(.46,.53,.545)*shine*(.41+.59*glimmer)+vec3(.31,.394,.416)*wake;
	// Slushy dark banks, with isolated highlights along the ice edge.
	float rim=1.-smoothstep(.006,.094,abs(margin-.947));
	wet=mix(wet,vec3(.214,.176,.142)+.182*grit+.137*gravel,smoothstep(.84,1.16,margin));
	wet+=vec3(.31,.342,.371)*rim*smoothstep(.02,.273,grit+gravel);
	ALBEDO=clamp(wet*(1.-.208*shadow),vec3(.014),vec3(.926));
	ALPHA=(1.-smoothstep(.972,1.35,margin))*smoothstep(.03,.149,UV2.x)*(.94-.32*snow.b);
}
