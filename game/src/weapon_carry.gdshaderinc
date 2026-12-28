// One basis for the weapon and both wrists, shared across the two rigs.
// x = travelling, y = low ready, z = tucking in for a rush, w = trail.
// Blend the directions, not two transformed meshes or two gun lengths.
// Values match WeaponCarry.Family. Ranks binds the roster once, so the
// shader never needs to know which models share a movement pattern.
uniform int carry_by_kit[9];
const int LONG_RIFLE=0;
const int SHORT_RIFLE=1;
const int LIGHT_MG=2;
const int HEAVY_MG=3;
const int SMG=4;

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
float carry_mass(int family) {
	return family==HEAVY_MG?.94:(family==LIGHT_MG?.54:.0);
}
// Arms close up for a dash. Heavy weapons reduce the shoulder swing,
// lean the chest forward and load the shooting side of the trunk.
void carry_shoulders(inout float bow,inout float turn,inout float bank,
		vec4 w,float mass,float stride,float phase0,float forward) {
	float weight=carry_amount(w)*mass;
	float sweep=cos(phase0-.32)*stride;
	bow-=.046*w.z+.022*w.y+weight*(.054+.031*stride);
	turn+=.078*w.y-.048*w.z+.081*w.w*sweep;
	turn-=weight*(.071*sweep+.048);
	bank+=.069*weight+.048*w.w-.038*w.z*forward;
}
// Position of the receiver in the chest frame and yaw / pitch / cant in
// the actor frame. The trigger hand never chases the tip of a long barrel.
void carry_gun(inout vec3 receiver,inout float yaw0,inout float pitch0,out float cant,
		vec4 w,int family,float mass,vec3 pivot,mat3 chest,float turn,float phase0,
		float stride,float run,float style,vec4 decel) {
	float amount=carry_amount(w);
	cant=.0;
	if(amount<.001)return;
	// Long rifles share a shallow diagonal and a low, balanced trail.
	vec3 port=vec3(.279,.284,.154),angle=vec3(-1.01,.213,-.16);
	vec3 guard=vec3(.30,.484,.154),sights=vec3(-.29,-.252,-.096);
	vec3 fold=vec3(.257,.315,.148),tuck=vec3(-.873,.185,-.242);
	if(family==SHORT_RIFLE) {
		port=vec3(.222,.422,.106);angle=vec3(-.70,-.31,-.14);
		guard=vec3(.267,.509,.143);sights=vec3(-.178,-.24,-.077);
		fold=vec3(.238,.392,.098);tuck=vec3(-.855,.115,-.29);
	} else if(family==SMG) {
		// Pin the stock under the arm and keep the elbows tucked.
		port=vec3(.254,.397,.09);angle=vec3(-1.014,-.207,-.272);
		guard=vec3(.273,.49,.136);sights=vec3(-.15,-.178,-.105);
		fold=vec3(.232,.415,.096);tuck=vec3(-.989,-.106,-.326);
	} else if(family==LIGHT_MG) {
		// Both hands support the weapon just above belt height.
		port=vec3(.247,.255,.164);angle=vec3(-.924,.106,-.184);
		guard=vec3(.278,.399,.154);sights=vec3(-.426,-.219,-.096);
		fold=vec3(.229,.296,.167);tuck=vec3(-.938,.145,-.256);
	} else if(family==HEAVY_MG) {
		// Cradle the receiver at the hip, lifting the fore-end on a rush.
		port=vec3(.222,.212,.193);angle=vec3(-1.117,.295,-.196);
		guard=vec3(.26,.327,.187);sights=vec3(-.59,-.163,-.143);
		fold=vec3(.219,.263,.174);tuck=vec3(-1.072,.272,-.34);
	}
	float sway=cos(phase0-.43-.38*mass);
	float settle=sin(2.*phase0-.81-.55*mass);
	float offset=style-.5;
	float swing=stride*(1.-.52*mass)*(w.x+.36*w.y+.71*w.z);
	vec3 axis=angle*w.x+sights*w.y+tuck*w.z;
	vec3 seat=port*w.x+guard*w.y+fold*w.z;
	float cling=w.z+.45*w.x;
	axis+=vec3(.39*turn-.088*decel.w,.097*decel.x-.058*decel.y,.068*decel.z)*(amount-w.w);
	axis+=vec3(.125*offset,.146*offset+.054*run,.113*offset)*cling;
	// Let the elbows absorb the vertical stroke. The supported fore-end
	// travels less than the trigger hand when crossing a footfall.
	axis+=vec3(-.055*sway,.023*settle-.029*sway,.053*sway)*swing;
	seat+=vec3(-.032*sway,.014*settle,-.019*sway)*swing;
	seat+=vec3(.0,.035*offset+.015*run,.021*offset)*cling;
	// Trail carry pivots at the balance point. Keep the receiver outside
	// the moving thigh, and swing it opposite the free arm.
	float pendulum=-cos(phase0-.13);
	vec3 trail=pivot+chest*vec3(-.024+.112*pendulum,.016+.044*run,.36);
	trail.y+=.028*settle*stride;
	trail.x+=.103*run;
	axis+=vec3(-.042+.035*pendulum,-.132+.106*pendulum-.045*run,-.42+.088*settle)*w.w;
	receiver=receiver*(1.-amount)+pivot*(amount-w.w)+chest*seat+trail*w.w;
	yaw0=yaw0*(1.-amount)+axis.x;
	pitch0=pitch0*(1.-amount)+axis.y;
	cant=axis.z;
}
// Only socket offsets depend on the physical length of the wood.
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
