extends RefCounted
## One sample at loss of balance. No global clock, camera or random draws.
## The same intent is read by locomotion, the two mesh densities and the drill.
enum Shape { CURL, SIT, KNEES, TRIP, SHOULDER, BACK, ELBOW, REACH }
const LABEL=["收膝侧卧","后坐倒下","屈膝前倾","踉跄扑地","侧身落肩","仰卧屈腿","伏地收臂","伸手撑地"]
const FORWARD=[.5,0.,1.,1.,.5,0.,1.,1.]
const Footing=preload("res://src/footing.gd")
const Injury=preload("res://src/injury.gd")

# Use displacement after traffic and wall correction, not the requested
# speed, aim or bullet direction. Cap the path once, before the fall.
static func runout(s,m,pose:Vector4)->Vector2:
	if m.vault or m.on_bed or m.dragged or pose.y>.23 or pose.x>.56:return Vector2.ZERO
	var delta:Vector2=m.at-m.prev
	var speed=delta.length()/s.STEP
	if speed<.65 or speed>7. or m.last_pace<.65:return Vector2.ZERO
	var axis=delta.normalized()
	var distance=minf(1.85,speed*lerpf(.205,.36,smoothstep(1.,4.6,speed)))
	distance*=1.-.47*pose.x
	if m.wound_zone==Injury.LEG:distance*=.76
	# Leave room for the upper body beyond the moving pelvis. Test the
	# whole segment, including thin obstacles missed by the walking grid.
	var reach=.82
	if not s.walls.clear_leg(s,m.at,m.at+axis*(distance+reach)):
		var available=.0
		var blocked=distance+reach
		for i in 6:
			var mid=.5*(available+blocked)
			if s.walls.clear_leg(s,m.at,m.at+axis*mid):available=mid
			else:blocked=mid
		distance=maxf(.0,available-reach)
	return axis*distance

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
	m.fall_origin=m.at
	m.fall_travel=Vector2.ZERO
	m.fall_stride=.0
	m.blackout_end=-1
	if m.down>0.:return
	var code=absi(index*37+u.id*19+maxi(0,m.hit_tick)*13+int(100.*m.nerve))
	var pose=m.action.pose(m,1.)
	m.fall_travel=runout(s,m,pose)
	var length=m.fall_travel.length()
	var stride=smoothstep(.16,1.29,length)
	# The swing leg finishes only the available fraction of one step.
	var span=Footing.stride_span(m.walking.y,pose.z)*Footing.WIDTH
	m.fall_stride=minf(PI*.95,TAU*length*.58/span)
	var prone=pose.y
	var bent=pose.x
	var side=1. if cos(m.step_cycle-1.38)>=0. else -1.
	if absf(m.walking.z)>.28:side=signf(m.walking.z)
	elif stride<.25:side=1. if code%2 else -1.
	var variant=code%6
	if prone>.23:variant=Shape.ELBOW
	elif stride>.20:
		var direction=m.fall_travel.rotated(-m.heading).normalized()
		if direction.x<-.45:variant=Shape.BACK
		elif absf(direction.y)>.78:
			variant=Shape.SHOULDER
			side=signf(direction.y)
		else:
			variant=Shape.TRIP if code%3 else Shape.REACH
			# The leading boot takes the last load. The other leg trails.
			side=-Footing.leading_side(m.step_cycle+m.fall_stride)
			if m.wound_zone==Injury.LEG:side=-m.wound_side
	elif bent>.48:variant=[Shape.CURL,Shape.KNEES,Shape.SHOULDER,Shape.REACH][code%4]
	elif m.cover:variant=[Shape.CURL,Shape.SIT,Shape.SHOULDER][code%3]
	if clip>=0:variant=clip
	var forward=Vector2.from_angle(m.heading)
	var sideway=Vector2(-forward.y,forward.x)*side
	if not s.valid(m.at+sideway*.78) or not s.sight.clear(m.at,m.at+sideway*.78):side=-side
	if clip<0 and prone<=.23 and stride<=.20:
		var edge=m.at+forward*(1.06 if FORWARD[variant]>.75 else -1.06)
		if not s.walls.clear_leg(s,m.at,edge):variant=Shape.CURL
	m.collapse=variant
	m.weight_side=side
	m.impact_pose=Vector4(bent,prone,stride,FORWARD[variant])

# Set the time to FIRST contact from the visible instant of the strike.
# Bullet flight and settling after contact are separate from that drop.
static func resolve_support(m):
	var stunned=not m.impact_fatal and m.fall_travel!=Vector2.ZERO and m.impact_pose.z>=.48
	stunned=stunned and m.hit_weight>=.8 and m.wound_zone in [Injury.TORSO,Injury.SHOULDER]
	if stunned:m.blackout_end=m.fall_start
	var drop=4.65 if limp(m) else (6.25 if m.collapse==Shape.REACH else 5.45)
	drop=lerpf(drop,3.7,clampf(m.impact_pose.x,.0,1.))
	drop=lerpf(drop,2.68,smoothstep(.12,.78,m.impact_pose.y))
	drop+=.32*(absi(m.identity+m.hit_tick)%2)
	m.fall_ticks=maxi(6,roundi((drop+m.hit_delay)/contact_phase(m)))
	if stunned:m.blackout_end+=m.fall_ticks+10+absi(m.identity*7+m.hit_tick)%15

