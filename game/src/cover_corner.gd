extends RefCounted
## A corner has a sheltered foot position and a short, walkable sidestep.
## Both use the map's actual building and navigation geometry. No per-map tags.
enum { FREE, TUCKED, OUT, LOOK, BACK }
const LABEL=["","贴墙隐蔽","墙角探身","探身观察","收身隐蔽"]
const EYE_SHIFT=.31
# Both feet stop inside the facade. The animated shoulder, sight and
# muzzle move past the edge together; the support foot stays tucked.
const INSET=1.23
const TOE=.064
const PEEK_TOLERANCE=.092
var exits={}
var near_exits={}
var conflicts=[]
var reserved={}
var looks=0
var returns=0
var signals=0

func add_edges(s,b,rect:Rect2,unique):
	var yaw=s.sight.angle(rect)
	for sx in [-1.,1.]:
		for sy in [-1.,1.]:
			var edge=rect.get_center()+(Vector2(sx,sy)*rect.size*.5).rotated(yaw)
			for face in [Vector2(sx,0.),Vector2(0.,sy)]:
				var wall=face.rotated(yaw)
				var slide=(Vector2(sx,sy)-face).rotated(yaw)
				for offset in [1.25,1.65,2.05,2.45]:
					var root=edge+wall*offset-slide*INSET
					var tip=edge+wall*offset-slide*TOE
					if not s.valid(root) or not s.valid(tip) or not s.valid(root.lerp(tip,.5)):continue
					if not s.walls.room_for_feet(tip) or not s.walls.room_for_feet(root.lerp(tip,.5)):continue
					if not s.sight.clear(root,tip+slide*EYE_SHIFT):continue
					var index=b.spots.size()
					b.add(s,root,"建筑墙角",unique,wall,rect,true)
					if b.spots.size()>index:exits[index]=tip
					break

# A reservation also covers the short travel segment. Neighbours can share
# an obstruction but cannot stand inside someone else's animation.
func index_slots(b):
	# The end of a wall, not the centre of the current destination, is
	# where a passing soldier can lose the building's protection.
	near_exits.clear()
	for i in exits:
		var cell=Vector2i((exits[i]/b.BIN).floor())
		for x in range(-1,2):
			for y in range(-1,2):
				var key=cell+Vector2i(x,y)
				if not near_exits.has(key):near_exits[key]=[]
				near_exits[key].append(i)
	conflicts.resize(b.spots.size())
	for i in b.spots.size():conflicts[i]=PackedInt32Array()
	for i in b.spots.size():
		var p=b.spots[i]
		var q=exits.get(i,p)
		var cell=Vector2i((p/b.BIN).floor())
		for dx in range(-1,2):
			for dy in range(-1,2):
				var slots=b.bins.get(cell+Vector2i(dx,dy))
				if slots==null:continue
				for j in slots:
					if j>=i:continue
					var a=b.spots[j]
					if a.distance_squared_to(p)>56.25:continue
					var z=exits.get(j,a)
					# On one continuous face, the two actual footprints decide
					# clearance. Keep the full peek lane clear at corners.
					if b.windows.has(i) and b.windows.has(j) and b.windows[i].front==b.windows[j].front:continue
					var same_tree=b.source[i]=="树旁" and b.source[j]=="树旁" and b.bounds.has(i) and b.bounds[i]==b.bounds.get(j)
					if same_tree or segment_gap(p,q,a,z)<3.29:
						conflicts[i].append(j)
						conflicts[j].append(i)

static func segment_gap(p,q,a,z):
	if p==q and a==z:return p.distance_squared_to(a)
	if p==q:return p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,a,z))
	if a==z:return a.distance_squared_to(Geometry2D.get_closest_point_to_segment(a,p,q))
	var pair=Geometry2D.get_closest_points_between_segments(p,q,a,z)
	return pair[0].distance_squared_to(pair[1])

func reserve(i,delta):
	if i<0 or i>=conflicts.size():return
	for j in conflicts[i]:
		var n=reserved.get(j,0)+delta
		if n>0:reserved[j]=n
		else:reserved.erase(j)

static func clear(m):
	m.edge=FREE
	m.edge_axis=Vector2.ZERO
	m.edge_tick=0
	m.edge_deadline=0
	m.edge_view=Vector2.ZERO

