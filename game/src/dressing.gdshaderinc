// Local mesh coordinates keep the stain on the same sleeve, trouser leg
// or tunic panel while the actor turns, falls or moves on a stretcher.
varying vec4 injury_state;
varying vec2 injury_uv;
vec3 place_injury(vec3 rest,float part,float side,float zone,vec4 state){
	if(state.x>.0){
		float h=1.154;
		float offset=rest.z*side-.074;
		bool affected=part==0.;
		if(zone==1.){
			affected=part==4.&&rest.z*side>.0;
			h=1.263;
			offset=rest.x;
		}else if(zone==2.){
			affected=part==3.&&rest.z*side>.0;
			h=.727;
			offset=rest.x;
		}else if(zone==3.){
			affected=part==0.||part==4.;
			h=1.415;
			offset=rest.z*side-.198;
		}
		if(affected){
			return vec3(offset,rest.y-h,1.);
		}
	}
	return vec3(0.);
}

vec3 wound_colour(vec3 base,float fibre,vec4 stain,vec2 location){
	if(stain.x<.001)return base;
	vec2 q=location;
	float extent=stain.x*(.094+.063*stain.a);
	float dist=length(q*vec2(1.12,.92))+.028*fibre;
	float soaked=1.-smoothstep(extent*.55,extent*1.28,dist);
	// A narrowing run along the grain of the cloth.
	float line=abs(q.x+.014*sin(q.y*43.)+.016*fibre);
	float trickle=(1.-smoothstep(.002,.021,line))*smoothstep(.0,.055,-q.y);
	trickle*=1.-smoothstep(extent,2.03*extent,abs(q.y));
	float wet=stain.y*(1.-smoothstep(.0,extent,dist));
	vec3 dye=base*.21+vec3(.102,.004,.002)+wet*vec3(.137,.013,.006);
	vec3 stained=mix(base,dye,max(soaked,trickle)*.91);
	float gauze=1.-smoothstep(.043,.053,abs(q.y+.14*q.x));
	gauze*=1.-smoothstep(.102,.123,abs(q.x));
	vec3 cotton=vec3(.53,.45,.323)+.09*fibre;
	cotton*=1.-.45*(1.-smoothstep(.0,.048,dist));
	return mix(stained,cotton,gauze*stain.z);
}
