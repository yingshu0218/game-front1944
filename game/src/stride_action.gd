extends RefCounted
## Feet use the route, the upper body follows the current focus. Only the
## fixed simulation tick may decide to change pace or pick a different spot.
const NONE=-1
const CROUCHED=1
const WALK=1
const CROSS=2
const GIVE=3
const PAUSE=4
const LOW=5
const NAMES=["","行进射击","侧移射击","后移射击","收步射击","低姿行进"]

static func reset(m,t):
	m.bypass=null
	m.on_route=false
	m.tracking_step=false
	m.coast_ticks=0
	m.beat_until=-1
	m.next_beat=t+9
	m.shift_goal=Vector2.INF
	m.shift_until=-1
	m.next_shift=t+12
	m.face_after=t+(9 if m.lift>.04 else 2)
	m.move_style=0

static func available(u,m,t:int):
	return u.kind!=2 and not u.aboard and not u.waiting and not u.dug and u.retreat<=0. and u.entrench<=0. and u.order not in ["撤回","重整"] and m.hand==0 and m.job==0 and not m.yielding and not m.helping and m.down<.01 and m.wounded<=0. and not m.lost and m.work_pose<.12 and m.brace<.1 and m.hesitate<=t and m.stagger_until<=t and t>=m.start_at

# Pick a short, unoccupied step when the front of an autonomous group is
# blocked. A new order, arriving at a reserved place, or caring takes priority.
static func adjust(s,u,m,q:Vector2,i:int) -> Vector2:
	m.on_route=false
	m.tracking_step=false
	m.move_style=0
	var t=s.tick
	if m.bypass or s.Default.guarding(u) or not available(u,m,t) or m.seat>=0 or m.preference==s.Pose.GROUND or m.motion.y>.22 or not m.detour.is_empty():
		m.shift_goal=Vector2.INF
		m.beat_until=-1
		return q
	var along=not u.path.is_empty() and not u.contact_hold and not u.arriving
	var blocked=u.auto and u.contact and (u.contact_hold or u.path.is_empty()) and u.gather<=t
	if not blocked or m.shift_until<=t or m.at.distance_squared_to(m.shift_goal)<.045:
		m.shift_goal=Vector2.INF
	if blocked and not m.shift_goal.is_finite() and m.aim_at.is_finite() and t>=m.next_shift and u.shift_after<=t and m.at.distance_squared_to(q)<3.2:
		var lateral=Vector2.from_angle(u.look).orthogonal()
		if (u.id+i+int(m.nerve*12.))%2:lateral=-lateral
		m.next_shift=t+56+(i*7+u.id)%43
		for side in [1.,-1.]:
			var p=m.at+lateral*side*(1.53+.21*(i%4))
			if u.mission and u.mission.direct and not u.mission.contains(p):continue
			if not s.valid(p) or not s.valid(m.at.lerp(p,.5)) or not s.sight.clear(m.at,p):continue
			if s.occupied.has(Vector2i((p/.97).round())) or p.distance_squared_to(u.pos)>69.:continue
			var open=true
			for peer in u.people:
				if peer==m:continue
				if peer.at.distance_squared_to(p)<1.36 or peer.shift_goal.distance_squared_to(p)<1.36:
					open=false
					break
			if not open:continue
			u.shift_after=t+8
			m.shift_goal=p
			m.shift_until=t+29+i%8
			break
	if m.shift_goal.is_finite():
		q=m.shift_goal
		along=true
	elif blocked and q.distance_squared_to(m.at)>.26:along=true
	if not along:return q
	m.on_route=t>=m.face_after and m.at.distance_squared_to(u.pos)<82. and u.gather<=t
	if not m.on_route or not m.aim_at.is_finite() or (m.mark==NONE and m.watching==NONE):return q
	m.tracking_step=true
	# A short change of rhythm in just one lane of the group. No global
	# stutter, no delay for a direct click or for someone catching up.
	var lag=m.at.distance_squared_to(q)
	if (not u.auto and u.order!="穿越街口") or blocked or lag>10. or u.gather>t:
		m.beat_until=-1
	elif m.next_beat<=t and u.beat_after<=t and m.lift>.89 and t-m.fired<=4 and lag<4.6:
		m.beat_until=t+5+(i+u.id)%3
		m.next_beat=t+28+(i*3+u.id)%24
		u.beat_after=t+7
	if t<m.beat_until:
		var left=m.beat_until-t
		if left>4:return m.at.move_toward(q,.136)
		if left==4:return m.at.move_toward(q,.056)
		return m.at
	return q

static func speed_limit(m,index:int,travel:Vector2) -> float:
	var dot=travel.normalized().dot(Vector2.from_angle(m.heading))
	var drive=clampf(dot,.0,1.)
	return lerpf(1.88,2.86,drive)+.095*(index%4)

# Read actual post-collision motion, not the order or the camera framerate.
static func sample(u,m,pace:float,travel:Vector2,t:int):
	if not m.tracking_step or m.lift<.34:return
	if pace<.26:
		if m.beat_until>t:m.move_style=PAUSE
		return
	var axis=Vector2.from_angle(m.heading).dot(travel.normalized())
	if axis<-.58:m.move_style=GIVE
	elif axis<.64:m.move_style=CROSS
	elif u.stance==CROUCHED or m.motion.z>.48:m.move_style=LOW
	else:m.move_style=WALK
