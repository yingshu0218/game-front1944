extends RefCounted
## Wall tops come from the same map geometry as the scenery. A traversal
## belongs to one actor and one actual crossing, never to a scene marker.
const Caps=preload("res://src/wall_caps.gd")
const Road=preload("res://src/roadside.gd")
const CELL=8.
const DURATION=13
class Wall:
	var at:Vector2
	var normal:Vector2
	var along:Vector2
	var half:float
	var width:float
	var top:Array
	func height(q:Vector2):
		return top[clampi(floori((q-at).dot(along)+half),0,top.size()-1)]

class Crossing:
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

func add(p:Vector2,size:Vector2,width:float,tops:Array,climbable=true):
	var wall=Wall.new()
	wall.at=p
	wall.normal=Vector2.RIGHT if size.x<size.y else Vector2.DOWN
	wall.along=Vector2(wall.normal.y,wall.normal.x)
	wall.half=maxf(size.x,size.y)*.5
	wall.width=width
	wall.top=tops
	if not climbable:return wall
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
	for site in Road.SECTIONS:
		var p=Vector2(site.x,site.y)
		# The solid timber piles have a usable top, but no crossing lane.
		centers[p]=add(p,Road.SIZE,.53,[1.198]) if site.z==0 else add(p,Road.SIZE,.436,[1.074],false)
	for item in s.land.shelter:
		var p=Vector2(item[0],item[1])
		var top=Caps.TOP.get(Vector2i(p))
		if top and minf(item[2],item[3])<1.:centers[p]=add(p,Vector2(item[2],item[3]),.34,top)
	for i in s.behavior.bounds:
		var c=s.behavior.bounds[i].get_center()
		var p=Vector2(c.x,c.z)
		# Reconstructing a center from the two faces can leave a small
		# float error. Map props are authored on whole grid coordinates.
		if p.distance_squared_to(p.round())<.000001:p=p.round()
		if centers.has(p):by_slot[i]=centers[p]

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
	return wall.height(contact)

static func slope(f:Vector2,n:Vector2,d:Vector2)->float:
	return f.dot(n)*signf(d.dot(n))

# Navigation cells may run along the centre of a wall. Only the
# parallel leg can be taken from either side, never a turn through it.
func alongside(point:Vector2,ahead:Vector2)->bool:
	var local=nearby.get(Vector2i((point/CELL).floor()))
	if local==null:return false
	for w in local:
		var rel=point-w.at
		if absf(rel.dot(w.along))>w.half or absf(rel.dot(w.normal))>w.width+.265:continue
		if is_zero_approx((ahead-point).dot(w.normal)):return true
	return false

func try_cross(s,u,m,q:Vector2)->bool:
	if m.vault_next>s.tick or not u.mission or not u.auto or u.kind!=0 or u.waiting or u.retreat>0. or u.dug or m.avoiding() or m.evade or m.job or m.hand or m.helping or m.yielding or m.hesitate>s.tick or m.stagger_until>s.tick or m.motion.y>.13 or m.preference==s.Pose.GROUND or m.edge or m.relay_role in [s.Relay.WAIT,s.Relay.SUPPORT] or m.at.distance_squared_to(q)<1.44:return false
	var local=nearby.get(Vector2i((m.at/CELL).floor()))
	if local==null:return false
	for w in local:
		var rel=m.at-w.at
		var d=rel.dot(w.normal)
		if absf(d)>1.63 or absf(d)<.34:continue
		var axis=-w.normal*signf(d)
		var depth=(q-w.at).dot(axis)
		if depth<.52 or m.at.direction_to(q).dot(axis)<.64:continue
		var contact=m.at+axis*absf(d)
		if absf(rel.dot(w.along))>w.half-.43:continue
		var h=w.height(contact)
		if h>1.42:continue
		var exit=contact+axis*(w.width+.81)
		if not s.valid(exit) or not s.sight.clear(m.at,exit):continue
		if u.contact_hold and (exit-u.pos).dot(u.line_dir)>3.5:continue
		if m.rival_pos.is_finite() and exit.distance_squared_to(m.rival_pos)<minf(m.at.distance_squared_to(m.rival_pos),pow(s.Coordination.ENTRY_BUFFER if u.link.breach else s.Coordination.BUFFER,2.)):continue
		var free=true
		for lane in lanes:
			if contact.distance_squared_to(lane.center)<3.61:free=false
		for other in s.units:
			if other.pos.distance_squared_to(exit)>484.:continue
			for peer in other.people:
				if peer!=m and not peer.lost and peer.at.distance_squared_to(exit)<1.85:free=false
		if not free:continue
		var lane=Crossing.new()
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
	var height=(lane.top-.19)*air
	m.arc=Vector4(t,height,(lane.center-m.at).dot(lane.axis),lane.top)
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
		var limit=w.width+.265
		if absf(old.dot(w.normal))>limit+.94 or absf(next.dot(w.along))>w.half+.16:continue
		var gap=next.dot(w.normal)*side
		if gap>=limit or gap>=absf(old.dot(w.normal)):continue
		var distance=m.prev.distance_to(m.at)
		var shift=old.dot(w.along)
		var tangent=(m.at-m.prev).dot(w.along)
		var dir=signf(tangent) if absf(tangent)>.055 else (1. if shift>=0. else -1.)
		var along=dir*minf(distance,maxf(absf(tangent),distance*.71))
		var outward=maxf(.0,limit-absf(old.dot(w.normal)))
		var p=m.prev+w.along*along+w.normal*side*minf(.079,outward)
		m.at=p if s.valid(p) and s.sight.clear(m.prev,p) else m.prev
