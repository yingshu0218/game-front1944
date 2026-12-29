extends RefCounted
const Relay=preload("res://src/squad_relay.gd")
const Response=preload("res://src/reaction_motion.gd")
## Everyone proposes motion before anyone is steered. Work with both sides of
## each pair, including pairs that straddle a cell boundary. Only near neighbours
## are retained for the short second pass. Units on a stretcher share its path.
const CELL=2.85
const NEAR=2.76
const MARCH_RADIUS=.83
const BOUND_RADIUS=1.03

# A continuous wall contracts to the reserved body radius on arrival.
# Tree / crater posts retain the same wider interval used in admit().
static func landing_radius(s,u,m,wall:bool)->float:
	if wall or not u.mission or not u.auto or u.link.gap<16.:return m.collision_radius()
	return BOUND_RADIUS if u.spread.deployed(s,u) else MARCH_RADIUS
const NEIGHBORS=[Vector2i(-1,-1),Vector2i(0,-1),Vector2i(1,-1),Vector2i(-1,0),Vector2i.ZERO,Vector2i(1,0),Vector2i(-1,1),Vector2i(0,1),Vector2i(1,1)]
var bins={}
var nearby=[]
var people=[]

# Soft clearance around wounded and fallen people while they remain in
# the field. A stationary body never closes a navigation cell.
# Register once before steering so squad order cannot affect a crossing.
var bodies={}
var diversions=0

func note_body(m):
	if m.on_bed or m.dragged or not Response.support_lost(m):return
	var sign0=m.weight_side
	var v=Vector2.from_angle(m.heading+sign0*(.64 if m.impact_pose.w==.5 else .18))
	var p=m.at+Vector2(.29*m.impact_pose.z,sign0*.12).rotated(m.heading)
	var half=v*(.61 if m.collapse==0 else .81)
	var cell=Vector2i((p/CELL).floor())
	if not bodies.has(cell):bodies[cell]=[]
	bodies[cell].append([p-half,p+half])

func step_aside(s,m,walk:Vector2,cell:Vector2i):
	var speed=walk.length()
	if speed<.068:return
	var front=walk/speed
	var right=front.orthogonal()
	var reach=minf(1.52,.52+speed*2.37)
	var sample=m.at+front*reach*.54
	var closest=INF
	var spot=Vector2.ZERO
	var lateral=.0
	for delta in NEIGHBORS:
		var group=bodies.get(cell+delta)
		if group==null:continue
		for line in group:
			var near=Geometry2D.get_closest_point_to_segment(sample,line[0],line[1])
			var offset:Vector2=near-m.at
			var gap=front.dot(offset)
			var dev=right.dot(offset)
			if gap<-.23 or gap>reach or absf(dev)>.82:continue
			var score=absf(gap)+absf(dev)*.7
			if score>=closest:continue
			closest=score
			spot=near
			lateral=dev
	if closest==INF or not s.sight.clear(m.at,spot):return
	var side=-signf(lateral) if absf(lateral)>.055 else 1.
	if m.step_around_until>=s.tick and m.step_around_point.distance_squared_to(spot)<2.2:
		side=m.step_around_side
	var free=right*side
	if not s.valid(m.at+free*.47):
		if absf(lateral)>.27 or not s.valid(m.at-free*.47):return
		free=-free
		side=-side
	m.step_around_until=s.tick+4
	m.step_around_point=spot
	m.step_around_side=side
	# Near an assigned place, let the normal contact solver own the final
	# steps. Otherwise a shoulder beside the destination causes a loop.
	var amount=(1.-smoothstep(.22,.82,absf(lateral)))*smoothstep(.43,2.24,m.arrival_gap)
	if m.seat>=0:amount*=smoothstep(5.76,11.,m.arrival_gap)
	if amount<.01:return
	m.avoidance+=(free*1.29-front*.32)*amount
	diversions+=1

func begin(s):
	bodies.clear()
	for record in s.resting:note_body(record.people[0])
	if s.injuries[0]+s.injuries[1]>0:
		for u in s.units:
			if u.aboard or u.hurt==0:continue
			for m in u.people:
				if m.wounded>0.:note_body(m)
	bins.clear()
	nearby.clear()
	people.clear()

