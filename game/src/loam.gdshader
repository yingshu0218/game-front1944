shader_type spatial;
render_mode specular_disabled;
uniform float winter=0.;
uniform bool on_ridge=false;
uniform bool coast=false;
uniform float surf_limit;
uniform sampler2D verge:filter_linear_mipmap,repeat_disable;
uniform sampler2D winter_data:filter_linear_mipmap,repeat_disable;
uniform sampler2D earth: source_color,filter_linear_mipmap_anisotropic;
uniform sampler2D ground_data:filter_linear_mipmap,repeat_disable;
uniform sampler2D grit:repeat_enable,filter_linear_mipmap;
uniform float time_field=0.0;
uniform float edge=0.;
uniform vec3 skies=vec3(1.,0.,0.);
uniform float shower=0.;
uniform vec4 glow=vec4(0.);
varying vec3 world;
varying float pasture;
varying vec2 grade;
// The ebb leaves a dark band under a thinner moving edge of foam.
// Use the field clock so pausing, replay speed and surf stay together.
vec3 shoreline(vec2 p,float t,float lump,float fine,float chips,vec3 inland){
	float dune=smoothstep(-18.,-6.,p.x+6.*lump+2.*fine+1.35*sin(p.y*.22));
	float surf_grade=smoothstep(-25.,-18.,p.x)*(1.-smoothstep(-15.,-10.,p.x));
	float lane=(p.y<-17.?-34.:(p.y>17.?34.:0.))+(p.y<-17.?1.:-1.)*(clamp((p.x+28.)/18.,.0,1.)*4.-2.);
	float pass=1.-smoothstep(2.5,3.5,abs(p.y-lane)+fine*.71+chips*.54);
	float beach=p.x-surf_limit-12.-38.*smoothstep(7.,34.,p.y)+2.7*sin(.098*p.y)+1.12*sin(.248*p.y)+.92*lump;
	float tide=beach-2.15*sin(t*.94+.128*p.y)-.94*sin(t*1.56+p.y*.41);
	float damp=1.-smoothstep(1.,28.,beach+3.2*fine+2.1*chips);
	vec3 strand=mix(vec3(.684,.591,.444),vec3(.345,.337,.298),damp);
	float ripple=sin(6.9*p.x+4.*sin(.35*p.y)+5.*lump+fine*.95);
	strand*=1.+.25*lump+.15*fine+.13*chips+.037*ripple*(1.-smoothstep(.14,.95,fwidth(p.x)));
	vec3 chalk=vec3(.687,.598,.473)*(.92+.47*fine+.33*chips-.14*sin(7.*world.y+3.*lump));
	vec3 color=mix(mix(strand,inland,dune),chalk,surf_grade);
	float rut=smoothstep(.14,.45,abs(abs(lane-p.y+fine*.33)-1.15));
	color=mix(color,vec3(.541,.405,.255)*(.73+.31*rut+.29*fine+.26*chips),pass*smoothstep(-32.,-27.,p.x)*(1.-smoothstep(-10.,-8.,p.x)));
	vec2 scroll=vec2(-.038,.013)*t;
	float wave=texture(grit,p*vec2(.053,.017)+scroll).r-.5;
	float froth=texture(grit,p*vec2(.12,.047)+scroll*.28).r;
	float shore=tide+wave*.74+chips*.46;
	float current=beach+.86*sin(.35*p.y+t*.33)+1.36*wave+fine*.49;
	float swell=.5+.5*cos(.64*current-t*1.42);
	float curl=smoothstep(.69,.99,swell+.32*wave)*smoothstep(.0,4.,-tide);
	vec3 sea=mix(vec3(.079,.213,.27),vec3(.269,.482,.468),smoothstep(-24.,1.,shore));
	sea*=.94+.49*wave+.16*fine+.26*swell;
	sea=mix(sea,vec3(.528,.653,.644),smoothstep(-4.,.2,shore)*.58);
	float scum=smoothstep(.38,.83,froth+.46*wave+.11*chips);
	float lace=1.-smoothstep(.02,.47+scum*.43,abs(shore));
	float foam=clamp(lace*.95+(curl*.82+smoothstep(-3.4,.21,shore)*.79)*scum,.0,1.);
	vec3 frosted=mix(sea,vec3(.932,.965,.913),foam);
	return mix(frosted,color,smoothstep(.1,.55,shore));
}
void vertex(){
	world=VERTEX;
	pasture=coast ? 0. : UV2.x;
	grade=coast ? vec2(0.) : NORMAL.xz;
}
float hash(vec2 p){
	vec3 p3=fract(p.xyx*vec3(.1031,.103,.0973));
	p3+=dot(p3,p3.yzx+33.33);
	return fract((p3.x+p3.y)*p3.z);
}
float rings(vec2 p){
	vec2 id=floor(p);
	float r=hash(id);
	float t=fract(time_field*(1.17+.59*r)+r*7.9);
	vec2 d=fract(p)-vec2(.34+.32*r,.34+.32*fract(17.31*r));
	float a=abs(length(d)-.294*t);
	float aa=max(.009,fwidth(a)*.67);
	return (1.-smoothstep(.0,aa,a))*(1.-t)*smoothstep(.0,.11,t);
}
void fragment(){
	vec2 p=world.xz;
	vec4 margins=vec4(0.);
	float far_field=1.-smoothstep(-221.,-209.,p.x);
	if(!coast){
		vec2 fringe=texture(grit,p*.047).rg-.5;
		margins=texture(verge,(p+vec2(352.,80.)+fringe*.91)/vec2(320.,160.));
	}
	vec2 mask_uv=on_ridge ? vec2((UV.x+.5)/1.5,UV.y) : UV;
	vec4 fields=texture(ground_data,mask_uv);
	vec3 base=texture(earth,UV).rgb;
	vec2 grain=mat2(vec2(.93,.31),vec2(-.31,.93))*p;
	float t=time_field;
	float road=fields.x;
	float dark=fields.y;
	float scar=fields.a;
	float rain=skies.y;
	float haze=skies.z;
	float detail=texture(grit,grain*.042).r-.5;
	float clump=texture(grit,p*.0118).r-.5;
	float chips=texture(grit,grain*.215).r-.5;
	float drift=texture(grit,p*.00081+vec2(.0013,-.00068)*t).r;
	float cloud=smoothstep(.22,.74,drift+.145*sin(.065*p.x+.045*p.y+t*.19));
	if(on_ridge){
		// Disturb the map-space contours at soil scale. Keep village
		// paving, house shadows and the snow mask out of this field.
		vec2 bend=vec2(clump+.58*detail,detail+.45*chips);
		fields=texture(ground_data,mask_uv+.0023*bend);
		road=fields.r;
		dark=fields.g;
		scar=smoothstep(.045,.99,fields.a+detail*.31+chips*.147);
		float dry=smoothstep(.055,.82,.46+1.04*clump+.49*detail+.09*sin(dot(p,vec2(.41,1.22))));
		vec3 grass=mix(vec3(.289,.313,.205),vec3(.482,.412,.261),dry);
		vec3 clay=mix(vec3(.269,.198,.144),vec3(.539,.414,.28),.68+clump+.51*chips);
		base=mix(grass,clay,smoothstep(.06,.96,road+.39*detail+.19*chips));
		// The lower floor collects water. Irregular wet earth
		// at their centres and broken edges pick up the low sun.
		road=max(road,scar);
		base*=1.-smoothstep(.53,.99,scar)*.24;
		if(coast)base=shoreline(p,t,clump,detail,chips,base);
	}
	float sun=(.742+.345*cloud)*skies.x+(.938+.124*cloud)*haze+.955*rain;
	// Thin wet ruts follow the roads; darker earth and small worn cobbles in town.
	float street=on_ridge?0.:(1.-smoothstep(19.,33.,length(p*vec2(.86,1.56))))*road;
	vec2 setts=vec2(p.x*2.39,p.y*3.93)+clump*.21+chips*.103;
	setts.x+=mod(floor(setts.y),2.)*.5;
	float stone=hash(floor(setts));
	vec2 rim=abs(fract(setts)-vec2(.5));
	float gap=smoothstep(.39,.497,max(rim.x,rim.y));
	float resolve=1.-smoothstep(.25,1.14,fwidth(setts.x)+fwidth(setts.y));
	vec3 pave=mix(vec3(.374,.339,.283),vec3(.573,.542,.476),stone);
	pave*=.967-.23*gap+.296*chips+.197*detail;
	base=mix(base,pave,street*resolve*clamp(.492+clump+.34*detail,.0,.87));
	base*=1.+(.135+.21*edge)*chips+.221*detail+.153*clump;
	base=mix(base,vec3(.226,.181,.142)*(.866+chips*.63+detail*.39),clamp(scar*(.92+chips*.23),0.,1.));
	float wet=rain*.92+.27*haze;
	base*=mix(vec3(1.),vec3(.63,.687,.707),wet*(.75+.23*road+detail*.64));
	float pools=smoothstep(.608,.734,fields.z+clump*.13+detail*.096+chips*.074+(.074*rain));
	pools*=clamp(.087+road*.76+scar,0.,1.)*(rain+.23*haze);
	float waves=0.;
	if(edge>.03){
		float sand=texture(grit,grain*.88).r-.5;
		base+=edge*vec3(.085,.076,.065)*smoothstep(.246,.415,sand+chips*.41);
		base*=1.+edge*sand*.328;
	}
	if(rain>.01 && edge>.008 && winter<.5){
		waves=rings(p*2.3)+rings(p.yx*1.52-vec2(.215,.378));
	}
	float sky=texture(ground_data,mask_uv+vec2(.00064+.00045*chips,.0065+.0009*clump)).y;
	float shimmer=texture(grit,p*.045+vec2(.0022,-.00056)*t).r;
	float glint=clamp(.94-.696*sky+.13*shimmer+.18*detail,.0,1.1);
	vec3 mirror=mix(vec3(.641,.76,.841),vec3(.97,.883,.704),haze)*glint;
	base=mix(base,mirror,clamp(pools*(.31+.46*edge+.225*shimmer),.0,.925));
	if(on_ridge)dark*=.69;
	base*=1.-dark*mix(.255,.461,skies.x);
	base*=mix(vec3(.913,.971,1.02),vec3(.99,1.,.945),skies.x)*sun;
	vec3 cover_info=texture(winter_data,UV).rgb;
	vec3 snow_light=vec3(0.);
	if(winter>.5){
		// Wind-carved ribs. Leave packed mud in wheel ruts and fresh powder on the banks.
		float rut=on_ridge ? cover_info.r : mix(cover_info.r,0.,far_field);
		rut=max(rut,margins.b*far_field*(.49+.17*clump+.18*detail));
		float contact=cover_info.b;
		float shade=cover_info.g;
		if(!on_ridge){
			contact*=1.-far_field;
			shade*=1.-far_field;
			road*=1.-far_field;
		}
		float crystals=texture(grit,p*.586).r-.5;
		float ridge=texture(grit,vec2(grain.x*.0039,grain.y*.023+clump*.002)).r-.5;
		float wind=clump*.618+detail*.36+ridge*.63+chips*.36;
		float flake=crystals*.15+chips*.19+detail*.14+ridge*.195;
		float tracked=smoothstep(.328,.97,rut+wind*.26);
		vec3 soil=mix(vec3(.387,.342,.305),vec3(.556,.499,.449),detail+.41);
		soil*=.89+chips*.539+clump*.216+crystals*.27;
		float stain=clamp(scar*.99+tracked*.912+contact*.68+road*.124+wind*.377,0.,1.);
		float coverage=1.-smoothstep(.415,.897,stain);
		float yokes=.5+.5*cos(p.x*7.4+clump*1.35+detail*.294);
		float furrow=smoothstep(.13,.74,.5+clump+.5*ridge)*(1.-road)*smoothstep(15.,56.,length(p))*(1.-contact)*yokes;
		vec3 flurry=mix(vec3(.695,.769,.837),vec3(.904,.919,.921),clamp(.554+wind*.92,0.,1.));
		flurry*=.987+.487*flake-.021*furrow-.202*rut-.189*contact;
		flurry+=vec3(.145,.147,.147)*smoothstep(.246,.459,crystals+chips*.37)*edge;
		vec3 macadam=mix(vec3(.411,.389,.362),vec3(.62,.589,.532),stone)*(.93-.25*gap+.22*chips);
		soil=mix(soil,macadam,street*resolve*.56);
		base=mix(soil,flurry,coverage);
		base=mix(base,vec3(.19,.168,.143)*(.925+chips*.97+detail*.44),scar*(.862-.21*clump));
		base*=1.-contact*.299;
		float exposure=.945+.067*cloud;
		base*=mix(vec3(.869,.891,.921),vec3(.878,.858,.839),skies.x)*exposure;
		base*=1.-.071*road-.025*furrow-.114*contact;
		base*=mix(vec3(1.),mix(vec3(.478,.588,.689),vec3(.745,.81,.859),rain+.42*haze),shade);
		snow_light=vec3(.016,.03,.046)*coverage*(.583+shade*.51);
		waves=0.;
		pools=0.;
	}else{
		// The same contact field grounds walls and roots in summer.
		if(!on_ridge)base*=1.-.219*cover_info.b;
		base*=mix(vec3(1.),vec3(.848,.915,1.084),dark*skies.x);
		base=mix(base,vec3(.805,.697,.529),.063*road);
	}
	float lamp=glow.w*(1.-smoothstep(.0,glow.z,distance(glow.xy,p)));
	// Freshly cut banks and approaches to the timber floor.
	if(!coast){
		// Grazing light across the folds and damp sediment at the foot of a slope.
		float swale=smoothstep(.04,1.04,-pasture+.12*detail);
		float shoulder=smoothstep(.16,2.15,pasture);
		base*=1.+clamp(dot(grade,vec2(-1.12,-1.28)),-.26,.24);
		base*=1.+shoulder*.065-swale*.127;
		if(on_ridge)base=mix(base,vec3(.16,.156,.084),.25*swale);
		float broken=smoothstep(.24,1.1,margins.r+.61*clump+.41*detail+.36*chips);
		vec3 mulch=mix(vec3(.174,.134,.087),vec3(.39,.333,.21),.48+.52*clump+.49*chips);
		base=mix(base,mulch,broken*(winter>.5?.32:.48));
		base*=1.-margins.g*(.29+.12*detail+.06*skies.x);
		if(on_ridge)base=mix(base,vec3(.262,.183,.118)*(.85+clump+.22*chips),margins.b*.52);
		else{
			// Drifts and exposed stubble stop at the last ploughed field.
			float rows=.5+.5*cos((p.y+p.x*.052+.18*clump)*6.78);
			float edge_rows=smoothstep(.14,.93,margins.a+.18*detail);
			base*=1.-far_field*(.044+.064*rows)*smoothstep(-.31,.33,clump+.13*detail);
			base*=1.-.048*edge_rows;
			snow_light*=1.-margins.g;
		}
	}
	float depth=(coast ? (p.x>=-10.?4.5:0.) : pasture)-world.y;
	float bank=smoothstep(.0,.17,depth+(.077*detail+.066*chips)*smoothstep(.0,.04,depth));
	base=mix(base,vec3(.332,.259,.19)*(.83+.48*chips+.42*detail+.31*clump),bank);
	if(on_ridge)base*=1.-.19*smoothstep(.52,.88,depth);
	snow_light*=1.-bank;
	ALBEDO=base;
	EMISSION=snow_light+vec3(.174,.215,.265)*(pools*.53+waves*edge*rain*min(1.,pools+.153))+vec3(1.,.32,.081)*lamp*.64;

    vec3 loc=world;
    float near_fire=min(min(distance(loc,vec3(-8.1,1.65,-10.65)),distance(loc,vec3(15.7,1.37,11.38))),min(distance(loc,vec3(-35.,2.1,-66.1)),distance(loc,vec3(6.6,1.37,73.))));
    float wick=time_field*11.+loc.y*.43;
    float flame=on_ridge?0.:(1.-smoothstep(.27,5.9,near_fire))*(.77+.13*sin(wick)+.092*sin(wick*1.683))*(1.-skies.y*.286);
    EMISSION+=vec3(.784,.226,.041)*flame*flame;
}
