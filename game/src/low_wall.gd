extends RefCounted
## Wall tops come from the same map geometry as the scenery. A traversal
## belongs to one actor and one actual crossing, never to a scene marker.
const Caps=preload("res://src/wall_caps.gd")
const Road=preload("res://src/roadside.gd")
const CELL=8.
const DURATION=13
const RADIUS=.265
const END_MARGIN=.16
# Extra distance along the walk, in map units. The normal short roadside
# section can be passed at either end within this allowance.
const WALK_EXTRA=6.5
const LONG_WAY=1
const UNDER_FIRE=2
class Wall:
	var at:Vector2
	var normal:Vector2
	var along:Vector2
	var half:float
	var width:float
	var climbable:bool
	# Only the rendered top course narrows and leans. Gameplay uses width.
	var base=.0
	var cap_inset=.0
	var cap_shift=.0
	var top:Array
	func height(q:Vector2):
		return top[clampi(floori((q-at).dot(along)+half),0,top.size()-1)]

class Bypass:
	var wall:Wall
	var axis:Vector2
	var first:Vector2
	var last:Vector2
	var across=false
	var length=.0
	var exposure=.0
	var until=0
	var touched=0
	var best_gap=INF
	var stalled=0
	func point()->Vector2:
		return last if across else first

class Crossing:
	var reason:int
	var start:Vector2
	var end:Vector2
	var center:Vector2
	var axis:Vector2
	var top:float
	var since:int
	var until:int

var nearby={}
var by_slot={}
var lanes=[]
var began=0
var landed=0
var interrupted=0
var walked=0
var passed=0

func add(p:Vector2,size:Vector2,width:float,tops:Array,climbable=true):
	var wall=Wall.new()
	wall.at=p
	wall.normal=Vector2.RIGHT if size.x<size.y else Vector2.DOWN
	wall.along=Vector2(wall.normal.y,wall.normal.x)
	wall.half=maxf(size.x,size.y)*.5
	wall.width=width
	wall.top=tops
	# The grid can miss a narrow obstacle between cell centres. All
	# footprints block feet and allow end runs, even without a vault lane.
	wall.climbable=climbable
	var r=Rect2(p-size*.5,size).grow(2.)
	var a=Vector2i((r.position/CELL).floor())
	var b=Vector2i((r.end/CELL).floor())
	for x in range(a.x,b.x+1):
		for y in range(a.y,b.y+1):
			var key=Vector2i(x,y)
			if not nearby.has(key):nearby[key]=[]
			nearby[key].append(wall)
	return wall

func index_scene(s):
	var centers={}
	for site in s.roadside:
		var p=Vector2(site.x,site.y)
		# The solid timber piles have a usable top, but no crossing lane.
		var span=Road.SPANS[site.z]
		var width=minf(span.x,span.y)*.5
		if site.z<4:width=.53 if site.z==0 else .436
		centers[p]=add(p,span,width,[Road.HEIGHTS[site.z]],site.z in [0,4])
		centers[p].base=s.elevation(p)
	for item in s.land.shelter:
		var p=Vector2(item[0],item[1])
		var top=Caps.TOP.get(Vector2i(p))
		if top and minf(item[2],item[3])<1.:centers[p]=add(p,Vector2(item[2],item[3]),.34,top)
	return centers

func bind_slots(s,centers):
	# Mesh bounds and the navigation rectangle can round the same edge
	# differently. Keep fractional trench centres on both sides of the lookup.
	var indexed={}
	for at in centers:indexed[Vector2i((at*1000.).round())]=centers[at]
	for i in s.behavior.bounds:
		var c=s.behavior.bounds[i].get_center()
		var key=Vector2i((Vector2(c.x,c.z)*1000.).round())
		if indexed.has(key):by_slot[i]=indexed[key]