# The current threat still drives shelter selection and reactions every
# tick. Only the idle body turn waits for a consistent new direction.
static func rest_direction(s,u,m)->float:
	var toward=s.behavior.cover_focus(s,u,m)
	var bearing=m.at.angle_to_point(toward) if toward.is_finite() else (-s.behavior.normals[m.seat]).angle()
	if not u.auto:return bearing
	if m.rest_tick!=s.tick-1 or m.rest_slot!=m.seat:
		m.rest_slot=m.seat
		m.rest_view=bearing
		m.pending_view=bearing
		m.pending_since=s.tick
	m.rest_tick=s.tick
	# A report behind a solid lip should not drag a planted knee from
	# one bearing to the next. Resume orienting on the first look up.
	if m.barrier and not m.expose_at and m.rise<=EYE_LINE and m.rival<0:
		m.rest_view=m.heading
		m.pending_view=m.heading
		m.pending_since=s.tick
		return m.heading
	if absf(angle_difference(m.rest_view,bearing))<.087:
		m.pending_view=m.rest_view
		m.pending_since=s.tick
	elif absf(angle_difference(m.pending_view,bearing))>.075:
		m.pending_view=bearing
		m.pending_since=s.tick
	elif s.tick-m.pending_since>=3:
		m.rest_view=bearing
	return m.rest_view

# At head height this cover masks the same arc in both directions.
# A man can still see behind the wall or beyond its exposed end.
const EYE_LINE=.53
const GUN_LINE=.74

static func blind_post(m)->int:
	if (m.barrier and m.rise<=EYE_LINE) or (m.edge==TUCKED and m.settled):return m.seat
	return -1

static func can_show(m):
	if m.parapet.sliding or (m.barrier and m.rise<GUN_LINE):return false
	return m.edge==FREE or (m.edge==LOOK and absf(m.peek)>.74)

# A shared focus is just a hint. The actual sight check still occurs at
# every action, after footsteps and crowd movement have been resolved.
func usable(s,b,i,direction:Vector2):
	if b.normals[i].dot(direction)>-.32:return false
	var root=b.spots[i]
	var exit=exits[i]
	var outside=exit+root.direction_to(exit)*(EYE_SHIFT*.90-PEEK_TOLERANCE)
	return not s.sight.clear(root,root+direction*9.) and s.sight.clear(outside,outside+direction*6.)

# The weapon clock only controls when another shot can occur. Exposure
# lasts across shots, ending on local pressure, a refill or a change of task.
static func on_watch(s,u,m)->bool:
	if m.rival_pos.is_finite() or m.mind.aware(m,s.tick) or m.shoulder_until>s.tick or (m.fired>=0 and s.tick-m.fired<=15):return true
	if u.contact and m.decision.squad==u.id and m.decision.heard<=s.tick and m.decision.order in [s.Orders.CONTACT,s.Orders.COVER]:return true
	if not m.settled:return false
	# A guard need not wait for the first shot to look over the parapet.
	# Survey reports nearby movement, not a target lock. Beyond its local
	# radius, take turns checking the approach even during a quiet spell.
	# Contact still tests the actual exposed position, sightline and muzzle.
	var solo=s.Tactics.lone_watch(s,u,m)
	if solo or (s.Default.guarding(u) and u.mission.contains(m.at)):
		if solo and m.sense.focus(s.tick).is_finite():return true
		if m.rival>=0 and m.rival_pos.is_finite():return true
		var period=53+(m.identity*7)%17
		var phase=(s.tick+m.identity*19+int(m.stamina*9.))%period
		if phase<26:return true
	if m.hide_until<0:return false
	# A solo actor has no teammate to renew the group alert. Allow one
	# check after the lull, including both walks around a corner.
	return s.tick<m.hide_until+(38 if m.edge!=FREE else 14)

static func withdrawing(s,m)->bool:
	return m.pressure.pinned or m.hide_until>s.tick or m.refill_left>0 or m.evade!=s.Reflex.CLEAR or m.hesitate>s.tick or m.stagger_until>s.tick or m.brace>.1

# A provisional relay can be cancelled before the first step. Keep a
# planted pose while waiting. Contact still prohibits firing in WAIT.
static func waiting_aim(s,m)->bool:
	var waiting=m.relay_role==s.Relay.WAIT or (m.relay_role==s.Relay.TRAVEL and s.tick<m.relay_depart)
	return waiting and s.tick<m.shoulder_until and not withdrawing(s,m)

