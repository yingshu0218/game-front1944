// Project boot contact onto the ramp before solving each knee. The
// instanced basis gives travel both up/down and across the slope.
uniform vec3 ramp_limits=vec3(0.);
float sight_pitch(sampler2D palette,int row){
	if(ramp_limits.z==0.)return 0.;
	return (texelFetch(palette,ivec2(31,row),0).r*255.-127.)/390.;
}
// One posture sample for both mesh densities. Shoulders round inward
// after a startle, then the eyes rise first. The grip still feeds both
// hands and the ordinary wall-clearance and muzzle constraints below.
vec4 cover_response(sampler2D poses,int row,float free,float ready) {
	vec4 q=texelFetch(poses,ivec2(33,row),0);
	q.zw=(q.zw*255.-127.)/127.;
	return q*free*(1.-smoothstep(.57,.89,ready));
}
// x = transition, y = fraction of the step pair, z = signed stride
// in model units, w = heading of the wall relative to the torso.
vec4 lateral_step(sampler2D poses,int row,float free) {
	vec4 q=texelFetch(poses,ivec2(34,row),0);
	q.x*=free;
	q.zw=(q.zw*255.-127.)*vec2(.64,1.)/127.;
	return q;
}
void transfer_load(inout vec3 hip,inout float lean0,vec4 q,float duck) {
	if(q.x>.0){
		// Push off the inside leg, then receive the weight on the
		// leading leg. Keep the head below the lip during both steps.
		float shift=-sign(q.z)*sin(6.2831853*q.y);
		vec3 base=vec3(-.083,.616-.096*duck-.015*cos(12.56637*q.y),.052*shift);
		hip=mix(hip,wall_yaw(base,q.w),q.x);
		lean0=mix(lean0,.058*shift+.041*sign(q.z),q.x);
	}
}
// The outer boot moves first. Each planted sole cancels exactly the
// hip translation on the tangent until the other foot has landed.
void lateral_ankle(inout vec3 foot,inout float yaw,inout float pitch0,float side,vec4 q) {
	if(q.x>.0){
		float lead=step(.0,side*q.z);
		float t=clamp(q.y*2.-(1.-lead),.0,1.);
		float lift=16.*t*t*(1.-t)*(1.-t);
		float lane=.154*side+(smoothstep(.0,1.,t)-q.y)*q.z;
		vec3 ankle=vec3(-side*.076+.025*lift,.108+.069*lift,lane);
		foot=mix(foot,wall_yaw(ankle,q.w),q.x);
		yaw=mix(yaw,q.w+side*(.12+.14*lead),q.x);
		pitch0=mix(pitch0,-.137*lift,q.x);
	}
}
void cover_shoulders(inout float bow,inout float yaw,inout float lean0,vec4 q) {
	bow+=.072*q.y-.135*q.x;
	yaw+=.19*q.z+.067*q.w;
	lean0+=.099*q.w;
}
float draw_stock(inout vec3 grip,inout float yaw,inout float pitch0,vec4 q,vec2 shelter) {
	grip+=vec3(-.072*q.x-.043*q.y,-.042*q.x+.016*q.y,-.026*q.x+.017*q.w);
	yaw+=.103*q.z-.118*q.x;
	// Keep a long barrel across the chest in the trench. Let the
	// unobstructed part of the lift lead the stock, not drag it up.
	float low=shelter.y*max(q.x,q.y);
	grip.y+=shelter.y*(.124*q.x+.018*q.y);
	pitch0=mix(pitch0-.106*q.x,max(-.115,pitch0),low);
	return shelter.x*(1.-.94*q.y*shelter.y);
}
// Decode the firing line once. Body, weapon and hands all use the
// same tick, including a flash between two interpolation samples.
vec4 bore_line(sampler2D poses,int row,out vec4 tip) {
	vec3 data=texelFetch(poses,ivec2(31,row),0).gba;
	tip=vec4(0.);
	if(data.x<.001)return vec4(1.,0.,0.,0.);
	vec4 socket=texelFetch(poses,ivec2(32,row),0)*255.;
	tip=vec4((socket.xyz-vec3(0.,0.,127.))*.01,socket.w*.005);
	vec2 turn=(data.yz*255.-127.)/vec2(110.,300.);
	return vec4(cos(turn.x)*cos(turn.y),sin(turn.y),sin(turn.x)*cos(turn.y),data.x);
}
float sight_offset(float kit) {
	return kit<=1.?.030384:.036;
}
void seat_bore(vec4 line,vec4 tip,float kit,inout vec3 grip,inout mat3 frame) {
	if(line.w<.001)return;
	vec3 forward=normalize(mix(frame[0],line.xyz,line.w));
	vec3 across=normalize(cross(forward,frame[1]));
	frame=mat3(forward,cross(across,forward),across);
	grip=mix(grip,tip.xyz-frame*vec3(tip.w,sight_offset(kit),0.),line.w);
}
vec2 ramp_step(mat4 body,vec3 heel){
	float x=body[3].x;
	if(ramp_limits.z==0. || x<ramp_limits.x || x>ramp_limits.y)return vec2(0.);
	float run=ramp_limits.y-ramp_limits.x;
	float u=(x-ramp_limits.x)/run;
	float slope=ramp_limits.z/run*(.62+.38*6.*u*(1.-u));
	vec2 grade=slope*vec2(body[0].x,body[2].x)/max(.8,body[1].y);
	return vec2(dot(grade,heel.xz),atan(grade.x));
}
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
	return .115+.014*low-(.036+.009*low)*narrow;
}
// A walker vaults over the supporting leg. A runner compresses it.
float gait_rise(float angle,float flight,float run) {
	return mix(.031*cos(2.*angle+.14),-.016-(.027+.013*run)*cos(2.*angle+.32),flight);
}
// A patrolling soldier lowers the shoulders without sitting on both
// heels. Move over the weight-bearing boot and extend that knee. The
// push fades before a kneel, a dive or a planted firing stance.
vec3 gait_drive(float angle,float mobile,float pace,float flight,float low,
		float fold,float sight,float free) {
	float contact = free*pace*(1.-.78*sight)*(1.-smoothstep(.30,.83,fold));
	float walk = (1.-flight)*mobile;
	float rise = low*(.038+.053*walk)+.059*fold*walk;
	float pass = sin(2.*angle+.24);
	float lift = cos(2.*angle+.14);
	return contact*vec3(low*(.031+.011*walk)-.014*pass,
		rise+.007*walk*lift, .062*flight+.044*low+.03*walk*lift);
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
	float walk_up=(.072+.106*run)*(1.+.89*(1.-2.*s))*(.95+.10*style);
	float heel_up=(.114+.184*run)*(.90+.20*style)*2.85*v*v+.023;
	float up=lift*mix(walk_up,heel_up,flight);
	// Keep the shin folded through the passing pose. A little clearance
	// on terminal swing keeps hip-to-ankle reach inside the IK chain.
	up+=flight*(.041+.041*run)*smoothstep(.27,.64,s)*(1.-smoothstep(.76,1.,s));
	reach-=flight*(.040+.060*run)*lift*smoothstep(.16,.76,s);
	float heel=1.-smoothstep(.0,.095,r)+smoothstep(.74,.93,s);
	float toe=smoothstep(support*mix(.70,.49,flight),support,r);
	float release=smoothstep(.035,.46,s);
	float roll_walk=.184*heel-.535*toe*(1.-release)-.175*lift*(1.-smoothstep(.18,.73,s));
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
// Shared by the close and compact rigs. The first pair is load on the
// braking foot and the delayed mass of the upper body. The second pair
// separates path curvature from turning the head to look around.
vec4 load_sample(vec4 impulse0,vec4 follow0,float mobile,float free) {
	vec3 lag=(follow0.xyz*255.-vec3(127.))/127.;
	float bank=(impulse0.z*255.-127.)/127.;
	return vec4(impulse0.y,max(.0,-lag.x),bank,lag.y*mobile)*free;
}
vec3 weight_shift_at(vec4 load0,float side,float sit,float dip) {
	float brake=load0.x,carry=load0.y,bank=load0.z;
	float stop=(1.-.81*sit);
	return vec3((-.068*brake+.106*carry)*stop-.055*dip,
		-(.087*brake+.034*carry+.055*abs(bank))*stop-.027*dip,
		.052*side*brake+.066*bank-.037*side*dip);
}
// The front sole takes the load first. Let the following boot finish
// its step. Do not shift a toe that already has a world-space anchor.
void catch_step(inout vec3 foot,inout float tilt,float side,vec4 load0,
		float lead,float pace,float lock) {
	float forward=step(.0,side*lead);
	float grab=smoothstep(.05,.8,load0.x+.41*load0.y);
	float follow=smoothstep(.04,.71,load0.y)*(1.-smoothstep(.12,.68,pace));
	float take=abs(lead)*mix(.71*follow,grab,forward)*(1.-lock);
	foot=mix(foot,vec3(mix(-.19,.239,forward),.108,.171*side),take);
	foot.y+=.042*load0.x*follow*(1.-forward)*(1.-lock);
	tilt*=1.-take;
}
// Let the chest continue over the hips after the lead foot has braked.
// The butt stays close, especially while changing direction or dropping.
vec3 carry_load(vec4 load0,float dip) {
	return vec3(.022*load0.x+.046*load0.y-.04*abs(load0.z)-.047*dip,
		.038*load0.x-.017*load0.y+.047*dip,-.061*load0.w-.031*load0.z);
}
float gather_sink(float sit,float low,float moving) {
	return sin(PI*smoothstep(.04,.94,sit))*(1.-low)*(1.-moving);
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
	float inside=max(.0,.108-.034*narrow-side*place.y);
	float shorten=inside*inside/(inside+.045);
	return vec2(place.x-side*min(.084,.48*shorten),place.y+side*shorten);
}

// Use one contact solve in both meshes. On turns the unloaded leg
// passes outside the other shin. Once it lands, respect the map-space
// contact instead of pushing that foot sideways on every redraw.
vec3 walking_ankle(vec3 gait,vec4 anchor,vec4 pivot,float side,float speed,
		float r,float support,float narrow,vec2 route,float low,float side_base,
		float swivel,float tilt_gain,out float toe_yaw,out float tilt) {
	float settle=smoothstep(.03,.99,speed)*(1.-pivot.x);
	float hop=(side>.0?pivot.y:pivot.z)*pivot.x;
	toe_yaw=mix((.096-.052*narrow)*side+route.y*.22+swivel*.17,
		(anchor.z*255.-127.)/127.,anchor.w);
	tilt=gait.z*settle*tilt_gain-.13*hop;
	route/=max(1.,length(route));
	vec2 lane=vec2(-.069*side_base,gait_lane(low,narrow)+.074*side_base);
	vec2 place=mix(vec2(-.085,.138)*side,gait.x*route+lane*side,settle);
	vec2 goal=(anchor.xy*255.-vec2(127.))/169.;
	place=mix(step_clearance(place,side,narrow),goal,anchor.w);
	vec2 rocker=sole_roll(tilt,r,support);
	place+=vec2(cos(toe_yaw),sin(toe_yaw))*rocker.x;
	return vec3(place.x,rocker.y+gait.y*settle+.074*hop,place.y);
}

// A stop into a staggered stance finishes the lead step first. Keep
// the recovering boot behind the hip while the knee takes the load.
void stride_stop(inout vec3 foot,inout float tilt,float side,float lead,float amount) {
	float front=.5+.5*side*lead;
	float placed=max(amount,smoothstep(.0,mix(.76,.37,front),amount));
	vec3 landing=vec3(.419*side*lead+.056,.108,.213*side);
	float shifting=smoothstep(.064,.29,length(foot.xz-landing.xz));
	float clear=shifting*(1.-smoothstep(.125,.27,foot.y))*4.*placed*(1.-placed);
	foot=mix(foot,landing,placed);
	foot.y+=mix(.065,.052,front)*clear;
	tilt=tilt*(1.-placed)+mix(-.105,.114,front)*clear;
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
	// If the back leg extends as the chest dives, the shin pulls away
	// from the knee. Hold the rear toe until the hand is taking weight.
	float start=mix(.38-.069*dive+.079*move0.z,.364-.039*dive-.115*move0.z,back);
	float end=mix(.937-.076*dive+.044*move0.z,.817-.012*dive-.086*move0.z,back);
	return smoothstep(start,end,grounded);
}
float chest_drop(float grounded,vec4 move0) {
	return smoothstep(.014,.73-.144*move0.y*(1.-move0.z)+.13*move0.z,grounded);
}
float floor_load(float grounded,vec4 move0) {
	float dive=move0.y*(1.-move0.z);
	return smoothstep(.11-.046*dive,.48-.089*dive,grounded)*
		(1.-smoothstep(.652+.131*move0.z,.95,grounded));
}
vec3 planted_palm(float side,vec4 move0) {
	return vec3(mix(.718+.103*move0.y,.568,move0.z),.074,side*(.342+.058*move0.z));
}
// A short compression as the palm takes the weight, followed by transfer
// to the forearm. No added motion after settling into the firing pose.
vec2 prone_catch(float phase,float dive,float rise) {
	float load0=smoothstep(.25-.08*dive,.55-.06*dive,phase)*(1.-smoothstep(.56,.82,phase));
	float elbows=smoothstep(.55,.79,phase)*(1.-smoothstep(.8,1.,phase));
	return vec2(load0,elbows)*(.53+.47*dive)*(1.-rise);
}
vec3 cradle_offset(float gather,float dive,vec2 contact) {
	return vec3(.021+.038*dive,.224+.036*dive,.071)*gather+
		vec3(-.059,.046,-.016)*contact.x+vec3(-.023,.022,-.042)*contact.y;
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