func room_for_feet(p:Vector2,radius:float=RADIUS)->bool:
	var local=nearby.get(Vector2i((p/CELL).floor()))
	if local!=null:
		for w in local:
			var d=p-w.at
			if absf(d.dot(w.normal))<w.width+radius+.025 and absf(d.dot(w.along))<w.half+END_MARGIN+radius-RADIUS+.025:return false
	return true

# Evaluate the projection against the actual finite wall, including
# the stepped heights. A side view or a gap beyond its end has no rest.
func support(m)->float:
	if m.barrier!=1 or not m.settled or m.rise<.64:return .0
	var wall=by_slot.get(m.seat)
	if wall==null:return .0
	var outward=m.at-wall.at
	var fwd=Vector2.from_angle(m.heading)
	var facing=-slope(fwd,wall.normal,outward)
	if facing<.59:return .0
	var reach=(absf(outward.dot(wall.normal))-wall.width)/facing
	if reach<.28 or reach>1.34:return .0
	var contact=m.at+fwd*(reach+.1)
	if absf((contact-wall.at).dot(wall.along))>wall.half-.05:return .0
	return wall.base+wall.height(contact)

# The front hand must have reached a real cap on this foot plant.
# Check the ray again at release, independent of the previous pose.
func steadiness(m)->float:
	if m.action.mode!=m.action.MANTLE or m.action.fixed_seat!=m.seat:return .0
	if m.stride>.14 or m.at.distance_squared_to(m.prev)>.002 or m.lift<.95:return .0
	if not m.aim_at.is_finite() or absf(angle_difference(m.heading,m.at.angle_to_point(m.aim_at)))>.16:return .0
	if support(m)<=.0:return .0
	return smoothstep(.34,.97,m.action.low.x)*smoothstep(.74,.99,m.rise)

static func slope(f:Vector2,n:Vector2,d:Vector2)->float:
	return f.dot(n)*signf(d.dot(n))

# Navigation cells may run along the centre of a wall. Only the
# parallel leg can be taken from either side, never a turn through it.
func alongside(point:Vector2,ahead:Vector2)->bool:
	var local=nearby.get(Vector2i((point/CELL).floor()))
	if local==null:return false
	for w in local:
		var rel=point-w.at
		if absf(rel.dot(w.along))>w.half or absf(rel.dot(w.normal))>w.width+RADIUS:continue
		if is_zero_approx((ahead-point).dot(w.normal)):return true
	return false

# The navigation grid is coarser than a stone wall. Check both bends and
# the lane between them, including physical clearance at the ends.
func clear_leg(s,a:Vector2,b:Vector2)->bool:
	if not s.sight.clear(a,b):return false
	var samples=maxi(1,ceili(a.distance_to(b)/.36))
	for i in range(1,samples+1):
		var p=a.lerp(b,float(i)/samples)
		if not s.valid(p) or not room_for_feet(p):return false
	return true

# A report of contact by itself does not mean the ends are under fire.
# Use the observed origin of a recent incoming round, never hidden enemies.
static func exposure(s,a:Vector2,b:Vector2,source:Vector2)->float:
	if not source.is_finite():return .0
	var length=a.distance_to(b)
	var count=clampi(ceili(length),1,8)
	var distance=.0
	for i in count:
		var p=a.lerp(b,(i+.5)/count)
		if s.Relief.Evac.protection(s,p,source,.96)!=s.Relief.Evac.SOLID:distance+=length/count
	return distance

# The grid only knows about scenery. A wounded man or a posted gun at the
# bend also occupies space in the separation pass after each walking step.
func blockers(s,m,edge:Vector2)->Array:
	var result=[]
	if m==null:return result
	for u in s.units:
		if u.aboard:continue
		for peer in u.people:
			if peer==m or peer.lost or peer.on_bed or peer.dragged:continue
			if not (peer.settled or peer.wounded>0. or peer.hand or peer.job or peer.free_step==.0):continue
			if peer.at.distance_squared_to(edge)>36.:continue
			var gap=maxf(m.gap,m.collision_radius())+maxf(peer.gap,peer.collision_radius())+.13
			result.append(Vector3(peer.at.x,peer.at.y,gap))
	return result

