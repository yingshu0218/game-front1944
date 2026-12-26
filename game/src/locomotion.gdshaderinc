// Local space: x forward, y up, z across the shoulders. Paired with
// Footing.stride_span and contact_fraction, in full two-step cycles.
float gait_span(float run, float low) {
	return mix(1.29,3.,run)*(1.-(.12-.048*run)*low);
}
float gait_support(float run) {
	return .615/(1.+1.08*run);
}
// Flight replaces double support through the walk/jog transition. Keep
// the same phase clock and distance for the two gaits, including stops.
float gait_flight(float run) {
	return smoothstep(.16,.56,run);
}
float gait_lane(float low,float narrow) {
	return .138+.052*low-(.046+.023*low)*narrow;
}
// Move the pelvis through its low point just before mid-support. Both
// feet are clear near the crest. The head and the pack react separately.
float gait_rise(float angle,float flight,float run) {
	return mix(.022*cos(2.*angle+.05),-.016-(.027+.013*run)*cos(2.*angle+.32),flight);
}

// x = fore-aft ankle position, y = sole clearance, z = boot pitch.
// Both ends of the swing match the backwards velocity of a planted
// foot. The heel trails the knee early and the shin extends late.
vec3 gait_step(float r,float run,float span,float support,float style) {
	float s=clamp((r-support)/(1.-support),0.,1.);
	float v=1.-s;
	float arc=s*v;
	float flight=gait_flight(run);
	// Contact is closer to the hips at speed. The extra travel is behind
	// the runner. The cubic adds one whole span with zero endpoint slopes.
	float reach=span*(support*(.5-.167*flight)-r+s*s*(3.-2.*s));
	reach-=span*(1.-support)*arc*s*s*(1.-s*s)*(1.-flight);
	float lift=16.*arc*arc;
	// Shorten the free leg early, then carry it under the thigh. The
	// heel is already descending when the knee is furthest forward.
	float walk_up=(.057+.134*run)*(1.+.84*(1.-2.*s))*(.96+.07*style);
	float heel_up=(.114+.184*run)*(.90+.20*style)*2.85*v*v+.023;
	float up=lift*mix(walk_up,heel_up,flight);
	// Keep the shin folded through the passing pose. A little clearance
	// on terminal swing keeps hip-to-ankle reach inside the IK chain.
	up+=flight*(.041+.041*run)*smoothstep(.27,.64,s)*(1.-smoothstep(.76,1.,s));
	reach-=flight*(.040+.060*run)*lift*smoothstep(.16,.76,s);
	float heel=1.-smoothstep(.0,.095,r)+smoothstep(.74,.93,s);
	float toe=smoothstep(support*mix(.70,.49,flight),support,r);
	float release=smoothstep(.0,.38,s);
	float roll_walk=.167*heel-.455*toe*(1.-release)-.24*lift*(1.-smoothstep(.18,.76,s));
	float push=(.72+.18*run)*toe*(1.-smoothstep(.10,.74,s));
	float roll_run=(.077-.044*run)*heel-push-.17*lift*(1.-smoothstep(.24,.68,s));
	float rocker=mix(roll_walk,roll_run,flight);
	return vec3(reach,up,rocker);
}
// The sole pivots around the toe through push-off. Release before the
// boot swings through. Use the same ankle origin at both detail levels.
vec2 sole_roll(float pitch0,float r,float support) {
	float radius=pitch0<0.?.204:-.092;
	float planted=1.-smoothstep(support,support+.19,r)+smoothstep(.88,1.,r);
	float sn=sin(pitch0),cs=cos(pitch0);
	return vec2((radius*(1.-cs)-.102*sn)*planted,.006+.102*cs-radius*sn);
}

// Both detail levels use the same sequence. Custom stances (wall, vault,
// rescue and injury) have their own contact targets.
vec4 stance_sample(vec4 data,float free_base) {
	return vec4((data.x*255.-127.)/127.,data.yzw)*free_base;
}
float trailing_boot(float side,vec4 move0) {
	return mix(step(side,0.),step(side*move0.x,0.),abs(move0.x));
}
float kneel_reach(float sit,float back) {
	return mix(smoothstep(.016,.45,sit),smoothstep(.46,.955,sit),back);
}
// At the start of a sidestep the sights may still be turning. Shorten
// the inside step as it closes and stagger the boots fore and aft, so
// neither foot passes through the other shin as the walk takes over.
vec2 step_clearance(vec2 place,float side,float narrow) {
	float inside=max(.0,.132-.046*narrow-side*place.y);
	float shorten=inside*inside/(inside+.045);
	return vec2(place.x-side*min(.084,.48*shorten),place.y+side*shorten);
}
// Turn the rear toe under only once the other sole has taken the load.
// A low moving stride doesn't drag a kneeling foot behind the hips.
void kneel_step(inout vec3 foot,inout float angle,float side,float back,float sit,
		float mobility,float speed,float grounded,float enabled) {
	float reach=kneel_reach(sit,back);
	float set_down=reach*enabled;
	float target=-1.145*back*smoothstep(.47,.96,sit);
	float high=.007+.102*cos(target)-.204*sin(target);
	vec3 base=vec3(mix(.393,-.423,back),high,side*.176);
	foot=mix(foot,base,set_down*(1.-mobility));
	foot.y+=sin(reach*PI)*mix(.067,.049,back)*(1.-speed*.84)*(1.-grounded)*enabled*(1.-mobility);
	angle=mix(angle,target,set_down*(1.-mobility));
}
vec3 shin_contact(vec3 ankle,float side,float slide) {
	// Follow the boot across the floor rather than interpolating the
	// bent knee through an upright leg solve halfway through a push-up.
	return vec3(ankle.x+.384,.089+.021*slide,side*(.18+.035*slide));
}
// The lower leg trails on entry. On exit the front boot draws under the
// waist while the rear shin stays on the ground. Keep the endpoints fixed.
float slide_boot(float grounded,float back,vec4 move0) {
	float dive=move0.y*(1.-move0.z);
	float start=mix(.385-.15*dive+.079*move0.z,.127-.094*dive,back);
	float end=mix(.92-.092*dive+.062*move0.z,.653-.076*dive+.035*move0.z,back);
	return smoothstep(start,end,grounded);
}
float chest_drop(float grounded,vec4 move0) {
	return smoothstep(.0,.71-.171*move0.y*(1.-move0.z)+.15*move0.z,grounded);
}
float floor_load(float grounded,vec4 move0) {
	return smoothstep(.125-.09*move0.y,.50-.17*move0.y,grounded)*
		(1.-smoothstep(.72+.08*move0.z,.995,grounded));
}
vec3 planted_palm(float side,vec4 move0) {
	return vec3(mix(.725+.158*move0.y,.568,move0.z),.069,side*(.361+.053*move0.z));
}
vec3 carry_stride(float phase,float run,float style) {
	float swing=cos(phase-.46)*run;
	return vec3(-.042*run-.016*swing,(.085+.037*style)*run,-.031*swing);
}

// Turn the shoulder girdle about the pitched spine. Turning the entire
// forward lean with it would put the head to the right of the feet.
float spine_alignment(float sight,float ground,float fall,float task,float vault) {
	return sight*(1.-ground)*(1.-fall)*(1.-task)*(1.-vault);
}
float rest_bank(float style,float lowering) {
	return .034*(style-.5)-.024*lowering;
}
