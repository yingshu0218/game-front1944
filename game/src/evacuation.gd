extends RefCounted
## One short ground route shared by a casualty and a backwards-walking
## rescuer. Distances are along the route, including around the end of a wall.
const GAP=1.27
const REACH=8.5
const MAX_PATH=10.6
const FREE=0
const SOFT=1
const SOLID=2
var points=PackedVector2Array()
var length=.0
var walked=.0
var threat=Vector2.INF
var shield=FREE
var score=INF

func at(distance:float)->Vector2:
	for i in range(1,points.size()):
		var span=points[i-1].distance_to(points[i])
		if distance<=span:return points[i-1].move_toward(points[i],distance)
		distance-=span
	return points[-1]

static func direction(s,host,p)->Vector2:
	# A fallen soldier is omitted from the regular rival survey. Retain the
	# observed origin of the hit even after the initial flinch has ended.
	if p.notice_origin.is_finite() and (p.notice_until>s.tick or p.hit_tick>=0 and s.tick-p.hit_tick<=160):
		return p.notice_origin
	var source=s.behavior.cover_focus(s,host,p)
	if source.is_finite():return source
	var best=40.*40.
	for foe in s.units:
		if foe.team==host.team or foe.kind!=s.Roster.INF or foe.waiting or foe.aboard:continue
		for other in foe.people:
			if not s.Coordination.standing(other):continue
			var d=p.at.distance_squared_to(other.at)
			if d<best and s.sight.clear(p.at,other.at):
				best=d
				source=other.at
	return source

static func protection(s,p:Vector2,source:Vector2,height=.39)->int:
	if not source.is_finite():return FREE
	if not s.sight.clear(p,source):return SOLID
	# A tree or a low wall on the wrong side of the patient gives no cover.
	# Distant props near the shooter cannot shelter a patient in the road.
	var start=Vector3(p.x,height,p.y)
	var hit=s.grenades.obstruction(start,Vector3(source.x,1.32,source.y))
	if hit==null or hit[0].distance_squared_to(start)>25.:return FREE
	return SOFT if hit[2]==s.Grenades.LEAVES else SOLID

static func blast_zone(s,p:Vector2)->bool:
	for g in s.grenades.live:
		if g.warned and g.flat().distance_squared_to(p)<s.Grenades.RADIUS**2 and protection(s,p,g.flat())!=SOLID:return true
	return false

static func clear(s,a:Vector2,b:Vector2)->bool:
	if not s.sight.clear(a,b):return false
	var side=a.direction_to(b).orthogonal()*.24
	for shift in [Vector2.ZERO,side,-side]:
		var start=Vector3(a.x+shift.x,.4,a.y+shift.y)
		var end=Vector3(b.x+shift.x,.4,b.y+shift.y)
		if s.grenades.obstruction(start,end)!=null:return false
	var steps=maxi(1,ceili(a.distance_to(b)/.37))
	for i in steps+1:
		if not s.valid(a.lerp(b,float(i)/steps)):return false
	return true

static func free_place(s,j,helper,p:Vector2)->bool:
	if not s.valid(p) or blast_zone(s,p):return false
	for other in s.relief.jobs:
		if other!=j and other.destination.is_finite() and other.destination.distance_squared_to(p)<3.24:return false
	for unit in s.units:
		if unit.aboard:continue
		for m in unit.people:
			if m==j.patient or m==helper or m.lost:continue
			if m.at.distance_squared_to(p)<1.17:return false
			if m.seat>=0 and s.behavior.spots[m.seat].distance_squared_to(p)<1.17:return false
	return true

func consider(s,j,helper,end:Vector2,bend=Vector2.INF):
	var start=j.center
	var corner=bend.is_finite()
	var last=bend if corner else start
	var first=bend if corner else end
	var dist=start.distance_to(first)+(bend.distance_to(end) if corner else .0)
	if dist<1.46 or dist>MAX_PATH or last.distance_to(end)<1.05:return
	var grip=start+start.direction_to(first)*GAP
	var stop=end+last.direction_to(end)*GAP
	if corner and (start.distance_to(bend)<GAP or start.direction_to(bend).dot(bend.direction_to(end))<-.23):return
	var screen=protection(s,end,threat)
	var gain=end.distance_to(threat)-start.distance_to(threat)
	if screen==FREE and gain<1.85:return
	var second=protection(s,stop,threat,.85)
	var cost=dist+.26*helper.at.distance_to(grip)+(.86 if corner else .0)-.36*gain
	# An actual obstruction outranks even a shorter, otherwise open retreat.
	cost+=24.*(SOLID-screen)+6.*(SOLID-second)
	if cost>=score or not free_place(s,j,helper,end) or not free_place(s,j,helper,stop):return
	if not clear(s,start,bend if corner else stop):return
	if corner:
		if not clear(s,bend,stop):return
		# Keep the hand-to-shoulder connection on the walking side as the
		# rescuer rounds a post, not across the corner.
		for fraction in [.25,.5,.75]:
			if not clear(s,bend.move_toward(start,GAP*fraction),bend.move_toward(end,GAP*(1.-fraction))):return
	if not s.sight.clear(helper.at,grip):return
	score=cost
	points=PackedVector2Array([start,bend,end,stop] if corner else [start,end,stop])
	length=dist
	shield=screen

static func plan(s,j,helper,source:Vector2):
	if not source.is_finite():return null
	if protection(s,j.center,source)!=FREE and not blast_zone(s,j.center):return null
	var route=new()
	route.threat=source
	var b=s.behavior
	var start=j.center
	var lo=Vector2i(((start-Vector2.ONE*REACH)/b.BIN).floor())
	var hi=Vector2i(((start+Vector2.ONE*REACH)/b.BIN).floor())
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			for i in b.bins.get(Vector2i(x,y),[]):
				var p=b.spots[i]
				if b.taken.has(i) or b.corner.reserved.has(i) or start.distance_squared_to(p)>REACH*REACH:continue
				if not b.screens(i,p,source):continue
				route.consider(s,j,helper,p)
				var box=b.footprint[i]
				var middle=Vector2(box.position.x,box.position.z)+Vector2(box.size.x,box.size.z)*.5
				# Approach the back of a wall via its nearer end.
				var tangent=b.normals[i].orthogonal()
				var half=.5*(absf(tangent.x)*box.size.x+absf(tangent.y)*box.size.z)
				if half>REACH+start.distance_to(middle):continue
				for sign0 in [-1.,1.]:
					var bend=middle+tangent*(half+1.24)*sign0+b.normals[i]*.32
					if start.distance_to(bend)+bend.distance_to(p)<=MAX_PATH:route.consider(s,j,helper,p,bend)
	# Search short open exits too. In a field without a wall, gain distance
	# and get off the line of fire. Avoid a futile loop back to the casualty.
	var away=source.direction_to(start)
	if away==Vector2.ZERO:away=Vector2.LEFT if j.squad.team==0 else Vector2.RIGHT
	for angle in [.53,-.53,.0,.94,-.94,1.35,-1.35,1.78,-1.78]:
		for reach in [4.6,3.1,6.6]:
			var p=start+away.rotated(angle)*reach
			if protection(s,p,source)==FREE and (reach!=4.6 or absf(angle)<.2):continue
			route.consider(s,j,helper,p)
	return route if not route.points.is_empty() else null
