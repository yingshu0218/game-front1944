extends RefCounted
## One sample at loss of balance. No global clock, camera or random draws.
## The same intent is read by locomotion, the two mesh densities and the drill.
enum Shape { CURL, SIT, KNEES, TRIP, SHOULDER, BACK, ELBOW, REACH }
const LABEL=["收膝侧卧","后坐倒下","屈膝前倾","踉跄扑地","侧身落肩","仰卧屈腿","伏地收臂","伸手撑地"]
const FORWARD=[.5,0.,1.,1.,.5,0.,1.,1.]

static func begin(s,u,m,index:int,clip:int=-1):
	var code=absi(index*37+u.id*19+maxi(0,m.hit_tick)*13+int(100.*m.nerve))
	var stride=clampf(maxf(m.walking.y,m.speed*.207),.0,1.)
	var prone=m.motion.y
	var bent=m.motion.x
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
	m.fall_ticks=(5 if prone>.56 else (7 if bent>.48 else 9))+int(variant in [Shape.SIT,Shape.KNEES,Shape.REACH])
	m.angular_rate=0.
	# Keep a resting body in a single orientation when care turns into loss.
	m.rise_tick=-1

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
	buf[w+56]=m.collapse
	buf[w+57]=255 if m.weight_side>0. else 0
	buf[w+58]=roundi(255.*lerpf(m.was_protect,m.protect,a))
	buf[w+59]=127+roundi(127.*lerpf(m.was_check,m.check_side,a))