static func lane_free(a:Vector2,b:Vector2,occupied:Array)->bool:
	for body in occupied:
		var center=Vector2(body.x,body.y)
		var near=Geometry2D.get_closest_point_to_segment(center,a,b)
		# A casualty may have fallen beside the runner. Allow him to
		# separate, but never plan a cut through the occupied patch.
		if near.distance_squared_to(center)+.001<minf(body.z*body.z,a.distance_squared_to(center)) or b.distance_squared_to(center)<body.z*body.z:return false
	return true

func around(s,w,axis,side,at,goal,source,m=null):
	var edge=w.at+w.along*side*w.half
	var offset=maxf(1.16,w.width+RADIUS+.28)
	var occupied=blockers(s,m,edge)
	# A grid cell may extend past the rendered cap. Try a wider bend
	# before deciding that this end is blocked.
	for margin in [.56,1.12,1.72,2.28,2.96,3.64]:
		if margin>2.28 and occupied.is_empty():break
		var corner=edge+w.along*side*margin
		var first=corner-axis*offset
		var last=corner+axis*offset
		if not occupied.is_empty():
			var width=offset
			for body in occupied:
				var relative=Vector2(body.x,body.y)-corner
				if absf(relative.dot(w.along))<body.z:width=maxf(width,body.z+absf(relative.dot(axis)))
			if width>offset+2.8:continue
			first=corner-axis*width
			if not lane_free(at,first,occupied):
				first-=axis*1.18
				if not lane_free(at,first,occupied):continue
			if not lane_free(first,last,occupied):continue
		if not clear_leg(s,at,first) or not clear_leg(s,first,last):continue
		if not clear_leg(s,last,last.move_toward(goal,1.25)):continue
		var route=Bypass.new()
		route.wall=w
		route.axis=axis
		route.first=first
		route.last=last
		route.length=at.distance_to(first)+first.distance_to(last)+last.distance_to(goal)
		route.exposure=exposure(s,at,first,source)+exposure(s,first,last,source)+exposure(s,last,goal,source)
		return route
	return null

func follow_end(s,m,goal:Vector2)->bool:
	var r=m.bypass
	if r==null:return false
	var w=r.wall
	if s.tick-r.touched>2 or s.tick>r.until or (goal-w.at).dot(r.axis)<.42:
		m.bypass=null
		return false
	r.touched=s.tick
	# Check the next leg before moving, including casualties that appeared
	# after the route was picked. Wait for neither a collision nor a timeout.
	var next=r.point()
	if m.at.distance_squared_to(next)<12.25 and not lane_free(m.at,next,blockers(s,m,next)):
		m.bypass=null
		m.detour.clear()
		return false
	# Crowd avoidance can put a walker just past the bend. Do not
	# make him double back to touch a point already behind his feet.
	if not r.across:
		var side=w.along*signf((r.first-w.at).dot(w.along))
		if m.at.distance_squared_to(r.first)<.075 or ((m.at-w.at).dot(side)>w.half+END_MARGIN+.12 and clear_leg(s,m.at,r.last) and lane_free(m.at,r.last,blockers(s,m,m.at))):
			r.across=true
			r.best_gap=INF
	if r.across and (m.at-w.at).dot(r.axis)>w.width+RADIUS+.19:
		m.bypass=null
		m.detour.clear()
		passed+=1
		return false
	var gap=m.at.distance_to(r.point())
	if gap<r.best_gap-.10:
		r.best_gap=gap
		r.stalled=s.tick+8
	elif s.tick>=r.stalled:
		# A new casualty can close a once clear bend during the run.
		m.bypass=null
		m.detour.clear()
		return false
	return true

