extends RefCounted
## One sample at loss of balance. No global clock, camera or random draws.
## The same intent is read by locomotion, the two mesh densities and the drill.
enum Shape { CURL, SIT, KNEES, TRIP, SHOULDER, BACK, ELBOW, REACH }
const LABEL=["收膝侧卧","后坐倒下","屈膝前倾","踉跄扑地","侧身落肩","仰卧屈腿","伏地收臂","伸手撑地"]
const FORWARD=[.5,0.,1.,1.,.5,0.,1.,1.]

static func begin(s,u,m,index:int):
	var clip=m.preview_form
	m.preview_form=-1
	m.fall_start=s.tick
	m.impact_fatal=m.lost
	m.impact_lift=m.lift
	# A casualty struck again while getting up still has the same support
	# side. Keep the original pose and the fraction still on the ground.
	m.rise_tick=-1
	m.angular_rate=0.
	if m.down>0.:return
	var code=absi(index*37+u.id*19+maxi(0,m.hit_tick)*13+int(100.*m.nerve))
	var stride=clampf(maxf(m.impact_momentum,m.speed*.207),.0,1.)
	var pose=m.action.pose(m,1.)
	var prone=pose.y
	var bent=pose.x
	var side=1. if cos(m.step_cycle-1.38)>=0. else -1.
	if absf(m.walking.z)>.28:side=signf(m.walking.z)
	elif stride<.25:side=1. if code%2 else -1.
	var variant=code%6
	if prone>.23:variant=Shape.ELBOW
	elif stride>.46:variant=Shape.TRIP if code%3 else Shape.REACH
	elif bent>.48:variant=[Shape.CURL,Shape.KNEES,Shape.SHOULDER,Shape.REACH][code%4]
	elif m.cover:variant=[Shape.CURL,Shape.SIT,Shape.SHOULDER][code%3]
	if clip>=0:variant=clip
	var forward=Vector2.from_angle(m.heading)
	var sideway=Vector2(-forward.y,forward.x)*side
	if not s.valid(m.at+sideway*.78) or not s.sight.clear(m.at,m.at+sideway*.78):side=-side
	if clip<0 and prone<=.23 and stride<=.46:
		var edge=m.at+forward*(1.06 if FORWARD[variant]>.75 else -1.06)
		if not s.valid(edge) or not s.sight.clear(m.at,edge):variant=Shape.CURL
	m.collapse=variant
	m.weight_side=side
	m.impact_pose=Vector4(bent,prone,stride,FORWARD[variant])
	# One fixed-step clock drives the limbs, camera, ground sound and
	# hand-off to rescuers. Time includes the last slide of the limbs.
	m.fall_ticks=(8 if prone>.56 else (12 if bent>.48 else 14))+code%2
	if variant in [Shape.SIT,Shape.KNEES,Shape.REACH]:m.fall_ticks+=2

# Others notice the buckle before contact. The time needed to clear a
# path or call a medic must not scale with the last roll of the shoulders.
static func support_lost(m,first_notice=false)->bool:
	var ticks=3 if m.impact_pose.y>.56 else (4 if m.impact_pose.x>.48 else 5)
	if first_notice:ticks=ceili(ticks*.5)
	return roundi(m.down*m.fall_ticks)>=ticks

static func contact_phase(m)->float:
	# Same contact marker as fall_contacts in fall_motion.gdshaderinc.
	var contact=.69
	if m.collapse==Shape.SIT:contact=.51
	elif m.collapse==Shape.REACH and not m.impact_fatal:contact=.78
	return lerpf(contact,.47,smoothstep(.12,.78,m.impact_pose.y))

static func touched_ground(m,previous:float)->bool:
	var contact=contact_phase(m)
	return previous<contact and m.down>=contact

# The shot is resolved once. Its visible streak still needs to reach the
# victim. Spend that delay before the buckle, catching up by first contact
# so the body sound, snow and rescue clocks all agree. Never retime a rise.
static func visible_fall(m,phase:float)->float:
	if m.hit_delay<=.0 or phase<=.0 or phase>=1. or m.fall_start<0 or m.rise_tick>=0:return phase
	var contact=contact_phase(m)
	if phase>=contact:return phase
	var start=minf(.72*contact,m.hit_delay/m.fall_ticks)
	return maxf(.0,phase-start)*contact/(contact-start)

# A drop carries a fixed location, not a live reference to a casualty.
# The original mark stays put if a medic subsequently moves the patient.
static func ground_contact(m,landing:Vector2)->Dictionary:
	var dir=1. if m.impact_pose.w>.75 else -1.
	var angle=m.heading+ground_pose(m,1.).z
	var offset=Vector2([.24,.36,-.42,.48][m.wound_zone]*dir,m.wound_side*[.14,.37,.18,.24][m.wound_zone])
	var strength=lerpf(1.-.39*m.impact_pose.x,.26,m.impact_pose.y)
	return {"mark":landing+offset.rotated(angle),"angle":angle,"strength":strength,"fatal":m.impact_fatal,"speed":m.impact_pose.z}