func admit(s,u,m):
	if m.lost or m.on_bed or m.dragged:return
	var v:Vector2=m.at-m.prev
	m.movement.intended_step=v
	m.bias=Vector2.ZERO
	m.avoidance=Vector2.ZERO
	m.free_step=1. if v.length_squared()>.0004 else .18
	if m.farewell_until>s.tick or m.hand>0 or m.job!=0 or m.down>.04 or m.wounded>0. or u.waiting or u.dug or u.entrench>0. or m.yielding:
		m.free_step=0.
	if m.vault:m.free_step=.0
	if m.settled or m.brace>.3:m.free_step*=.22
	if m.avoiding() and m.motion.y>.25:m.free_step=0.
	if m.relay_role in [Relay.SUPPORT,Relay.WAIT,Relay.SETTLE] and m.relay_stop>0:m.free_step=0.
	if v.length_squared()>.64:m.free_step=0.
	m.gap=m.collision_radius()
	# Walking squads leave room for staggered starts. Keep the smaller
	# existing body radius for helpers, casualties and transfer jobs.
	if u.mission and u.auto and u.link.gap>=16. and m.job==0 and m.wounded<=0. and m.down<.1 and not m.yielding:
		m.gap=MARCH_RADIUS if m.motion.y<.46 else .94
		if m.settled and m.edge==0:m.free_step=.0
	# Leave a moving lane around planted actors. The solver must not
	# push an aimed soldier away from a usable firing position.
	if u.spread.deployed(s,u) and not m.job and not m.hand and not m.yielding and m.wounded<=0. and m.down<.1 and u.link.gap>=16.:
		m.gap=BOUND_RADIUS if m.seat>=0 else (1.23 if m.motion.y<.46 else 1.34)
		if m.settled or v.length_squared()<.0004:m.free_step=.0
	# Only contract the marching buffer on the final approach to a
	# reserved footprint. Preserve the full interval out in the field.
	if m.cover_radius>.0 and m.seat>=0 and not m.bypass and not m.vault:
		var distance=m.at.distance_to(s.behavior.spots[m.seat])
		var radius=maxf(m.cover_radius,m.collision_radius())
		m.gap=lerpf(radius,m.gap,smoothstep(.72,2.52,distance))
		if distance<s.behavior.Front.ARRIVAL and m.settled:m.free_step=.0
	var cell=Vector2i((m.at/CELL).floor())
	if m.free_step>.95 and not bodies.is_empty():step_aside(s,m,v,cell)
	for delta in NEIGHBORS:
		var list=bins.get(cell+delta)
		if list==null:continue
		for other in list:
			var diff:Vector2=m.at-other.at
			var d2=diff.length_squared()
			if d2>CELL*CELL or m.free_step+other.free_step<.01:continue
			if d2<NEAR*NEAR:
				nearby.append(m)
				nearby.append(other)
			# Closest approach along the two intended paths over the next third
			# of a second. At an exact tie each walker keeps to the same side.
			var velocity:Vector2=v-(other.at-other.prev)
			var r2=velocity.length_squared()
			if r2<.0016:continue
			var eta=-diff.dot(velocity)/r2
			if eta<0. or eta>3.6:continue
			var perp=velocity.orthogonal()/sqrt(r2)
			var lateral=diff.dot(perp)
			if absf(lateral)>1.11:continue
			var direction=signf(lateral) if absf(lateral)>.128 else 1.
			var steer=perp*direction
			var hurry=1.-smoothstep(.2,4.6,eta)
			var risk=(1.-smoothstep(.22,1.11,absf(lateral)))*(.46+.54*hurry)
			var response=steer*risk
			m.avoidance+=response
			other.avoidance-=response
	if not bins.has(cell):bins[cell]=[]
	bins[cell].append(m)
	people.append(m)

func shift(s,m,delta:Vector2):
	if delta.length_squared()<.000001:return
	var q=m.at+delta
	if s.valid(q):m.at=q
	elif s.valid(Vector2(q.x,m.at.y)):m.at.x=q.x
	elif s.valid(Vector2(m.at.x,q.y)):m.at.y=q.y

# A row of posted men can close a gap which looks clear around the
# nearest man alone. Find the two outside tangents of the blocked sector
# in the walker's frame. A change of neighbour cannot flip that frame.
static func outer_angle(cones:PackedVector2Array,side:float)->float:
	var angle=.0
	for pass0 in cones.size()+1:
		var last=angle
		for cone in cones:
			var offset=angle_difference(angle,cone.x)
			if absf(offset)>=cone.y:continue
			angle+=offset+side*(cone.y+.006)
			if absf(angle)>=PI:return INF
		if angle==last:return angle
	return INF