func landing_free(s,u,m,contact,exit)->bool:
	if not s.valid(exit) or not room_for_feet(exit) or not s.sight.clear(m.at,exit):return false
	if u.contact_hold and (exit-u.pos).dot(u.line_dir)>3.5:return false
	if m.rival_pos.is_finite() and exit.distance_squared_to(m.rival_pos)<minf(m.at.distance_squared_to(m.rival_pos),pow(s.Coordination.ENTRY_BUFFER if u.link.breach else s.Coordination.BUFFER,2.)):return false
	for lane in lanes:
		if contact.distance_squared_to(lane.center)<3.61:return false
	for other in s.units:
		if other.pos.distance_squared_to(exit)>484.:continue
		for peer in other.people:
			if peer!=m and not peer.lost and peer.at.distance_squared_to(exit)<1.85:return false
	return true

func try_cross(s,u,m,q:Vector2)->bool:
	if not u.mission or not u.auto or u.kind!=0 or u.waiting or u.retreat>0. or u.dug or m.avoiding() or m.evade or m.job or m.hand or m.helping or m.yielding or m.hesitate>s.tick or m.stagger_until>s.tick or m.edge or m.relay_role==s.Relay.WAIT:
		m.bypass=null
		return false
	if follow_end(s,m,q):return false
	var local=nearby.get(Vector2i((m.at/CELL).floor()))
	if local==null or m.at.distance_squared_to(q)<1.44:return false
	for w in local:
		var rel=m.at-w.at
		var d=rel.dot(w.normal)
		if absf(d)>1.85 or absf(d)<.34:continue
		var axis=-w.normal*signf(d)
		var depth=(q-w.at).dot(axis)
		if depth<.52:continue
		var hit=m.at.lerp(q,absf(d)/(absf(d)+depth))
		if absf((hit-w.at).dot(w.along))>w.half+END_MARGIN:continue
		var contact=m.at+axis*absf(d)
		var exit=contact+axis*(w.width+.81)
		var h=w.height(contact)
		var can_vault=w.climbable and m.vault_next<=s.tick and m.motion.y<=.13 and m.preference!=s.Pose.GROUND and m.relay_role!=s.Relay.SUPPORT
		can_vault=can_vault and absf(d)<=1.63 and absf(rel.dot(w.along))<=w.half-.43 and h<=1.42 and m.at.direction_to(q).dot(axis)>=.64
		var source=m.notice_origin if m.notice_until>s.tick else Vector2.INF
		var direct=m.at.distance_to(q)
		var best=null
		var risk=INF
		var reason=LONG_WAY
		# A vault itself exposes the climber above the cap. Compare that
		# cost and the landing with the full walk, not just one end.
		var over=2.6+exposure(s,exit,q,source)
		for side in [-1.,1.]:
			var r=around(s,w,axis,side,m.at,q,source,m)
			if r==null:continue
			var value=r.length+r.exposure*1.6
			var safe=r.length-direct<=WALK_EXTRA and r.exposure<=over+.75
			if r.length-direct<=WALK_EXTRA and reason==LONG_WAY:reason=UNDER_FIRE
			if reason==0 and not safe:continue
			if value<risk or (safe and reason!=0):
				best=r
				risk=value
			if safe:reason=0
		var jump=reason!=0 and can_vault and landing_free(s,u,m,contact,exit)
		if best and not jump:
			best.touched=s.tick
			best.until=s.tick+52
			m.bypass=best
			m.detour.clear()
			m.stalled=maxi(m.stalled,s.tick+24)
			walked+=1
			return false
		if not jump:continue
		var lane=Crossing.new()
		lane.reason=reason
		lane.since=s.tick
		lane.until=s.tick+DURATION
		lane.start=m.at
		lane.center=contact
		lane.axis=axis
		lane.top=h
		lane.end=exit
		lanes.append(lane)
		m.vault=lane
		m.vault_next=lane.until+24
		m.detour.clear()
		m.tracking_step=false
		m.on_route=false
		m.shift_goal=Vector2.INF
		m.stalled=maxi(m.stalled,lane.until+14)
		m.seat_until=maxi(m.seat_until,lane.until+22)
		s.contact_system.release(m,lane.until+2)
		began+=1
		return true
	return false