# Project the hip slide and the long axis of the resting body onto the
# snow. Keep the feet at the original position until the load transfers.
static func ground_pose(m,phase:float)->Vector3:
	var roll=m.impact_pose.w==.5
	var forward=1. if m.impact_pose.w>.75 else -1.
	var travel=m.impact_pose.z
	var shoulder=m.collapse==Shape.SHOULDER
	var slide=travel*(.466 if m.collapse==Shape.TRIP else .308)
	var angle=.18+.117*travel+(.28 if roll else 0.)+(.25 if shoulder else 0.)
	var cross=.097+(.09 if roll else 0.)+(.105 if shoulder else 0.)
	return Vector3(slide+.124*forward,cross*m.weight_side,angle*m.weight_side)*smoothstep(.16,.86,phase)

# Hold the heading for a few seconds between changes of attention.
# Time and identity are sufficient, leaving the match RNG untouched.
static func observe(u,m,index:int,tick:int) -> float:
	var salt=u.id*7+index*23+int(m.nerve*19.)
	var span=26+salt%19
	var now=tick+salt
	var phase=now%span
	var beat=m.gait+index*7.63+floorf(float(now)/span)*2.37
	var angle=.36*sin(beat)
	if phase<8:angle=lerpf(.36*sin(beat-2.37),angle,smoothstep(.0,8.,phase))
	return u.facing+angle

static func sample(s,u,m,index:int,pace:float,dead:bool):
	# Momentum at a hit also determines the clearance of the body on
	# the ground. Keep it independent of the visual walk/run blend.
	m.impact_momentum=move_toward(m.impact_momentum,smoothstep(1.56,3.92,pace),.201)
	if dead and (m.lost or m.wounded>0.):
		m.impact_momentum=move_toward(m.impact_momentum,0.,.31*smoothstep(.13,.42,m.down))
	m.was_protect=m.protect
	m.was_check=m.check_side
	var pain=.0
	if not dead and m.hp<.98 and m.hand==0 and m.work_pose<.2 and m.motion.y<.34:
		var age=s.tick-maxi(m.hit_tick,m.rise_tick)
		pain=(1.-m.hp)*(.52+.91*(1.-smoothstep(10.,48.,age)))
		if m.rise_tick>=0 and age<25:pain=maxf(pain,.75*(1.-smoothstep(12.,27.,age)))
		pain*=1.-.8*m.lift
		if m.down<=0. and m.rise_tick<0:m.weight_side=1. if (index+u.id)%2 else -1.
	m.protect=move_toward(m.protect,clampf(pain,.0,1.),.23)
	# Brief, asynchronous checks of a real neighbour, including at the end
	# of a halt. The eyes and head lead, the shoulders only follow a little.
	var available=not dead and not m.helping and not m.yielding and not u.waiting and m.hand==0 and m.work_pose<.1 and m.mark==-1 and m.watching==-1 and m.lift<.12 and m.gesture<.22 and m.brace<.18 and m.motion.y<.22
	var glance=.0
	if available:
		var dt=s.tick-m.look_at_tick
		if dt>=0 and dt<11 and not m.parting and pace>.18:
			glance=clampf(angle_difference(m.heading,(m.look_at_point-m.at).angle()),-.71,.71)*smoothstep(0.,4.,dt)*(1.-smoothstep(6.,11.,dt))
		elif m.step_around_until>=s.tick:
			glance=clampf(angle_difference(m.heading,(m.step_around_point-m.at).angle()),-.79,.79)
		elif s.tick>u.signal_until+9 and not u.contact and m.passing<.07:
			var phase=(s.tick+u.id*23+index*29+int(m.nerve*25.))%61
			if phase<17 and u.people.size()>1:
				var n=(index+1 if index%2==0 else index-1)%u.people.size()
				var buddy=u.people[n]
				var offset=buddy.at-m.at
				if not buddy.lost and buddy.wounded<=0. and offset.length_squared()<64. and offset.length_squared()>.08 and s.sight.clear(m.at,buddy.at):
					glance=clampf(angle_difference(m.heading,offset.angle()),-.87,.87)*smoothstep(.0,5.,phase)*(1.-smoothstep(10.,17.,phase))
	m.check_side=move_toward(m.check_side,glance,.226 if available else .42)

static func write(buf:PackedByteArray,w:int,m,a:float):
	# Bit 3 describes the original impact. Bleeding out later must not
	# change the resting pose or replay a fall.
	buf[w+56]=m.collapse+(8 if m.impact_fatal else 0)
	buf[w+57]=255 if m.weight_side>0. else 0
	buf[w+58]=roundi(255.*lerpf(m.was_protect,m.protect,a))
	buf[w+59]=127+roundi(127.*lerpf(m.was_check,m.check_side,a))
