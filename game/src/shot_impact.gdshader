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
	if(cue.x< -1.5){
		// Separated drops follow the direction of travel. Their centres
		// stay in world space while the edge slowly soaks into the snow.
		float spread=smoothstep(.02,.69,age);
		vec2 q=p+vec2(n,f)*.152;
		float d=length((q-vec2(-.38,.04))*vec2(.94,.78));
		float s=length(q-vec2(.17,.29*sin(seed*35.)));
		float v=length(q-vec2(.61,.47*cos(seed*16.)));
		float ink=min(d,min(s*1.8,v*2.95))+.095*f;
		float edge=1.-smoothstep(.173+.13*spread,.278+.17*spread,ink);
		ALBEDO=mix(vec3(.33,.051,.038),vec3(.111,.029,.018),smoothstep(.4,18.,age));
		ALPHA=edge*mat*smoothstep(.0,.073,age)*(.892+.23*n);
	}else if(cue.x<-.5){
		// Clamp growth at the time the supply stopped. Stains left behind
		// by a moving casualty only age in colour from this point on.
		float fed=max(.0,mat<.0 ? age : min(age,mat));
		float spread=1.-exp(-fed/(5.5+1.8*seed));
		float dry=mat<.0 ? .0 : smoothstep(.0,24.,age-mat);
		float fold=texture(grain,UV*.024+drift.yx).r-.5;
		vec2 q=p+vec2(f,n)*.27+vec2(fold*.22,.081*sin(p.x*7.+seed*18.));
		float dist=length(q)+n*.31+f*.24+fold*.17;
		float core=.08+.72*sqrt(spread);
		float edge=1.-smoothstep(core-.117,core+.093,dist);
		// Capillary tongues advance at slightly different speeds.
		float run=1.-exp(-fed/(6.48-1.4*seed));
		float y=q.y+.139*sin(q.x*6.1+seed*18.)+.091*n;
		float lip=1.-smoothstep(.051,.156,abs(y)+.093*q.x);
		float end=.16+.744*run;
		lip*=smoothstep(.04,.24,q.x)*(1.-smoothstep(end-.057,end,q.x));
		edge=max(edge,lip);
		float pulse=(1.-smoothstep(.0,.6,dist))*(.5+.5*sin(fed*5.+seed*31.));
		vec3 wet=mix(vec3(.421,.054,.029),vec3(.173,.012,.014),edge);
		wet+=vec3(.072,.009,.005)*pulse;
		ALBEDO=mix(wet,vec3(.111,.037,.027),dry)+vec3(.051*f+.022*n);
		ALPHA=edge*smoothstep(.0,.22,fed)*(.96+.123*n-.16*dry);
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
	}else if(cue.x>4.5){
		// Fine mist breaks apart in the air. Age is normalized separately
		// for each of the overlapping lobes, not driven by wall time.
		float turbulence=texture(grain,UV*.107+drift.yx+vec2(.047,-.029)*age).r-.5;
		vec2 vapour=p+vec2(n,f)*(.16+.22*age);
		float r=length(vapour)+.32*turbulence+.11*n+.12*f;
		float density=1.-smoothstep(.03,.98,r+.116*age);
		float fade=smoothstep(.0,.072,age)*(1.-smoothstep(.12,1.,age));
		float gaps=smoothstep(-.53,.19,f*.56+n*.39+turbulence*.94+.18-age*.32);
		ALBEDO=mix(vec3(.285,.029,.028),vec3(.63,.128,.086),clamp(.46+n+.67*turbulence,0.,1.));
		ALPHA=density*fade*(.57-.075*(cue.x-5.))*mix(.31,1.,gaps);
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
