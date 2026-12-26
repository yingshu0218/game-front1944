// One basis for the weapon and both wrists, shared across the two rigs.
// x = travelling, y = low ready, z = tucking in for a rush, w = trail.
// Blend the directions, not two transformed meshes or two gun lengths.
float carry_amount(vec4 w) {
	return min(1.,dot(w,vec4(1.)));
}
vec4 carry_weights(vec4 sample0,float usable,float sight,float floor_phase) {
	vec4 w=sample0*usable*(1.-smoothstep(.0,.32,floor_phase));
	// Get the support hand back under the fore-end before the stock seats.
	float regain=smoothstep(.0,.52,sight)*w.w;
	w.w-=regain;
	w.y+=regain;
	return w/max(1.,dot(w,vec4(1.)));
}
float carry_mass(float kit) {
	return kit==7.?1.:(kit==5.?.87:(kit==4.?.54:.0));
}
// Arms close up for a dash. Heavy weapons reduce the shoulder swing,
// lean the chest forward and load the shooting side of the trunk.
void carry_shoulders(inout float bow,inout float turn,inout float bank,
		vec4 w,float mass,float stride,float phase0,float forward) {
	float weight=carry_amount(w)*mass;
	float sweep=cos(phase0-.32)*stride;
	bow-=.087*w.z+.031*w.y+weight*(.062+.036*stride);
	turn+=.102*w.y-.097*w.z+.094*w.w*sweep;
	turn-=weight*(.071*sweep+.048);
	bank+=.069*weight+.048*w.w-.038*w.z*forward;
}
// Position of the receiver in the chest frame and yaw / pitch / cant in
// the actor frame. The trigger hand never chases the tip of a long barrel.
void carry_gun(inout vec3 receiver,inout float yaw0,inout float pitch0,out float cant,
		vec4 w,float kit,vec3 pivot,mat3 chest,float turn,float phase0,
		float stride,float run,float style,vec4 decel) {
	float amount=carry_amount(w);
	cant=.0;
	if(amount<.001)return;
	// M1 Garand: diagonally across the chest. The Kar98k is longer and
	// uses a lower hand position; the carbine sits higher and closer.
	vec3 port=vec3(.275,.303,.145),angle=vec3(-1.04,.34,-.19);
	vec3 guard=vec3(.30,.484,.154),sights=vec3(-.26,-.279,-.081);
	vec3 fold=vec3(.231,.353,.142),tuck=vec3(-1.29,.49,-.34);
	if(kit==1.) {
		port=vec3(.284,.243,.164);angle=vec3(-.91,-.205,-.13);
		fold=vec3(.241,.322,.155);tuck=vec3(-1.235,.356,-.3);
		sights=vec3(-.33,-.234,-.113);
	} else if(kit==2.) {
		port=vec3(.222,.422,.106);angle=vec3(-.70,-.31,-.14);
		guard=vec3(.267,.509,.143);sights=vec3(-.178,-.24,-.077);
		fold=vec3(.215,.416,.086);tuck=vec3(-1.16,.19,-.37);
	} else if(kit==3.) {
		// MP 40: close elbows, left palm behind the projecting magazine.
		port=vec3(.262,.405,.071);angle=vec3(-.907,-.354,-.337);
		guard=vec3(.27,.501,.116);sights=vec3(-.161,-.192,-.138);
		fold=vec3(.249,.387,.063);tuck=vec3(-1.235,-.251,-.545);
	} else if(kit==6.) {
		// Thompson: reach out on the wood, keep the stock under the arm.
		port=vec3(.277,.33,.15);angle=vec3(-.825,.164,.063);
		guard=vec3(.281,.466,.139);sights=vec3(-.205,-.156,-.052);
		fold=vec3(.227,.399,.141);tuck=vec3(-1.166,.315,-.263);
	} else if(kit==4.) {
		// BAR: forward hand takes weight, receiver just above the belt.
		port=vec3(.247,.255,.164);angle=vec3(-.924,.106,-.184);
		guard=vec3(.278,.399,.154);sights=vec3(-.426,-.219,-.096);
		fold=vec3(.217,.303,.167);tuck=vec3(-1.225,.266,-.328);
	} else if(kit==5.) {
		// MG 42: lift the jacket diagonally across the left forearm.
		port=vec3(.225,.216,.164);angle=vec3(-1.09,.432,-.264);
		guard=vec3(.264,.344,.183);sights=vec3(-.56,-.075,-.146);
		fold=vec3(.215,.292,.147);tuck=vec3(-1.339,.549,-.479);
	} else if(kit==7.) {
		// M1919A6: low transverse cradle, broad contact at the right hip.
		port=vec3(.216,.21,.203);angle=vec3(-1.039,-.068,-.113);
		guard=vec3(.256,.312,.188);sights=vec3(-.632,-.107,-.089);
		fold=vec3(.214,.262,.18);tuck=vec3(-1.347,.133,-.277);
	}
	float mass=carry_mass(kit);
	float sway=cos(phase0-.43-.38*mass);
	float settle=sin(2.*phase0-.81-.55*mass);
	float offset=style-.5;
	float swing=stride*(1.-.52*mass)*(w.x+.36*w.y+.71*w.z);
	vec3 axis=angle*w.x+sights*w.y+tuck*w.z;
	vec3 seat=port*w.x+guard*w.y+fold*w.z;
	float cling=w.z+.45*w.x;
	axis+=vec3(.39*turn-.088*decel.w,.097*decel.x-.058*decel.y,.068*decel.z)*(amount-w.w);
	axis+=vec3(.162*offset,.235*offset+.145*run,.137*offset)*cling;
	axis+=vec3(-.093*sway,.049*settle-.047*sway,.083*sway)*swing;
	seat+=vec3(-.035*sway,.021*settle,-.024*sway)*swing;
	seat+=vec3(.0,.044*offset+.041*run,.023*offset)*cling;
	// Trail carry pivots at the balance point. Keep the receiver outside
	// the moving thigh, and swing it opposite the free arm.
	float pendulum=-cos(phase0-.13);
	vec3 trail=pivot+chest*vec3(-.024+.112*pendulum,.016+.044*run,.36);
	trail.y+=.028*settle*stride;
	trail.x+=.103*run;
	axis+=vec3(-.042+.035*pendulum,(kit==1.?-.077:-.194)+.106*pendulum-.045*run,-.42+.088*settle)*w.w;
	receiver=receiver*(1.-amount)+pivot*(amount-w.w)+chest*seat+trail*w.w;
	yaw0=yaw0*(1.-amount)+axis.x;
	pitch0=pitch0*(1.-amount)+axis.y;
	cant=axis.z;
}
vec3 carry_socket(vec3 grip,float kit,float right,vec4 w) {
	if(kit>2.)return grip;
	vec3 support=vec3(kit==2.?.207:(kit==1.?.316:.289),-.046,-.032);
	vec3 trigger=vec3(.002,-.045,.04);
	grip=mix(grip,mix(support,trigger,right),carry_amount(w));
	return mix(grip,vec3(.117,-.052,.029),w.w*right);
}
void carry_arm(inout vec3 wrist,inout vec3 pole,vec3 shoulder,float right,
		vec4 w,float mass,float phase0,float run) {
	float side=2.*right-1.;
	pole+=vec3(-.156*w.z-.213*right*w.y,.124*mass*carry_amount(w),
		side*(.234*w.y-.284*w.z+.274*carry_amount(w)*mass));
	if(right>.5 || w.w<.001)return;
	// At phase zero the right heel is striking and the left arm leads.
	float sweep=cos(phase0+.14);
	vec3 free_hand=shoulder+vec3(.119+(.208+.122*run)*sweep,
		-.481+.137*run+.14*sweep+.032*sweep*sweep,-.065-.062*run);
	// The hand passes in front of the belt on the way back to the wood.
	float release=smoothstep(.023,.8,w.w);
	wrist=mix(wrist,free_hand,release)+vec3(.182,.026,-.058)*(4.*release*(1.-release));
	pole=mix(pole,vec3(-.94,-.44-.32*sweep,-.28),release);
}
