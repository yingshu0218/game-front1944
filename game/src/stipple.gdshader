shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D flecks: repeat_enable,filter_linear_mipmap;
uniform float breeze=0.;
uniform float winter=0.;
uniform bool raised=false;
uniform sampler2D relief_map:filter_linear,repeat_disable;
varying float datum;
uniform bool on_ridge=false;
uniform bool concrete=false;
uniform float keep_below=.12;
uniform float leaves=0.0;
uniform bool meadow=false;
uniform bool herb=false;
uniform bool village=false;
uniform bool low_wall=false;
uniform vec3 skies=vec3(1.,0.,0.);
uniform vec4 subject=vec4(0.0);
uniform vec4 glow=vec4(0.);
varying vec3 world_pos;
varying vec3 out_normal;
void vertex(){
	if(winter>.5 && (herb || meadow))VERTEX.y*=herb?.53:.27;
	world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	datum=0.;
	if(raised){
		vec2 grid=((world_pos.xz+vec2(348.,84.))*.5+.5)/vec2(145.,85.);
		vec2 h=textureLod(relief_map,grid,.0).rg;
		datum=(dot(h,vec2(256.,1.))*255.-32768.)/4096.;
	}
	if((meadow || herb) && subject.w>.01){
		float weight=(1.-smoothstep(8.,16.,distance(world_pos.xz,subject.xz)))*subject.w;
		VERTEX.y-=weight*(herb?.76:.366);
	}
	if(leaves>.5){
		float a=sin(breeze*1.9+VERTEX.x*.22+VERTEX.z*.13);
		float b=sin(breeze*3.32+VERTEX.y*.36+VERTEX.z*.34);
		float gust=.57+.43*sin(dot(VERTEX.xz,vec2(.127,.083))+breeze*.83);
		float k=(min(VERTEX.y,.42)*(herb?.236:.097)+VERTEX.y*.0061)*(.78+gust*(.92+1.23*skies.y));
		VERTEX.xz+=k*vec2(a*.79-.21,.43*b);
	}
	out_normal=NORMAL;
}
float h2(vec2 p){
	return fract(52.982*fract(dot(p,vec2(.06711,.005837))));
}
void fragment(){
	if(subject.w>.01 && world_pos.y-datum>keep_below){
		vec3 rel=(VIEW_MATRIX*vec4(world_pos-subject.xyz,0.)).xyz;
		float shade=(1.-smoothstep(.68,1.06,length(rel.xy/vec2(6.7,3.8))))*smoothstep(.25,1.2,rel.z);
		// A narrow post can intersect the tracked actor's plane even
		// when the ordinary foreground cutaway has already ended.
		float portrait=1.-smoothstep(.90,1.48,length(rel.xy/vec2(1.14,1.51)));
		shade=max(shade,portrait*smoothstep(-1.02,-.22,rel.z));
		// Keep the cap visible at the point of contact. Distant foreground
		// obstacles can still fade to reveal the tracked actor.
		if(low_wall && world_pos.y-datum<1.62)shade*=smoothstep(2.08,3.15,rel.z);
		if(h2(floor(FRAGCOORD.xy))<shade*subject.w)discard;
	}
	vec2 uv=world_pos.xz+world_pos.y*vec2(.65,-.83);
	vec2 grain=vec2(uv.x+uv.y*.27,uv.y-uv.x*.18);
	float patch=texture(flecks,grain*.033).r-.5;
	float fines=texture(flecks,grain*.0085).r-.5;
	float tooth=texture(flecks,grain*.195).r-.5;
	vec3 tint=pow(max(COLOR.rgb,vec3(.0001)),vec3(.4545));
	float y=world_pos.y-datum;
	float rain=skies.y;
	float sun=skies.x;
	float moving=texture(flecks,world_pos.xz*.00081+vec2(.0013,-.00068)*breeze).r;
	float veil=smoothstep(.22,.74,moving+.145*sin(.065*world_pos.x+.045*world_pos.z+breeze*.19));
	float warmth=0.;
	if(leaves>.5){
		float d=texture(flecks,grain*.061).r;
		float h=smoothstep(.31,.741,d+.452*patch+.183*tooth);
		float light=smoothstep(.48,1.,abs(out_normal.y)+.41*fines);
		tint*=.649+h*.256+patch*.508+fines*.267+tooth*.226+light*.137;
		tint*=mix(vec3(.871,1.011,.952),vec3(1.045,1.013,.899),sun);
		tint+=vec3(.056,.067,.039)*smoothstep(.07,.362,d*patch+.32*fines);
		if(herb)tint*=.713+.47*smoothstep(.0,.4,y);
		NORMAL=normalize(mix(NORMAL,mat3(VIEW_MATRIX)*vec3(.0,1.0,.0),.48));
	} else {
		float roof=smoothstep(.188,.589,abs(out_normal.y))*smoothstep(2.42,3.5,y);
		float wall=1.-smoothstep(.012,.34,abs(out_normal.y));
		vec2 face=vec2(world_pos.x+world_pos.z,y);
		float leak=texture(flecks,vec2(face.x*.12,y*.009)).r;
		float band=1.-smoothstep(.17,1.784,y+fines*.65);
		tint*=.961+patch*.292+fines*.198+tooth*.232;
		tint*=1.-.286*band;
		if(village){
			vec2 blocks=vec2(face.x*1.84,face.y*4.29);
			blocks.x+=.5*mod(floor(blocks.y),2.);
			float broken=smoothstep(.468,.651,.432+patch*.51+fines*.93+tooth*.28+band*.139);
			float stone=h2(floor(blocks));
			vec2 edge=abs(fract(blocks)-vec2(.5));
			float mortar=smoothstep(.417,.494,max(edge.x,edge.y));
			float chipped=broken*(1.-smoothstep(.41,1.44,fwidth(blocks.x)+fwidth(blocks.y)));
			float white=smoothstep(.41,.638,tint.r);
			tint*=1.+wall*chipped*white*(stone*.36-.246-.183*mortar);
			tint*=1.-wall*.139*smoothstep(.484,.755,leak);
			vec2 shingles=vec2(world_pos.x*3.14,y*5.84);
			shingles.x+=.5*mod(floor(shingles.y),2.);
			float tiles=h2(floor(shingles));
			float ridges=1.-smoothstep(.025,.153,min(fract(shingles.y),fract(shingles.x)));
			tint*=1.+(tiles*.193-.08-.24*ridges)*(1.-smoothstep(.44,1.3,fwidth(shingles.x)+fwidth(shingles.y)))*roof;
			// A subtle warm reflection in isolated recessed window panes.
			warmth=wall*(1.-smoothstep(.115,.219,tint.r))*smoothstep(.0,.037,tint.b-tint.r)*smoothstep(.2,1.4,y);
			warmth*=.35+.65*smoothstep(.34,.77,leak);
		}
		tint*=1.-rain*(.184+.109*band+roof*.074);
	}
	tint*=mix(.924,1.018,veil)+sun*(veil-.5)*.136;
	vec3 bounce=vec3(.0);
	if(winter>.5){
		float value=dot(tint,vec3(.28,.586,.134));
		float high=smoothstep(.24,.75,abs(out_normal.y));
		float scatter=.48*patch+.46*fines+.34*tooth;
		float roof_top=high;
		float s=0.;
		if(leaves>.5){
			tint=mix(vec3(.187,.154,.123),vec3(.512,.473,.353),smoothstep(.09,.48,value));
			if(meadow || herb){
				tint=mix(tint,vec3(.721,.733,.753),.32+.41*patch);
				s=smoothstep(.06,.434,scatter+.212);
				if(herb)s*=.23;
			}else{
				s=smoothstep(.294,.796,high*.32+scatter+smoothstep(.54,1.534,y)*.424);
				tint*=.83+.41*patch;
			}
		}else{
			// Ridges and lintels collect snow. Deep recesses stay dark.
			float crown=smoothstep(2.48,3.83,y);
			float ridge=smoothstep(-.4,.33,patch+.54*fines+tooth*.241);
			float thaw=smoothstep(.38,.93,patch+fines*.81+.22);
			float overhang=step(.02,out_normal.y);
			s=roof_top*smoothstep(.096,.543,.389+scatter*.56+.517*crown-.71*thaw);
			s*=mix(.63,1.,overhang);
			s*=.597+.357*ridge;
			s=max(s,(1.-smoothstep(.0,.21,y+scatter*.31))*smoothstep(.116,.277,value)*.47);
			tint=mix(tint,tint*vec3(.782,.828,.86)+.01, .79);
			tint*=1.-.109*(1.-high)*smoothstep(.44,1.3,y);
		}
		s*=smoothstep(-.08,.24,y);
		vec3 powder=mix(vec3(.542,.608,.684),vec3(.785,.813,.867),.62+scatter*.716);
		tint=mix(tint,powder,clamp(s,0.,.976));
		bounce=vec3(.033,.048,.067)*s;
		warmth*=2.6;
	}else{
		tint*=mix(vec3(1.),vec3(.954,1.016,1.044),sun);
	}
	float pulse=glow.w*(1.-smoothstep(.0,glow.z,distance(vec3(glow.x,1.,glow.y),world_pos)));
	if(village){
		// Dark grime accumulates under the eaves and in the reveals.
		float stone_wall=(1.-smoothstep(.01,.38,abs(out_normal.y)))*smoothstep(.156,.37,tint.r);
		vec2 lines=vec2((world_pos.x+world_pos.z)*1.94,y*4.82);
		lines.x+=mod(floor(lines.y),2.)*.5;
		float lime=smoothstep(.411,.49,max(abs(fract(lines.x)-.5),abs(fract(lines.y)-.5)));
		float coarse=1.-smoothstep(.35,1.5,fwidth(lines.x)+fwidth(lines.y));
		tint*=1.-stone_wall*coarse*(.109*lime+.084*h2(floor(lines))+.093*smoothstep(.1,.31,patch));
	}
	if(concrete){
		float upright=1.-abs(out_normal.y);
		float streak=texture(flecks,vec2(dot(world_pos.xz,vec2(.127,.143)),y*.012)).r;
		float course=abs(fract(y*3.25+patch*.018)-.5);
		float joint=smoothstep(.46,.5,course)*(1.-smoothstep(.08,.6,fwidth(y)));
		tint*=.73+.38*patch+.28*tooth+.25*fines+upright*(streak*.24-.16*joint);
		tint*=.68+.32*smoothstep(-.08,.58,y+patch*.22);
	}else if(on_ridge){
		// The cellars are dressed in dark timber, brushwood and soil.
		tint=pow(max(tint,vec3(.001)),vec3(low_wall?1.24:1.74));
		if(!low_wall){
			float bark=texture(flecks,vec2(dot(world_pos.xz,vec2(.28,.23)),y*.051)).r;
			tint*=vec3(1.07,.975,.86)*(.71+.49*bark+.29*tooth);
		}
	}
	ALBEDO=tint;
	EMISSION=bounce+vec3(.117,.056,.021)*warmth+vec3(1.,.315,.079)*pulse*.73;

    vec3 loc=world_pos;
    float near_fire=min(min(distance(loc,vec3(-8.1,1.65,-10.65)),distance(loc,vec3(15.7,1.37,11.38))),min(distance(loc,vec3(-35.,2.1,-66.1)),distance(loc,vec3(6.6,1.37,73.))));
    float wick=breeze*11.+loc.y*.43;
    float flame=on_ridge?0.:(1.-smoothstep(.27,5.9,near_fire))*(.77+.13*sin(wick)+.092*sin(wick*1.683))*(1.-skies.y*.286);
    EMISSION+=vec3(.784,.226,.041)*flame*flame;
}