static func leaving(s,m)->bool:
	return m.relay_role in [s.Relay.WAIT,s.Relay.TRAVEL] and not waiting_aim(s,m)

func pose(s,u,m,index,q:Vector2)->Vector2:
	m.was_peek=m.peek
	var target=.0
	var t=s.tick
	var allowed=m.seat>=0 and m.settled and exits.has(m.seat) and u.kind==0 and u.auto and not u.waiting and u.retreat<=0. and m.job==0 and not m.yielding and m.farewell_until<=t and not leaving(s,m) and m.preference!=s.Pose.GROUND
	if not allowed:
		clear(m)
	else:
		var rest=s.behavior.spots[m.seat]
		var tip=exits[m.seat]
		var interrupted=withdrawing(s,m) or m.mind.resting(s,u,m)
		if m.edge==FREE:
			m.edge_axis=rest.direction_to(tip)
			m.edge_view=-s.behavior.normals[m.seat]
			m.edge=TUCKED
			m.edge_tick=t+3+(u.id+index)%5
		if interrupted and m.edge in [OUT,LOOK]:
			m.edge=BACK
			m.edge_deadline=t+24
		var checking=m.turn.post==m.seat
		var braced=not checking or (m.at.distance_squared_to(rest)<.10 and Vector2.from_angle(m.heading).dot(m.edge_view)>.86)
		if m.edge==TUCKED and not interrupted and braced and t>=m.edge_tick and (checking or on_watch(s,u,m)):
			m.edge=OUT
			m.edge_deadline=t+23
			m.detour.clear()
		if m.edge==OUT:
			if m.at.distance_squared_to(tip)<PEEK_TOLERANCE*PEEK_TOLERANCE:
				m.edge=LOOK
				m.edge_tick=t
				if checking:m.turn.exposed=t
				m.edge_deadline=t+23+(u.id+index*3)%8
				m.next_scan=mini(m.next_scan,t+2)
				m.seat_until=maxi(m.seat_until,m.edge_deadline+16)
				looks+=1
			elif t>m.edge_deadline:
				m.edge=BACK
				m.edge_deadline=t+24
		if m.edge==LOOK:
			if m.aim_at.is_finite() or t<m.shoulder_until:
				m.edge_deadline=maxi(m.edge_deadline,t+12)
				m.seat_until=maxi(m.seat_until,m.edge_deadline+10)
			if t>=m.edge_deadline or m.at.distance_squared_to(tip)>.035:
				m.edge=BACK
				m.edge_deadline=t+24
		if m.edge==BACK:
			if m.at.distance_squared_to(rest)<.033:
				m.edge=TUCKED
				m.edge_tick=t+6+(index+u.id)%7
				returns+=1
			elif t>m.edge_deadline:
				s.behavior.release(m)
				m.recheck=t+9
				m.peek=move_toward(m.peek,.0,.32)
				return m.at
		# A short step along an already tested edge must not be
		# diverted to the next two-metre navigation cell.
		if not m.avoiding():
			q=tip if m.edge in [OUT,LOOK] else rest
			if s.sight.clear(m.at,q):m.detour.clear()
		if m.edge==LOOK or (m.edge==OUT and m.at.distance_squared_to(tip)<.7):
			# Use the side of the corner. Turning the head must not swap
			# shoulders or make the actor disappear behind the same wall.
			target=m.edge_view.cross(m.edge_axis)*.94
	m.peek=move_toward(m.peek,target,.26 if target!=.0 else .35)
	return q

# The movement solver may nudge a shooter to make room for a passer.
# Never let this carry a planted hip around the corner or through stone.
func limit_lean(s,m):
	if m.edge==FREE or not m.settled or not exits.has(m.seat) or m.avoiding() or m.job or m.vault:return
	var tip=exits[m.seat]
	var over=(m.at-tip).dot(m.edge_axis)
	if over<=.0 or over>.54:return
	var p=m.at-m.edge_axis*over
	if s.valid(p) and s.sight.clear(m.at,p):m.at=p