static func limp(m)->bool:
	return m.impact_fatal or m.blackout_end>=0

static func running_fall(m)->float:
	if m.collapse!=Shape.TRIP and m.collapse!=Shape.REACH:return .0
	return m.impact_pose.z

# Others notice the buckle before contact. The time needed to clear a
# path or call a medic must not scale with the last roll of the shoulders.
static func support_lost(m,first_notice=false)->bool:
	var ticks=maxi(2,ceili(m.fall_ticks*contact_phase(m)*.51))
	if first_notice:ticks=ceili(ticks*.5)
	return roundi(m.down*m.fall_ticks)>=ticks

static func contact_phase(m)->float:
	# Same contact marker as fall_contacts in fall_motion.gdshaderinc.
	var contact=.69
	if m.collapse==Shape.SIT:contact=.51
	elif m.collapse==Shape.REACH and not limp(m):contact=.78
	if limp(m):contact=lerpf(contact,.575,running_fall(m))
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

# Integrate a decelerating slide by absolute phase. Most movement occurs
# before chest contact. A small remainder dissipates against the ground.
static func travel_fraction(m,phase:float)->float:
	var contact=contact_phase(m)
	var remaining=1.-minf(1.,phase/contact)
	var ground=smoothstep(contact-.08,contact+.17,phase)
	return .88*(1.-remaining*remaining)+.12*ground

static func carry(m):
	if m.fall_travel==Vector2.ZERO or m.old_pose.w>=1. or m.dragged or m.on_bed:return
	# The runner is already moving during bullet flight. Only the
	# buckle waits for the strike, otherwise the runner freezes first.
	m.at=m.fall_origin+m.fall_travel*travel_fraction(m,m.down)

static func strike_offset(m)->Vector3:
	# Match the half-tick delay of the interpolated supporting foot.
	# The physical hit is final. Only the visible streak follows its target.
	var phase=maxf(.0,m.hit_delay-.5)/m.fall_ticks
	var offset=m.fall_travel*travel_fraction(m,phase)
	return Vector3(offset.x,.0,offset.y)

static func last_step(m,previous:float)->float:
	if m.fall_stride<=.0 or previous>=1.:return .0
	var until=.235+minf(.1,m.hit_delay/m.fall_ticks)
	var a=clampf(previous/until,.0,1.)
	var b=clampf(m.down/until,.0,1.)
	return m.fall_stride*(b-a)*(2.-a-b)

# A drop carries a fixed location, not a live reference to a casualty.
# The original mark stays put if a medic subsequently moves the patient.
static func ground_contact(m,landing:Vector2)->Dictionary:
	if m.body!=null and not m.dragged and not m.on_bed:
		return {"mark":m.body.wound(),"angle":m.body.bearing(),"strength":1.-.67*m.impact_pose.y,
			"fatal":m.impact_fatal,"speed":m.impact_pose.z}
	var dir=1. if m.impact_pose.w>.75 else -1.
	var angle=m.heading+ground_pose(m,1.).z
	var offset=Vector2([.24,.36,-.42,.48][m.wound_zone]*dir,m.wound_side*[.14,.37,.18,.24][m.wound_zone])
	var strength=lerpf(1.-.39*m.impact_pose.x,.26,m.impact_pose.y)
	return {"mark":landing+offset.rotated(angle),"angle":angle,"strength":strength,"fatal":m.impact_fatal,"speed":m.impact_pose.z}

# Project the hip slide and the long axis of the resting body onto the
# snow. Keep the feet at the original position until the load transfers.
static func ground_pose(m,phase:float)->Vector3:
	if m.body!=null and not m.dragged and not m.on_bed:
		return Vector3(.0,.0,angle_difference(m.heading,m.body.bearing()))
	var roll=m.impact_pose.w==.5
	var forward=1. if m.impact_pose.w>.75 else -1.
	var travel=m.impact_pose.z
	var shoulder=m.collapse==Shape.SHOULDER
	var slide=travel*(.092 if m.collapse==Shape.TRIP else .061)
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
	# Bit 3 describes loss of support during the initial fall. Subsequent
	# care, waking or bleeding out must not replay the collapse.
	buf[w+56]=m.collapse+(8 if limp(m) else 0)
	buf[w+57]=255 if m.weight_side>0. else 0
	buf[w+58]=roundi(255.*lerpf(m.was_protect,m.protect,a))
	buf[w+59]=127+roundi(127.*lerpf(m.was_check,m.check_side,a))
