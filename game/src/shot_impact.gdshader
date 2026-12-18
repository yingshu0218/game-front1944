shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D grain:repeat_enable,filter_linear_mipmap;
uniform float clock=0.;
uniform bool winter=true;
varying vec4 cue;
void vertex(){
	// A stain lies flat against its own surface. Suspended dust faces the eye.
	cue=INSTANCE_CUSTOM;
	if(cue.x>.5){
		vec3 p=MODEL_MATRIX[3].xyz;
		p+=INV_VIEW_MATRIX[0].xyz*VERTEX.x*length(MODEL_MATRIX[0].xyz);
		p+=INV_VIEW_MATRIX[1].xyz*VERTEX.y*length(MODEL_MATRIX[1].xyz);
		POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(p,1.);
	}else{
		POSITION=PROJECTION_MATRIX*MODELVIEW_MATRIX*vec4(VERTEX,1.);
	}
}
void fragment(){
	vec2 p=UV*2.-1.;
	float age=cue.x<.5?clock-cue.y:cue.y;
	float seed=cue.z;
	float mat=cue.w;
	bool dirt=mat<.5;
	bool snow=dirt&&winter;
	bool wood=mat>1.5&&mat<2.5;
	bool hedge=mat>2.5&&mat<3.5;
	vec2 drift=vec2(seed,seed*.617);
	float n=texture(grain,UV*.082+drift).r-.5;
	float f=texture(grain,UV*.29-drift).r-.5;
	vec3 light=vec3(.785,.748,.69);
	vec3 dark=vec3(.266,.241,.218);
	if(dirt){
		light=snow?vec3(.903,.944,.984):vec3(.736,.624,.465);
		dark=snow?vec3(.23,.225,.226):vec3(.262,.166,.106);
	}
	if(wood){light=vec3(.877,.699,.477);dark=vec3(.329,.205,.127);}
	if(hedge){light=vec3(.639,.637,.51);dark=vec3(.18,.191,.117);}
	if(cue.x<-.5){
		// A small patch soaking into the surface after contact. Keep the
		// irregular edge fixed as the darker centre slowly dries.
		float spread=smoothstep(.01,2.34+seed,age);
		float dry=smoothstep(2.,26.,age);
		vec2 q=p+vec2(f,n)*.227;
		float dist=length(q)+n*.28+f*.22;
		float core=.16+.61*sqrt(spread);
		float edge=1.-smoothstep(core-.17,core+.13,dist);
		vec3 wet=mix(vec3(.287,.072,.054),vec3(.138,.024,.019),edge);
		ALBEDO=mix(wet,vec3(.125,.053,.037),dry)+vec3(.052*f+.026*n);
		ALPHA=edge*mat*smoothstep(.0,.49,age)*(.88+.128*n-.18*dry);
	}else if(cue.x<.5){
		p.x+=.32*n+.16*f;
		p.y+=.38*f-.14*n;
		p.x*=1.+p.y*.32;
		float r=length(p)+.68*n+.42*f;
		float pit=1.-smoothstep(.098,.47,r);
		float lip=1.-smoothstep(.25,.71,r);
		ALBEDO=mix(dark,light,.55*lip+.14*f);
		ALBEDO=mix(ALBEDO,vec3(.098,.081,.069),pit);
		ALPHA=clamp((.45+n*.57+f*.57+pit*.79+lip*.37)*(1.-smoothstep(.52,.99,r)),0.,1.)*(1.-smoothstep(2.6,5.,age));
	}else{
		float billow=texture(grain,UV*.047+drift.yx+vec2(.016,-.031)*age).r-.5;
		float plume=cue.x<1.5?1.:0.;
		if(cue.x>2.5){light=vec3(.89,.879,.823);dark=vec3(.45,.429,.39);}
		if(cue.x>3.5){light=vec3(.67,.591,.474);dark=vec3(.19,.137,.101);}
		p.x+=plume*(p.y*.176*sin(seed*49.)+n*.22);
		p.x*=1.+plume*p.y*.39;
		float r=length(p)+n*.34+f*.176+billow*.49;
		float curl=smoothstep(-.2,.62,n*.62+billow+f*.38+.34-p.y*.35);
		ALBEDO=mix(dark,light,clamp(.19+curl*.78-.37*plume,0.,1.));
		float a=(1.-smoothstep(.21,.98,r))*mix(.84,1.,curl);
		ALPHA=a*(1.-smoothstep(.03,1.,age))*(cue.x>2.5?.33:.76+.24*plume);
		if(cue.x>3.5){ALPHA*=1.66;}
	}
}