func skirt(s,m,other)->void:
	if m.free_step<.95 or m.settled or m.edge or m.bypass:return
	# A man catching up can meet the same row of planted bodies as
	# a runner going to a reserved slot. Give him a passing side too.
	if m.seat<0 and (m.movement.gait==m.movement.WALK or m.avoiding() or m.arrival_gap<2.25):return
	if not other.settled and other.wounded<=0. and other.motion.y<.45:return
	var walk=m.at-m.prev
	if walk.length_squared()<.0049 or walk.dot(other.at-m.prev)<=.0:return
	if m.at.distance_squared_to(other.at)>=(m.gap+other.gap)**2:return
	var memory=m.movement
	if memory.passing_tick==s.tick:return
	var cones=PackedVector2Array()
	# Only called on an actual collision. Look a few strides ahead for
	# stationary bodies. Moving pairs still use reciprocal avoidance.
	const HORIZON=2.7
	for peer in people:
		if peer==m or peer.free_step>.01:continue
		var gap=m.gap+peer.gap
		var delta=peer.at-m.prev
		if delta.length_squared()>(HORIZON+gap)**2 or delta.is_zero_approx():continue
		var d=delta.length()
		var half=asin(minf(1.,gap/d))
		if d*d>gap*gap+HORIZON**2:
			half=acos(clampf((d*d+HORIZON**2-gap*gap)/(2.*d*HORIZON),.0,1.))
		cones.append(Vector2(walk.angle_to(delta),half))
	var left=outer_angle(cones,-1.)
	var right=outer_angle(cones,1.)
	var prefer_left=absf(left)<absf(right)
	if s.tick-memory.passing_tick<=6:prefer_left=memory.passing_side<.0
	for angle in ([left,right] if prefer_left else [right,left]):
		if not is_finite(angle) or absf(angle)>2.4:continue
		var step=walk.rotated(angle)
		if not s.walls.clear_leg(s,m.prev,m.prev+step):continue
		memory.passing_tick=s.tick
		memory.passing_side=signf(angle)
		m.at=m.prev+step
		m.avoidance=step.normalized()*.25
		return

func solve(s):
	for k in range(0,nearby.size(),2):
		var a=nearby[k]
		var b=nearby[k+1]
		if b.free_step<.01:skirt(s,a,b)
		elif a.free_step<.01:skirt(s,b,a)
	for m in people:
		m.old_passing=m.passing
		m.was_lean=m.lean
		m.passing=move_toward(m.passing,0.,.195)
		m.lean=move_toward(m.lean,0.,.157)
		if m.free_step<.01:continue
		var request:Vector2=m.avoidance.limit_length()
		var right=Vector2.from_angle(m.heading).orthogonal()
		var side=right.dot(request)
		var walk:Vector2=m.at-m.prev
		if request.length_squared()>.007:
			m.passing=maxf(m.passing,minf(request.length()*1.64,m.old_passing+.36))
			m.lean=lerpf(m.was_lean,clampf(side*1.89,-1.,1.),.53)
		var tangent=request-walk.normalized()*maxf(0.,request.dot(walk.normalized()))
		var travel=tangent*minf(.224,walk.length()*.58)*m.free_step
		# A neighbour slightly left or right of the destination can
		# otherwise reverse anticipatory steering on every step. Actual
		# body separation is still solved below.
		if m.cover_radius>.0 and m.seat>=0 and not m.bypass:
			travel*=smoothstep(.16,1.96,m.at.distance_squared_to(s.behavior.spots[m.seat]))
		elif m.seat>=0 and not m.bypass and not m.avoiding() and m.edge==0 and s.tick-m.reversed_at<=5:
			travel*=smoothstep(.81,3.24,m.at.distance_squared_to(s.behavior.spots[m.seat]))
		shift(s,m,travel)
	# Relax remaining short distances symmetrically. Stop pairs exchanging
	# sides between consecutive ticks even if their proposed steps crossed.
	for iteration in 2:
		for k in range(0,nearby.size(),2):
			var a=nearby[k]
			var b=nearby[k+1]
			var delta:Vector2=a.at-b.at
			var clearance=a.gap+b.gap
			var r=delta.length_squared()
			if r>=clearance*clearance:continue
			var dist=sqrt(r)
			var n=delta/maxf(.0001,dist)
			var old:Vector2=a.prev-b.prev
			if old.dot(delta)<.0 and old.length_squared()>.21:
				n=old.normalized()
				dist=delta.dot(n)
			elif dist<.0001:n=Vector2.from_angle(a.gait+b.gait)
			var correction=n*minf(.49,(clearance-dist)*.974)/(a.free_step+b.free_step)
			a.bias+=correction*a.free_step
			b.bias-=correction*b.free_step
		for m in people:
			if m.bias==Vector2.ZERO:continue
			shift(s,m,m.bias.limit_length(.244 if iteration==0 else .128))
			if m.bias.length_squared()>.0025 and m.free_step>.5:
				m.passing=maxf(m.passing,minf(.85,m.old_passing+.26))
			m.bias=Vector2.ZERO
