// Local space: x forward, y up, z across the shoulders. Paired with
// Footing.stride_span and contact_fraction, in full two-step cycles.
float gait_span(float run, float low) {
	return mix(1.29,3.,run)*(1.-(.12-.048*run)*low);
}
float gait_support(float run) {
	return .615/(1.+1.08*run);
}

// x = fore-aft ankle position, y = sole clearance, z = boot pitch.
// Both ends of the swing match the backwards velocity of a planted
// foot. The heel trails the knee early and the shin extends late.
vec3 gait_step(float r,float run,float span,float support,float style) {
	float s=clamp((r-support)/(1.-support),0.,1.);
	float v=1.-s;
	float arc=s*v;
	float flight=span*(1.-support);
	float reach=span*(.5*support-min(r,support));
	reach+=span*support*s*s*(3.-2.*s)-flight*arc*(v*v-s*s*s*s);
	float lift=16.*arc*arc;
	float up=(.057+.134*run)*lift*(1.+.84*(1.-2.*s))*(.96+.07*style);
	float heel=1.-smoothstep(.0,.095,r)+smoothstep(.81,1.,s);
	float toe=smoothstep(support*.70,support,r)*(1.-smoothstep(.0,.38,s));
	float fold=lift*(1.-smoothstep(.18,.76,s));
	float rocker=(.167-.082*run)*heel-(.455+.135*run)*toe;
	rocker-=(.24+.58*run)*fold-.075*lift*smoothstep(.39,.75,s);
	return vec3(reach,up,rocker);
}

// Turn the shoulder girdle about the pitched spine. Turning the entire
// forward lean with it would put the head to the right of the feet.
float spine_alignment(float sight,float ground,float fall,float task,float vault) {
	return sight*(1.-ground)*(1.-fall)*(1.-task)*(1.-vault);
}
float rest_bank(float style,float lowering) {
	return .034*(style-.5)-.024*lowering;
}
