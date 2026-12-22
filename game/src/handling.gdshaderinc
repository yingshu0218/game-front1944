// Shared hand and rigid-part tracks. Local +X follows the barrel. The
// clock stops when Gear.advance pauses. No shader TIME or camera state.
float stroke_window(float t,vec4 ends) {
	return smoothstep(ends.x,ends.y,t)*(1.-smoothstep(ends.z,ends.w,t));
}
bool belt_fed(float kit) {
	return kit==5. || kit==7.;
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
	if(belt_fed(kit))at+=vec3(.048,-.019,-.044);
	return mix(at,hip+vec3(.703,.169,.103),ground);
}
vec3 loading_angles(float kit,float ground,float t) {
	vec3 a=kit<1.5?vec3(-1.04,.119,.276):vec3(-.94,.195,-.453);
	if(belt_fed(kit))a=vec3(-.98,.026,.057);
	a.x+=.048*check_hand(t,kit);
	a.y-=.064*stroke_window(t,vec4(.60,.74,.767,.837));
	return a*mix(vec3(1.),vec3(.39,.54,.73),ground);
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
vec3 clip_shift(float t,float kit) {
	float away=1.-smoothstep(.414,.627,t);
	float seat=smoothstep(kit==1.?.59:.636,.797,t);
	return vec3(-.105*away,.106-.19*away-.158*seat,.268*away+.011*(1.-seat));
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
// The off hand always retains the matching socket on the stock or grip.
vec3 working_hand(vec3 socket,float kit,float right,float t,float ground) {
	if(kit<1.5) {
		if(right<.5)return vec3(.31,-.033,-.027);
		float reach=stroke_window(t,vec4(.093,.306,.41,.623));
		vec3 palm=vec3(.137,.177,.045)+clip_shift(t,kit);
		palm.y+=.063*stroke_window(t,vec4(.766,.826,.843,.963));
		vec3 pouch=mix(vec3(-.116,-.126,.223),vec3(-.081,.039,.289),ground);
		palm=mix(palm,pouch,reach);
		return mix(socket,palm,stroke_window(t,vec4(.067,.277,.82,.962)));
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
		float show=amount*stroke_window(t,vec4(.417,.483,.709,.795));
		p=pos+(p-pos)*show+clip_shift(t,kit);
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