func advance(s,m):
	var lane=m.vault
	var t=clampf(float(s.tick-lane.since)/DURATION,.0,1.)
	var k=smoothstep(.065,.946,t)
	# One hand meets the cap while the legs clear it in succession.
	m.at=lane.start.lerp(lane.end,k)
	m.heading=rotate_toward(m.heading,lane.axis.angle(),.63)
	m.face=m.heading
	m.angular_rate=.0
	m.speed=.0
	m.stride=move_toward(m.stride,.0,.42)
	m.brace=.0
	m.crouch=move_toward(m.crouch,.0,.24)
	m.work_pose=.0
	m.cover=false
	var air=smoothstep(.06,.42,t)*(1.-smoothstep(.62,.939,t))
	var top=lane.top
	if s.land.has("rolling") and m.at.x<s.site.CREST:
		top+=s.elevation(lane.center)-s.elevation(m.at)
	var height=(top-.19)*air
	m.arc=Vector4(t,height,(lane.center-m.at).dot(lane.axis),top)
	if s.tick>=lane.until:
		lanes.erase(lane)
		m.vault=null
		m.detour.clear()
		landed+=1

func cancel(m):
	if m.vault==null:return
	var lane=m.vault
	m.at=lane.start if m.arc.x<.5 else lane.end
	m.vault=null
	m.arc=Vector4.ZERO
	lanes.erase(lane)
	interrupted+=1

# Grid pathing is coarser than the thin old garden walls. Check the final
# displacement after crowd corrections too, so a blocked landing cannot
# turn into a walk through solid stone. Keep any parallel displacement.
func constrain(s,m):
	if m.vault or m.arc.w>.0 or m.lost or m.wounded>0. or m.on_bed or m.hand in [2,3] or m.at==m.prev:return
	var local=nearby.get(Vector2i((m.prev/CELL).floor()))
	if local==null:return
	for w in local:
		var old=m.prev-w.at
		var next=m.at-w.at
		var side=signf(old.dot(w.normal))
		var limit=w.width+RADIUS
		if absf(old.dot(w.normal))>limit+.94 or absf(next.dot(w.along))>w.half+END_MARGIN:continue
		var gap=next.dot(w.normal)*side
		if gap>=limit or gap>=absf(old.dot(w.normal)):continue
		var distance=m.prev.distance_to(m.at)
		var shift=old.dot(w.along)
		var tangent=(m.at-m.prev).dot(w.along)
		var motion=m.movement
		var request=motion.intended_step
		var intent=request.dot(w.along)
		var dir=signf(intent) if absf(intent)>.035 else (1. if shift>=0. else -1.)
		# Separate the navigation decision from the lateral push of the
		# crowd solver. Otherwise two touching bodies can make the same
		# walker slide left, right, left while still aiming at one exit.
		if m.bypass and m.bypass.wall==w:
			dir=signf((m.bypass.point()-m.prev).dot(w.along))
		elif motion.slide_wall==w.at and s.tick-motion.slide_tick<=3 and not m.avoiding() and absf(intent)<.52*request.length():
			dir=motion.slide_side
		var along=dir*minf(distance,maxf(absf(tangent),distance*.71))
		# A correction at a firing slot may slide up to its target, never
		# manufacture a sideways stride and overshoot it every other tick.
		if m.settled or (m.arrival_gap<1. and not m.bypass and m.detour.is_empty()) or (m.seat>=0 and m.prev.distance_squared_to(s.behavior.spots[m.seat])<2.56):along=tangent
		elif not request.is_zero_approx():
			along=clampf(along,-request.length(),request.length())
			motion.slide_wall=w.at
			motion.slide_side=dir
			motion.slide_tick=s.tick
		var outward=maxf(.0,limit-absf(old.dot(w.normal)))
		var p=m.prev+w.along*along+w.normal*side*minf(.079,outward)
		m.at=p if s.valid(p) and s.sight.clear(m.prev,p) else m.prev
