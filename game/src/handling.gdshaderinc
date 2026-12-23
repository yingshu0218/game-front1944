// Shared hand and rigid-part tracks. Local +X follows the barrel. The
// clock stops when Gear.advance pauses. No shader TIME or camera state.
float stroke_window(float t,vec4 ends) {
	return smoothstep(ends.x,ends.y,t)*(1.-smoothstep(ends.z,ends.w,t));
}
bool belt_fed(float kit) {
	return kit==5. || kit==7.;
}
// Different response times, one event clock in both camera ranges.
// The stock moves first, the shoulder gives later, then the aim recovers.
vec3 firing_response(float age,float focus) {
	return focus*vec3(stroke_window(age,vec4(.0,.178,.185,.74)),
		stroke_window(age,vec4(.052,.386,.395,.956)),
		sin(3.141593*smoothstep(.49,1.,age)));
}
float barrel_rise(vec3 impulse,float kit,float supported,float cycle) {
	float arc=dot(impulse,vec3(.065,.012,-.012))-.043*cycle;
	float gain=belt_fed(kit)?.61:((kit==3.||kit==6.)?.83:1.);
	return arc*gain*(1.-.67*supported);
}
// The procedural meshes put the origin at the trigger, not the butt.
// Rotate about the butt with a free rifle, about the rest when braced.
vec3 stock_seat(mat3 gun,mat3 facing,float kit,float supported) {
	float length0=.32;
	if(kit==1.)length0=.34;
	if(kit==2.)length0=.258;
	if(kit==3.)length0=.253;
	if(kit==5.)length0=.336;
	if(kit==6.)length0=.277;
	if(kit==7.)length0=.31;
	vec3 diff=facing*vec3(-.317,-.058,0.)-gun*vec3(-length0,-.058,0.);
	diff.y*=1.-supported;
	return diff*smoothstep(.975,.996,dot(facing[0],gun[0]));
}
float draw_in(vec2 timing,float aim,float busy) {
	return timing.y*stroke_window(timing.x,vec4(.0,.175,.835,.995))
		*(1.-smoothstep(.42,.95,aim))*(1.-busy);
}
float check_hand(float t,float kit) {
	return stroke_window(t,vec4(.085,.29,.6,.81))*(kit<1.5?1.:-1.);
}
// Keep the gun low and across the chest. Prone, make the exchange out to
// the side instead of reaching through the ground for the belt.
vec3 loading_rest(vec3 hip,mat3 chest,float ground,float kit) {
	vec3 at=hip+chest*vec3(.192,.385,.136);
	at.y=max(at.y,hip.y+.215);
	// Leave space above a top-loading action for the palm, even when
	// ducked behind a low parapet with the chin over the chest.
	if(kit<1.5) {
		vec3 collar=hip+chest*vec3(.0,.56,.0);
		at.x=max(at.x+.065,collar.x+.231);
		at.y-=.041;
		at.z+=.047;
	}
	if(belt_fed(kit))at+=vec3(.048,-.019,-.044);
	return mix(at,hip+vec3(.703,.169,.103),ground);
}
vec3 loading_angles(float kit,float ground,float t,vec3 lip) {
	vec3 a=kit<1.5?vec3(-1.04,.119,.276):vec3(-.94,.195,-.453);
	if(belt_fed(kit))a=vec3(-.98,.026,.057);
	a.x+=.048*check_hand(t,kit);
	a.y-=.064*stroke_window(t,vec4(.60,.74,.767,.837));
	a*=mix(vec3(1.),vec3(.39,.54,.73),ground);
	// Keep a low barrel parallel to the near face during the exchange.
	float face=(lip.y*255.-127.)/127.;
	float tangent=clamp(-1.49+face,-1.97,-.64);
	a.x=mix(a.x,tangent,lip.x*(1.-.74*ground));
	return a;
}
mat3 cant_gun(float a) {
	float c=cos(a),s=sin(a);
	return mat3(vec3(1.,0.,0.),vec3(0.,c,s),vec3(0.,-s,c));
}
vec3 magazine_center(float kit) {
	if(kit==3.)return vec3(.204,-.157,0.);
	if(kit==4.)return vec3(.156,-.139,0.);
	if(kit==6.)return vec3(.12,-.131,0.);
	return vec3(.132,-.09,0.);
}
// The lower hand and magazine share one path. Clear the well vertically
// before moving sideways. Hide the swap at the pouch, never at the receiver.
vec3 magazine_shift(float t,float ground) {
	float clear=stroke_window(t,vec4(.176,.312,.687,.82));
	float pocket=stroke_window(t,vec4(.292,.469,.521,.69));
	return mix(vec3(0.,-.145,.0)*clear,vec3(-.252,-.117,-.295)+vec3(.0,-.013,.0),pocket)
		+ground*vec3(.0,.105,-.145)*clear;
}
// Tuck first. Raise the muzzle over the lip before extending the stock.
// The path is reversible if a near miss cuts short the lift.
void pass_lip(inout vec3 handle,inout float turn,inout float angle,vec3 lip,float scale_y,float active_wall,float rise,float aim,float free_arm) {
	float nearby=lip.x*free_arm;
	float offset=(lip.y*255.-127.)/127.;
	float height=lip.z*(255./127.)/scale_y;
	// The shoulder can retain its sight memory while the fore-end folds
	// clear of the obstacle. Do not swivel a supported barrel between shots.
	float tucked=max(nearby,active_wall)*(1.-smoothstep(.26,.77,rise))*(1.-smoothstep(.55,.89,aim)*smoothstep(.16,.68,rise));
	float raise=nearby*smoothstep(.04,.77,rise)*(1.-smoothstep(.81,1.,aim));
	// Keep the stock down at chest height until the muzzle clears the
	// obstruction. Turn along the wall even during an oblique approach.
	float tangent=clamp(-1.28+offset,-1.84,-.63);
	turn=mix(turn,mix(-1.26,tangent,nearby),tucked);
	handle.x-=.132*tucked;
	handle.y=mix(handle.y,max(handle.y,height+.058),raise);
	angle=mix(angle,.24-.166*raise,nearby*stroke_window(rise,vec4(.0,.39,.69,1.)));
}
// Keep the clip inside the palm as it leaves the pouch. Come up beside
// the receiver, move over the guide, then press straight down.
vec3 clip_shift(float t,float kit,float ground) {
	float up=smoothstep(.375,.555,t);
	float line=smoothstep(.47,.611,t);
	float seat=smoothstep(kit==1.?.617:.636,.761,t);
	vec3 belt=mix(vec3(-.236,-.237,.179),vec3(-.199,-.09,.236),ground);
	return vec3(belt.x*(1.-up),mix(belt.y,.09,up)-.145*seat, belt.z*(1.-line));
}
float open_lid(float t) {
	return stroke_window(t,vec4(.112,.297,.702,.822));
}
vec3 lid_pivot(vec3 pos,float fraction) {
	vec3 hinge=vec3(.331,.116,0.);
	vec3 d=pos-hinge;
	float a=-1.24*fraction;
	return hinge+vec3(d.x*cos(a)-d.y*sin(a),d.x*sin(a)+d.y*cos(a),d.z);
}
vec3 belt_shift(float t) {
	float place=smoothstep(.398,.646,t);
	return vec3(-.078,.043,-.208)*(1.-place)+vec3(.0,.067,.0)*sin(3.141593*place);
}
// Rotation precedes the rearward slide, and reverses only after the
// handle returns. The two peaks coincide with the two cycle events.
vec2 bolt_track(float t) {
	return vec2(stroke_window(t,vec4(.084,.221,.688,.824)),
		stroke_window(t,vec4(.222,.423,.498,.687)));
}
vec3 move_bolt(vec3 p,vec2 stroke) {
	vec3 axis=vec3(.062,.04,0.);
	return axis+cant_gun(-1.22*stroke.x)*(p-axis)-vec3(.133*stroke.y,0.,0.);
}
// The center of the ball is baked by bake_people.gd. The heel of the
// hand stays outside the receiver as the fingers hook around it.
vec3 bolt_palm(vec2 stroke) {
	return move_bolt(vec3(.061,.007,.096),stroke)*vec3(1.,.844,.844)+vec3(-.015,.013,.022);
}
float bolt_contact(float t) {
	return stroke_window(t,vec4(.0,.084,.824,.988));
}
vec3 cycle_hand(vec3 grip,vec2 stroke,float weight) {
	vec3 hand=mix(grip,bolt_palm(stroke),weight);
	hand.z+=.031*4.*weight*(1.-weight);
	return hand;
}
vec2 loader_bolt(float t) {
	return vec2(stroke_window(t,vec4(.105,.173,.865,.932)),
		stroke_window(t,vec4(.173,.236,.804,.865)));
}
float loader_grasp(float t) {
	return stroke_window(t,vec4(.043,.105,.236,.328))
		+stroke_window(t,vec4(.756,.804,.932,.987));
}
// The off hand always retains the matching socket on the stock or grip.
vec3 working_hand(vec3 socket,float kit,float right,float t,float ground,vec2 bolt) {
	if(kit<1.5) {
		if(right<.5)return vec3(.268,-.043,-.023);
		vec3 palm=vec3(.133,.151,.038)+clip_shift(t,kit,ground);
		float press=smoothstep(.566,.64,t);
		palm+=vec3(.0,.012,-.02)*press;
		palm.yz*=.844;
		float reach=stroke_window(t,vec4(.078,kit==1.?.26:.302,.805,.959));
		vec3 hand=mix(socket,palm,reach);
		if(kit==1.)return cycle_hand(hand,bolt,loader_grasp(t));
		hand.y+=.057*stroke_window(t,vec4(.752,.821,.843,.946));
		return hand;
	}
	if(belt_fed(kit)) {
		if(right>.5) {
			vec3 top=lid_pivot(vec3(.061,.148,.037),open_lid(t));
			float hold=stroke_window(t,vec4(.254,.383,.634,.716));
			return mix(socket,mix(top,vec3(.04,.01,.083),hold),stroke_window(t,vec4(.06,.145,.822,.941)));
		}
		vec3 palm=vec3(.19,.132,-.093)+belt_shift(t);
		palm.y-=.196*stroke_window(t,vec4(.22,.343,.395,.5))*(1.-ground);
		return mix(socket,palm,stroke_window(t,vec4(.197,.361,.671,.818)));
	}
	if(right>.5)return socket;
	vec3 grip=magazine_center(kit)+magazine_shift(t,ground)+vec3(-.019,-.016,-.041);
	return mix(socket,grip,stroke_window(t,vec4(.037,.175,.818,.931)));
}
// Mesh tags match bake_people.gd. Moving geometry is folded to a point
// outside its visible interval, including during other tasks or a fall.
void handle_part(inout vec3 p,inout vec3 n,float tag,float kit,float t,float amount,float ground,vec2 bolt) {
	if(tag==26.) {
		vec3 pos=magazine_center(kit);
		p=pos+(p-pos)*(1.-amount*stroke_window(t,vec4(.392,.462,.538,.61)))+amount*magazine_shift(t,ground);
	} else if(tag==27.) {
		vec3 pos=vec3(.15,.11,0.);
		float show=amount*stroke_window(t,vec4(.337,.389,.707,.766));
		p=pos+(p-pos)*show+clip_shift(t,kit,ground);
	} else if(tag==28.) {
		float raise=amount*open_lid(t);
		p=lid_pivot(p,raise);
		n=lid_pivot(n,raise)-lid_pivot(vec3(.0),raise);
	} else if(tag==29.) {
		vec3 pos=vec3(.188,.112,-.09);
		float show=amount*stroke_window(t,vec4(.403,.478,.7,.803));
		p=pos+(p-pos)*show+belt_shift(t);
	} else if(tag==30.) {
		p=move_bolt(p,bolt);
		n=cant_gun(-1.22*bolt.x)*n;
	}
}
