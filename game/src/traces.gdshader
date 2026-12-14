shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D grain:repeat_enable,filter_linear_mipmap;
uniform sampler2D earth:source_color,filter_linear_mipmap;
uniform float winter=0.;
uniform float strength=1.;
varying vec2 weight;
varying vec2 ground;
void vertex(){
	weight=INSTANCE_CUSTOM.xy;
	ground=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
void fragment(){
	vec2 q=(UV-.5)*2.;
	float alpha=0.;
	vec3 color=vec3(.076,.056,.05);
	if(weight.x<.5){
		float d=length(q);
		alpha=1.-smoothstep(.09,.985,d);
	} else {
		vec3 soil=texture(earth,ground/432.+.5).rgb;
		float road=smoothstep(.019,.084,soil.r-soil.g);
		float noise=texture(grain,ground*.4).r-.5;
		float grit=texture(grain,ground*1.63).r-.5;
		vec2 foot=q+vec2(.068*noise,.16*grit);
		float heel=length(max(abs(foot-vec2(-.491,.0))-vec2(.155,.46),vec2(.0)))*5.;
		float sole=length((foot-vec2(.313,.0))*vec2(1.945,1.276));
		float edge=min(heel,sole);
		float tread=.62+.38*smoothstep(-.735,-.132,cos(foot.x*34.+abs(foot.y)*3.));
		alpha=(1.-smoothstep(.73,1.09,edge))*tread*clamp(.431+.41*noise+.55*grit,.02,.71)*mix(.42,1.,road);
		color=soil*vec3(.374,.321,.32);
		if(winter>.5){
			float ridge=1.-smoothstep(.029,.17,abs(edge-1.026));
			float bed=(1.-smoothstep(.71,1.,edge))*(.778+.21*tread);
			float ice=smoothstep(.33,.63,foot.y+.29*foot.x+grit*.53);
			color=mix(vec3(.191,.237,.317),vec3(.71,.797,.835),ice*.59);
			color=mix(color,vec3(.95,.971,.976),ridge*smoothstep(-.5,.51,foot.x+foot.y));
			alpha=clamp((bed*.81+.573*ridge)*(.85+grit*.4),0.,1.);
		}
	}
	ALBEDO=color;
	ALPHA=alpha*weight.y*strength;
}
