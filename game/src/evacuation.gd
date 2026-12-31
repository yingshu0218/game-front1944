extends RefCounted
## One ground route shared by a casualty and a backwards-walking
## rescuer. Distances are along the route, including around the end of a wall.
const GAP=1.27
const REACH=23.
const OUTER_REACH=46.
const MAX_PATH=54.
const SCREEN_DISTANCE=4.7
const MIN_DEPTH=1.58
const FREE=0
const SOFT=1
const SOLID=2
var points=PackedVector2Array()
var length=.0
var limit=MAX_PATH
var walked=.0
var threat=Vector2.INF
var shield=FREE
var score=INF
var pickup=Vector2.ZERO
var rear=Vector2.ZERO
var slot=-1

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
			if d<best and s.Mind.can_look(s,p,p.at,other.at) and not s.behavior.Corner.screened(s,other,p.at) and s.sight.clear(p.at,other.at):
				best=d
				source=other.at
	return source

static func protection(s,p:Vector2,source:Vector2,height=.39)->int:
	if not source.is_finite():return FREE
	if not s.sight.clear(p,source):return SOLID
	# A tree or a low wall on the wrong side of the patient gives no cover.
	# Distant props near the shooter cannot shelter a patient in the road.
	var start=Vector3(p.x,height+s.site.ground(p),p.y)
	var hit=s.grenades.obstruction(start,Vector3(source.x,1.32+s.site.ground(source),source.y))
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
		var start=Vector3(a.x+shift.x,s.field_level(a+shift)+.4,a.y+shift.y)
		var end=Vector3(b.x+shift.x,s.field_level(b+shift)+.4,b.y+shift.y)
		if s.grenades.obstruction(start,end)!=null:return false
	var steps=maxi(1,ceili(a.distance_to(b)/.37))
	for i in steps+1:
		if not s.valid(a.lerp(b,float(i)/steps)):return false
	return true

static func free_place(s,j,helper,p:Vector2)->bool:
	if not s.valid(p) or blast_zone(s,p):return false
	for other in s.relief.jobs:
		if other==j:continue
		if other.destination.is_finite() and other.destination.distance_squared_to(p)<3.24:return false
		if other.drag and other.drag.points[-1].distance_squared_to(p)<1.44:return false
	for unit in s.units:
		if unit.aboard:continue
		for m in unit.people:
			if m==j.patient or m==helper or m.lost:continue
			if m.at.distance_squared_to(p)<1.17:return false
			if unit.team==j.squad.team and m.seat>=0 and s.behavior.spots[m.seat].distance_squared_to(p)<1.17:return false
	return true

# The front is a friendly formation reference. Distant enemy observations
# cannot rotate an evacuation that is already underway.
static func rear_axis(s,host,from:Vector2,source:Vector2)->Vector2:
	var home=Vector2.LEFT if host.team==s.attacker else Vector2.RIGHT
	var observed=Vector2.ZERO
	var groups=0
	for u in s.groups[host.team]:
		if u.kind!=s.Roster.INF or u.aboard or u.alive<=0:continue
		groups+=1
		if u.link.other.is_finite() and u.link.center.distance_squared_to(from)<=16.*16. and s.sight.clear(from,u.link.center):
			observed+=u.link.other.direction_to(u.link.center)
	var away=source.direction_to(from)
	if groups==0 and away!=Vector2.ZERO:return away
	return (home*2.+observed.normalized()+away*.48).normalized()

# Only count nearby, physically solid material. A distant house that hides
# the shooter or a hedge in front of the casualty cannot be a drop site.
static func screened(s,p:Vector2,source:Vector2,height:float)->bool:
	if not source.is_finite():return false
	var a=Vector3(p.x,s.field_level(p)+height,p.y)
	var b=Vector3(source.x,s.field_level(source)+1.32,source.y)
	var hit=s.grenades.obstruction(a,a.move_toward(b,SCREEN_DISTANCE))
	return hit!=null and hit[2]!=s.Grenades.LEAVES

static func sheltered(s,p:Vector2,source:Vector2)->bool:
	if not screened(s,p,source,.52) or blast_zone(s,p):return false
	var side=p.direction_to(source).orthogonal()*.28
	return screened(s,p+side,source,.48) and screened(s,p-side,source,.48)

func behind(p:Vector2)->bool:
	var delta=p-pickup
	return delta.dot(rear)>=maxf(MIN_DEPTH,.42*delta.length())

func covered_pair(s,p:Vector2,medic:Vector2)->bool:
	return behind(p) and sheltered(s,p,threat) and screened(s,medic,threat,.82) and not blast_zone(s,medic)

func usable(s,j,helper)->bool:
	if slot>=0 and (s.behavior.taken.has(slot) or s.behavior.corner.reserved.has(slot)):return false
	var end=points[-2]
	var stop=points[-1]
	return covered_pair(s,end,stop) and free_place(s,j,helper,end) and free_place(s,j,helper,stop) and clear(s,end,stop)

static func pull_step(elapsed:int,remain:float)->float:
	return .186*lerpf(.5,1.,smoothstep(.0,4.,elapsed))*lerpf(.52,1.,smoothstep(.0,.63,remain))

# A long centre-line check can miss a lip between the two bodies.
# When replanning under load, test the same moving connection as the
# actual pull. Otherwise the cheapest route can fail on step one forever.
static func start_clear(s,p:Vector2,grip:Vector2)->bool:
	var axis=p.direction_to(grip)
	if not clear(s,p,grip):return false
	# A pivot may delay the first step until the load is up to speed.
	for frame in range(1,5):
		var step=pull_step(frame,GAP)
		var next=p+axis*step
		var ahead=grip+axis*step
		if not clear(s,next,ahead) or not clear(s,p,next) or not clear(s,grip,ahead):return false
		if blast_zone(s,next) or blast_zone(s,ahead):return false
	return true

