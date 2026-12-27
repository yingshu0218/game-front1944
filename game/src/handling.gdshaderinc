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
// Geometry in character space. The butt plate runs down from the
// comb. Its centre sits in the pocket inside the right deltoid.
float stock_length(float kit) {
	if(kit==1.)return .34;
	if(kit==2.)return .258;
	if(kit==3.)return .253;
	if(kit==5.)return .336;
	if(kit==6.)return .277;
	if(kit==7.)return .31;
	return .32;
}
vec3 stock_vector(float kit) {
	return vec3(stock_length(kit),kit<2.?.045:.056,0.);
}
vec3 stock_seat(mat3 gun,mat3 facing,float kit,float supported) {
	vec3 diff=gun*vec3(stock_length(kit),.058,.0)-facing*vec3(.317,.058,.0);
	diff.y*=1.-supported;
	return diff*smoothstep(.975,.996,dot(facing[0],gun[0]));
}

// Turn the right shoulder back before the butt comes up. On the
// ground the pocket moves with the shoulder instead of the breast.
vec3 shoulder_pocket(float ground) {
	return mix(vec3(.114,.539,.158),vec3(-.009,.534,.151),ground);
}
void mount_chest(inout float bow,inout float yaw,float weight,float rest,
		float ground,float side,float style,float top) {
	yaw+=weight*(.171+.044*style)*(1.-ground);
	bow+=weight*rest*(.124+.044*smoothstep(.98,1.33,top));
	// A rolled prone shot still has one elbow on the ground. Lower
	// the chest as the forward shoulder comes down, not the reverse.
	bow=mix(bow,-1.32-.146*side,weight*ground);
}
vec3 elbow_plane(vec3 pole,float right,float weight,float ground,float style) {
	vec3 tucked=mix(vec3(-.13,-1.,-.19),vec3(-.47,-1.,.39+.24*style),right);
	return mix(pole,tucked,weight*(1.-ground));
}
// Work backwards from the projectile socket. Move the pelvis between
// planted feet before solving either leg. Recoil travels into the
// shoulder, not down into the heels. A lost target grants no new aim.
vec3 seat_shoulder(vec4 line,vec4 tip,mat3 chest,float kit,vec3 torso,
		float mount,float rest,float ground,float moving,float lean_side,float recoil) {
	if(mount<.001)return vec3(0.);
	vec3 shoulder=torso+chest*shoulder_pocket(ground);
	vec3 stock=stock_vector(kit);
	vec3 anchor=vec3(.351+.498*ground-stock.x,shoulder.y,.114+lean_side);
	if(line.w>.001) {
		vec3 up=normalize(vec3(0.,1.,0.)-line.y*line.xyz);
		vec3 butt=tip.xyz-line.xyz*(tip.w+stock.x)-up*(sight_offset(kit)+stock.y);
		anchor=mix(anchor,butt,smoothstep(.0,.52,line.w));
	}
	vec3 lo=vec3(-mix(.245,.37,rest),-.135,-.127);
	vec3 hi=vec3(.17,.138,.124);
	vec3 shift=clamp(anchor-shoulder,lo,hi);
	shift.y=mix(shift.y,clamp(shift.y,-.031,.009),ground);
	shift.x-=.009*recoil;
	return shift*mount*(1.-.48*moving);
}
// Empty-magazine loads only. Grasp, pull, return and release use the
// interpolated reload counter, so a pause freezes hand and metal together.
float handle_side(float kit) {
	return kit==3.||kit==4.?-1.:1.;
}
vec3 handle_socket(float kit) {
	if(kit==2.)return vec3(.185,.047,.084);
	if(kit==3.)return vec3(.125,.028,-.088);
	if(kit==4.)return vec3(.182,.04,-.098);
	if(kit==5.)return vec3(.287,.019,.117);
	if(kit==6.)return vec3(.189,.031,.092);
	return vec3(.256,.04,.114);
}
float rack_travel(float kit,float t) {
	float span=belt_fed(kit)?.205:(kit==3.?.137:.147);
	return span*stroke_window(t,vec4(.804,.858,.876,.921));
}
float rack_weight(float kit,float right,float t) {
	if(kit<1.5||kit>7.5||handle_side(kit)*(right-.5)<.0)return .0;
	return stroke_window(t,vec4(belt_fed(kit)?.742:.708,.803,.906,.976));
}
vec3 rack_palm(vec3 hand,float kit,float right,float t) {
	float grip=rack_weight(kit,right,t);
	float side=handle_side(kit);
	vec3 to=handle_socket(kit)+vec3(-rack_travel(kit,t),.003,.028*side);
	// The wrist comes up around the outside of the receiver.
	return mix(hand,to,grip)+vec3(.004,.037,.061*side)*4.*grip*(1.-grip);
}
float draw_in(vec2 timing,float aim,float busy,float kit) {
	return timing.y*stroke_window(timing.x,vec4(.0,.175,kit<1.5?.835:.911,.995))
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
	// Clear the jacket when the hand comes around the near side.
	if(kit==3.||kit==4.) {
		vec3 collar=hip+chest*vec3(.0,.49,.0);
		at.x=max(at.x+.084,collar.x+.235);
		at.z-=.052;
	}
	return mix(at,hip+vec3(.703,.169,.103),ground);
}
vec3 loading_angles(float kit,float ground,float t,vec3 lip) {
	vec3 a=kit<1.5?vec3(-1.04,.119,.276):vec3(-.94,.195,-.453);
	if(belt_fed(kit))a=vec3(-.98,.026,.057);
	a.x+=.048*check_hand(t,kit);
	if(kit==3.||kit==4.)a.z+=.958*stroke_window(t,vec4(.624,.794,.908,.991));
	a.y-=.064*stroke_window(t,vec4(.60,.74,.767,.837));
	a*=mix(vec3(1.),vec3(.39,.54,.73),ground);
	// Keep a low barrel parallel to the near face during the exchange.
	float face=(lip.y*255.-127.)/127.;
	float tangent=clamp((kit==3.?-1.33:-1.49)+face,-1.97,-.64);
	a.x=mix(a.x,tangent,lip.x*(1.-.74*ground));
	return a;
}
mat3 cant_gun(float a) {
	float c=cos(a),s=sin(a);
	return mat3(vec3(1.,0.,0.),vec3(0.,c,s),vec3(0.,-s,c));
}
// A contact is measured in map metres. The normal and reach stay in
// character space, independent of camera, shot timing and mesh density.
vec2 wall_inward(vec3 lip) {
	float a=(lip.y*255.-127.)/127.;
	return vec2(cos(a),sin(a));
}
float weapon_reach(float kit) {
	if(kit==1.)return 1.064;
	if(kit==2.)return .758;
	if(kit==3.)return .611;
	if(kit==4.)return 1.023;
	if(kit==5.)return 1.155;
	if(kit==6.)return .688;
	if(kit==7.)return 1.116;
	return .952;
}
// If the barrel still intersects the near face, keep it along the wall.
// Rotate forward only as the stock comes up. Reversing a lift follows
// the same path, without a turn on each shot.
void clear_wall(inout vec3 at,inout float turn,inout float incline,vec3 lip,vec4 surface,
		vec2 scale,float kit,float rise,float shoulder_y,float free) {
	float weight=surface.w*lip.x*free;
	if(weight>.001) {
		vec2 face=wall_inward(lip);
		float h=lip.z*(255./127.)/scale.y;
		float gap=surface.x*(255./127.)/scale.x-dot(at.xz,face);
		float angle=(lip.y*255.-127.)/127.;
		float pull=min(.083,max(.0,gap-.21));
		float along=clamp((gap-pull-.064)/weapon_reach(kit),-.07,1.);
		float limit=angle-acos(along);
		// Keep aim independent of contact correction once clear, even
		// when recoil moves the receiver down close to the cap.
		float reach=stroke_window(rise,vec4(.015,.32,.68,.95));
		float follow=smoothstep(.19,.86,rise);
		// Let the shoulder lift before swinging the fore-end across.
		// A crouched soldier must not lift the action over the helmet.
		float collar=shoulder_y+mix(-.073,.085,follow);
		float raised=min(collar,max(at.y,h+.062));
		at.y=mix(at.y,raised,weight*stroke_window(rise,vec4(.0,.25,.68,.96)));
		float clearance=at.y+max(.0,gap)*sin(incline+.077*reach)-h;
		float swing=(1.-smoothstep(-.123,.026,clearance))*(1.-smoothstep(.60,.96,rise));
		// Pull the butt outside the tunic first. A rising muzzle clears
		// the top before the fore-end settles onto it.
		at.xz+=face*pull*weight*swing;
		turn=mix(turn,min(turn,limit),swing*weight);
		incline+=weight*reach*.09;
	}
}
// Tilt about the contact, not a fixed point in the receiver. Keep a
// long magazine or belt box behind the near face, where there is room.
void rest_gun(inout vec3 at,mat3 gun,float kit,float top,vec2 scale,vec3 lip,vec4 surface,float supported) {
	float w=supported*surface.w;
	if(w>.001) {
		vec2 face=wall_inward(lip);
		float offset=surface.x*(255./127.)/scale.x-dot(at.xz,face);
		float f=max(.43,dot(face,gun[0].xz));
		float mag=belt_fed(kit)?.272:(kit==3.||kit==4.?.25:(kit==6.||kit==2.?.194:.095));
		float pull=min(.103,max(.0,mag*f-offset));
		at.xz-=face*w*pull;
		float x=clamp((offset+pull+.071)/f,.11,weapon_reach(kit)-.024);
		float pad=belt_fed(kit)?.072:((kit==4.||kit==6.)?.069:.061);
		float rest=top/scale.y+pad-gun[0].y*x;
		at.y+=w*clamp(rest-at.y,-.074,.073);
	}
}
// Only loose webbing deforms. Let it drape down the near face, then
// lie over the cap. Do not deflect the receiver or the metal bands.
void sling_contact(inout vec3 p,vec2 scale,vec4 edge,vec3 lip,float tension) {
	float drape=tension*edge.w;
	if(drape>.001) {
		vec2 normal=wall_inward(lip);
		float gap=edge.x*(255./127.)/scale.x-dot(p.xz,normal);
		float top=lip.z*(255./127.)/scale.y+.028;
		float bend=1.-smoothstep(-.075,.126,gap);
		float depth=clamp(top-p.y,0.,.27);
		p.y+=bend*depth*drape;
		p.xz-=normal*(.077*bend*(1.-bend)*4.*drape*smoothstep(.0,.09,depth));
	}
}
// The open hand catches the vertical face, slides up with the shoulders
// and clears the cap before transferring back onto the fore-end.
vec4 catch_wall(vec3 shoulder,vec4 edge,vec3 lip,vec2 scale,float feet,float rise,float cover,float free) {
	float touch=edge.y*cover*smoothstep(.16,.71,feet)*(1.-smoothstep(.39,.81,rise))*free;
	float h=edge.z*(255./127.)/scale.y;
	float lift=smoothstep(.03,.63,rise);
	vec2 face=wall_inward(lip);
	vec2 at=face*(edge.x*(255./127.)/scale.x-.059+.089*smoothstep(.28,.585,rise));
	at+=vec2(face.y,-face.x)*(.22/scale.x);
	float height=mix(min(h-.19,shoulder.y+.064),h+.043,lift);
	vec3 goal=vec3(at.x,height,at.y);
	touch*=1.-smoothstep(.65,.745,length(goal-shoulder));
	return vec4(goal,touch);
}
vec3 plant_grip(vec3 hand,vec4 contact) {
	vec3 point=mix(hand,contact.xyz,contact.w);
	float lift=4.*contact.w*(1.-contact.w);
	point.y+=.047*lift;
	point.z-=.084*lift;
	return point;
}
// The left hand can slide along the wood. Select a reachable point
// after the final gun transform, leaving room for a bent elbow.
vec3 fore_end(vec3 socket,vec3 shoulder,vec3 trigger,mat3 gun,float kit,
		float mount,vec2 scale,vec3 lip,vec4 edge) {
	if(kit>2. || mount<.001)return socket;
	vec3 relative=transpose(gun)*(shoulder-trigger);
	float side=length(relative.yz-socket.yz);
	float reach=relative.x+sqrt(max(.0,.573*.573-side*side));
	float x=min(socket.x,reach);
	if(edge.w>.01 && lip.x>.01) {
		vec2 face=wall_inward(lip);
		float gap=edge.x*(255./127.)/scale.x-dot(trigger.xz,face);
		float limit=(gap-.082)/max(.46,dot(gun[0].xz,face));
		x=mix(x,min(x,limit),edge.w);
	}
	socket.x=mix(socket.x,max(.125,x),mount);
	return socket;
}
// The forearm stays outside a magazine. Once a belt-fed gun is actually
// resting on the parapet, the support hand can come back under the butt.
float rear_grasp(float kit,float rest,float prone,float aim,float free) {
	if(!belt_fed(kit))return .0;
	return smoothstep(.47,.987,max(rest,prone))*smoothstep(.61,.965,aim)*free;
}
vec3 grip_site(vec3 base,float kit,float right,float support) {
	if(right>.5) {
		if(kit==5.)return vec3(.07,-.107,.04);
		if(kit==7.)return vec3(.028,-.106,.047);
		if(kit==3.||kit==6.)return vec3(-.013,-.089,.042);
		return base;
	}
	if(kit==3.)return vec3(.124,-.061,-.036);
	if(kit==6.)return vec3(.269,-.052,-.03);
	if(kit==4.)return vec3(.306,-.068,-.024);
	if(!belt_fed(kit))return base;
	float around=4.*support*(1.-support);
	return mix(vec3(.344,-.078,-.051),vec3(-.115,-.095,-.074),support)
		+vec3(.0,-.089,-.168)*around;
}
// A planted palm and a two-handed tuck are alternatives. Do not let
// go of a heavy gun to reach for the face, or alternate at every peek.
float offhand_plant(float kit,float identity) {
	if(belt_fed(kit)||kit==4.)return .0;
	return 1.-step(.64,fract(identity*.581314+.17));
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
	float clear=stroke_window(t,vec4(.176,.312,.641,.728));
	float pocket=stroke_window(t,vec4(.292,.469,.521,.644));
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
vec3 load_site(vec3 socket,float kit,float right,float t,float ground,vec2 bolt) {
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
	return mix(socket,grip,stroke_window(t,vec4(.037,.175,.731,.868)));
}
vec3 working_hand(vec3 socket,float kit,float right,float t,float ground,vec2 bolt) {
	vec3 base=load_site(socket,kit,right,t,ground,bolt);
	return rack_palm(base,kit,right,t);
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
	} else if(tag==31.) {
		p.x-=amount*rack_travel(kit,t);
	} else if(tag==30.) {
		p=move_bolt(p,bolt);
		n=cant_gun(-1.22*bolt.x)*n;
	}
}