# The camera reads this interpolated lean, while contact tests use the same
# offset at the current tick. Never move an origin through a wall.
static func origin(s,m)->Vector2:
	if (m.edge!=LOOK and m.barrier!=2) or absf(m.peek)<.02:return m.at
	var eye=m.at+Vector2(-sin(m.heading),cos(m.heading))*m.peek*EYE_SHIFT
	return eye if s.sight.clear(m.at,eye) else m.at

# Low obstacles use the existing kneeling and standing skeletons. A tree
# uses a shoulder shift instead of a vertical rise. Keep each actor's
# timing tied to its own exposure and recovery.
static func low_pose(s,u,m,_index):
	m.was_rise=m.rise
	var b=s.behavior
	var t=s.tick
	if m.parapet.sliding:
		if m.settled or m.avoiding() or m.preference!=s.Pose.FREE or not m.parapet.along_face(s,m) or not b.screens(m.seat,m.at,m.shelter_focus):
			m.parapet.sliding=false
			m.parapet.sidestep=false
			m.rest_until=t+2
		else:
			m.expose_at=0
			m.rise=move_toward(m.rise,.0,.32)
			return
	if not m.settled or not b.low_cover(m.seat) or u.kind!=0 or not u.auto or m.job or m.yielding or m.preference!=s.Pose.FREE:
		m.barrier=0
		m.parapet.end_check()
		m.parapet.alternate_until=-1
		m.rise=move_toward(m.rise,.0,.25)
		return
	if not m.barrier:
		m.barrier=2 if b.source[m.seat]=="树旁" else 1
		m.rest_until=t+2+(m.identity+int(m.stamina*17.))%5
		m.expose_at=0
	var alert=on_watch(s,u,m) or m.aim_at.is_finite() or m.notice_until>t or m.parapet.probing or m.mind.exchange.shielding(s,u,m)
	if withdrawing(s,m) or m.mind.resting(s,u,m) or leaving(s,m) or not alert:
		# Shared reports do not move every head on the same frame.
		# Each soldier looks up in his own time. A close personal
		# contact still takes priority over waiting for the group.
		var urgent=m.rival_pos.is_finite() and m.at.distance_squared_to(m.rival_pos)<s.Contact.CLOSE*s.Contact.CLOSE
		var lag=0 if urgent else (m.identity*5+int(m.stamina*31.)+m.seat*3)%8
		m.rest_until=maxi(t+1+lag,m.rest_until)
		m.parapet.alternate_until=-1
		m.expose_at=0
	elif not m.mind.exchange.shielding(s,u,m) and not m.parapet.observe(s,m):
		m.expose_at=0
	elif t>=m.rest_until and m.expose_at==0 and m.parapet.begin_check(s,u,m):
		m.parapet.alternate_until=-1
		m.expose_at=t
		m.next_scan=mini(m.next_scan,t+3)
	var target=m.parapet.exposure(s,u,m)
	# Tuck quickly on a second impact. Ease back into the sight picture
	# after a sustained burst without replaying the flinch on every hit.
	var pace=.205*m.stamina if m.expose_at>0 else .29
	if m.pressure.swept(s,m):
		pace=.42
	elif m.expose_at>0 and m.pressure.struck_seat==m.seat and m.pressure.run>=2 and t-m.pressure.struck<=38:
		pace*=.68+.32*smoothstep(.15,.85,m.rise)
	m.rise=move_toward(m.rise,target,pace)
	if m.barrier==2:
		var sign0=m.parapet.shoulder(s,u,m)
		m.peek=lerpf(m.was_peek,.79*sign0*m.rise,.54)

static func screened(s,m,from:Vector2):
	# A caregiver kneeling at a casualty has no assigned firing slot.
	# Check the actual line from each shooter to the exposed torso.
	if m.job and (m.hand==3 or (m.hand==1 and m.work_pose>.5)):
		var h=1.04 if m.hand==3 else .85
		if s.Relief.Evac.protection(s,m.at,from,h)==s.Relief.Evac.SOLID:return true
	if m.edge==TUCKED and m.settled and m.seat>=0:
		return s.behavior.screens(m.seat,m.at,from)
	if not m.barrier or m.rise>EYE_LINE or m.seat<0:return false
	if not m.settled:
		return m.parapet.tucked(s,m,from)
	if s.behavior.pits.has(m.seat):return s.behavior.faces(m,from)
	return s.behavior.bounds[m.seat].intersects_segment(Vector3(m.at.x,0.,m.at.y),Vector3(from.x,0.,from.y))!=null