# A final approach is shared by both bodies. Test the swept connection
# across each bend as well as both straight legs of the route.
func consider(s,j,helper,end:Vector2,via:PackedVector2Array,seat:int):
	var path=PackedVector2Array([j.center])
	path.append_array(via)
	path.append(end)
	var dist=.0
	for i in range(1,path.size()):
		var leg=path[i-1].distance_to(path[i])
		if leg<GAP:return
		dist+=leg
	if dist>limit:return
	var grip=path[0].move_toward(path[1],GAP)
	var delta=end-pickup
	var cost=dist+.22*helper.at.distance_to(grip)+.64*via.size()
	cost+=.63*absf(delta.cross(rear))-.19*delta.dot(rear)
	if cost>=score:return
	var last=path[-2].direction_to(end)
	var stop=end+last*GAP
	# When slipping around the end of a wall, turn back into its shadow
	# rather than continuing past the far edge with the medic exposed.
	if not screened(s,stop,threat,.82) or not free_place(s,j,helper,stop):
		stop=end+threat.direction_to(end)*GAP
		cost+=.48
		if cost>=score or not screened(s,stop,threat,.82) or not free_place(s,j,helper,stop):return
	path.append(stop)
	if not s.sight.clear(helper.at,grip):return
	if j.patient.dragged and (not clear(s,helper.at,grip) or not start_clear(s,j.center,grip)):return
	for i in range(1,path.size()):
		var a=path[i-1]
		var b=path[i]
		if not clear(s,a,b):return
		if i==1:continue
		var before=path[i-2]
		if before.direction_to(a).dot(a.direction_to(b))<-.08:return
		for fraction in [.25,.5,.75]:
			if not clear(s,a.move_toward(before,GAP*fraction),a.move_toward(b,GAP*(1.-fraction))):return
	score=cost
	points=path
	length=dist
	shield=SOLID
	slot=seat

func site(s,j,helper,end:Vector2,seat=-1):
	if not behind(end) or j.center.distance_squared_to(end)>minf(limit,OUTER_REACH)**2:return
	var delta=end-pickup
	if j.center.distance_to(end)+.63*absf(delta.cross(rear))-.19*delta.dot(rear)>=score:return
	if not sheltered(s,end,threat) or not free_place(s,j,helper,end):return
	var old=score
	consider(s,j,helper,end,PackedVector2Array(),seat)
	if score<old or seat<0 or s.behavior.pits.has(seat):return
	var b=s.behavior
	var shape=b.footprint[seat]
	var yaw=.0 if shape is AABB else shape.angle
	var box:AABB=shape if shape is AABB else shape.local
	var middle=Vector2(box.position.x,box.position.z)+Vector2(box.size.x,box.size.z)*.5
	var normal=b.normals[seat]
	var tangent=normal.orthogonal()
	var axis=normal.rotated(-yaw).abs()
	var half=.5*(axis.y*box.size.x+axis.x*box.size.z)
	var depth=.5*(axis.x*box.size.x+axis.y*box.size.z)
	for side in [-1.,1.]:
		var edge=middle+tangent*(half+1.12)*side
		var back=edge+normal*(depth+1.1)
		var front=edge-normal*(depth+1.1)
		consider(s,j,helper,end,PackedVector2Array([back]),seat)
		consider(s,j,helper,end,PackedVector2Array([front,back]),seat)

func candidates(s,j,helper,inner:float,outer:float):
	var b=s.behavior
	var start=j.center
	var lo=Vector2i(((start-Vector2.ONE*outer)/b.BIN).floor())
	var hi=Vector2i(((start+Vector2.ONE*outer)/b.BIN).floor())
	var nearby=[]
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			for i in b.bins.get(Vector2i(x,y),[]):
				var p=b.spots[i]
				var d=start.distance_squared_to(p)
				if d<=inner*inner or d>outer*outer or not behind(p):continue
				if (b.taken.has(i) and i!=helper.seat) or b.corner.reserved.has(i) or not b.screens(i,p,threat):continue
				nearby.append([d,i])
	nearby.sort_custom(func(a,b0):return a[0]<b0[0])
	for pair in nearby:
		var i=pair[1]
		var p=b.spots[i]
		site(s,j,helper,p,i)
		# A trunk is too narrow to take an infantry seat off the centre of
		# its shadow. Project the exact protected point from the firing ray.
		if b.source[i]=="树旁":
			var trunk=b.spots[i]-b.normals[i]*1.12
			var axis=threat.direction_to(trunk)
			if b.normals[i].dot(axis)>.9:site(s,j,helper,trunk+axis*1.46,i)

static func plan(s,j,helper,source:Vector2,previous=null,limit=MAX_PATH):
	if not source.is_finite():return null
	if previous==null and sheltered(s,j.center,source):return null
	var route=new()
	route.limit=limit
	route.threat=source
	route.pickup=j.center if previous==null else previous.pickup
	route.rear=rear_axis(s,j.host,j.center,source) if previous==null else previous.rear
	var start=j.center
	route.candidates(s,j,helper,.0,minf(REACH,limit))
	# Gaps between infantry seats and newly added colliders can still fit
	# both people. The same solid-screen test applies to every sample.
	for distance in [3.1,4.6,6.6,9.,12.,15.,18.,21.]:
		if distance>limit or distance*.81>=route.score:break
		for angle in [.0,.29,-.29,.56,-.56,.81,-.81,.98,-.98,1.12,-1.12]:
			route.site(s,j,helper,start+route.rear.rotated(angle)*distance)
	if route.points.is_empty() and limit>REACH:route.candidates(s,j,helper,REACH,minf(OUTER_REACH,limit))
	return route if not route.points.is_empty() else null
