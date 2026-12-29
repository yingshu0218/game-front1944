extends RefCounted
const Bounds=preload("res://src/field_bounds.gd")
## Occlusion is based on the same footprints as navigation. Cache only the
## broad phase. Exact endpoints always use the current simulation positions.
const TILE=18.
var cells:Dictionary={}
# A house keeps its authored rectangle in the unturned frame. Sight,
# movement, projectile impacts and cover slots all use the same transform.
class House:
	var local:AABB
	var bounds:AABB
	var world:Transform3D
	var inverse:Transform3D
	var angle:float
	var center:Vector2
	var radius:float
	var ceiling=INF

	func _init(r:Rect2,yaw:float):
		center=r.get_center()
		radius=r.size.length()*.5
		angle=yaw
		var pivot=Vector3(center.x,0.,center.y)
		var basis=Basis(Vector3.UP,-angle)
		world=Transform3D(basis,pivot-basis*pivot)
		inverse=world.inverse()
		local=AABB(Vector3(r.position.x,-1.,r.position.y),Vector3(r.size.x,2.,r.size.y))
		bounds=world*local

	func point(p:Vector2)->Vector2:
		return center+(p-center).rotated(angle)

	func has_point(p:Vector3)->bool:
		return local.has_point(inverse*p)

	func intersects_segment(p:Vector3,q:Vector3):
		var hit=local.intersects_segment(inverse*p,inverse*q)
		return world*hit if hit!=null else null

var hulls:Array[House]=[]
var turned={}

func angle(r:Rect2)->float:
	return turned[r].angle if turned.has(r) else .0
var revision=0
var smoke=[]

func smoke_limit(a:Vector2,b:Vector2)->float:
	var ray=b-a
	var length=ray.length()
	if length<3.:return 1.
	var axis=ray/length
	var stop=length
	for cloud in smoke:
		var v=cloud.at-a
		var t=v.dot(axis)
		if t < -cloud.radius or t>stop+cloud.radius:continue
		var d=cloud.radius*cloud.radius-v.cross(axis)**2
		if d<=0.:continue
		var reach=sqrt(d)
		var enter=maxf(.0,t-reach)
		if minf(stop,t+reach)-enter>2.55:stop=enter+2.55
	return stop/length

func observed(a:Vector2,b:Vector2)->bool:
	return (smoke.is_empty() or smoke_limit(a,b)>=1.) and clear(a,b)

var terrain

func add(r:Rect2,yaw=.0):
	var house=House.new(r,yaw)
	hulls.append(house)
	if yaw!=.0:turned[r]=house
	cells.clear()
	revision+=1

func candidates(a:Vector2,b:Vector2)->Array:
	var lo=Vector2i(((a.min(b)+Vector2(180.,144.))/TILE).floor())
	var hi=Vector2i(((a.max(b)+Vector2(180.,144.))/TILE).floor())
	var key=Vector4i(lo.x,lo.y,hi.x,hi.y)
	if cells.has(key):return cells[key]
	var query=AABB(Vector3(lo.x*TILE-180.01,-.5,lo.y*TILE-144.01),Vector3((hi.x-lo.x+1)*TILE+.02,1.,(hi.y-lo.y+1)*TILE+.02))
	var nearby:Array[House]=[]
	for box in hulls:
		if query.intersects(box.bounds):nearby.append(box)
	cells[key]=nearby
	return nearby

func clear(a:Vector2,b:Vector2)->bool:
	var p=Vector3(a.x,0.,a.y)
	var q=Vector3(b.x,0.,b.y)
	# On sloping ground a ray to a point on the beach can pass OVER
	# a low wreck. Intersect the real local box in height as well as yaw.
	if terrain!=null and maxf(a.x,b.x)>terrain.FOOT and minf(a.x,b.x)<terrain.CREST:
		var eye=Vector3(a.x,terrain.ground(a)+1.49,a.y)
		var head=Vector3(b.x,terrain.ground(b)+1.49,b.y)
		for box:House in candidates(a,b):
			if box.bounds.intersects_segment(p,q)==null:continue
			var form=box.local
			form.size.y=box.ceiling-form.position.y
			if form.intersects_segment(box.inverse*eye,box.inverse*head)!=null:return false
		return terrain.horizon(a,b,eye.y,head.y)>=1.
	for box:House in candidates(a,b):
		if box.bounds.intersects_segment(p,q)==null:continue
		if box.angle==.0 or box.local.intersects_segment(box.inverse*p,box.inverse*q)!=null:return false
	return true

func clip(a:Vector2,b:Vector2)->Vector2:
	var p=Vector3(a.x,0.,a.y)
	var q=Vector3(b.x,0.,b.y)
	for box:House in candidates(a,b):
		if box.bounds.intersects_segment(p,q)==null:continue
		if box.has_point(p):return a
		var point=box.intersects_segment(p,q)
		if point!=null:q=point
	return Vector2(q.x,q.z)

func outline(a:Vector2,r:float)->PackedVector2Array:
	var dirs:Array[float]=[]
	for i in 112:dirs.append(TAU*i/112.)
	# Cast either side of corners as well to keep the silhouette sharp.
	for house in hulls:
		var box=house.local
		var low=Vector2(box.position.x,box.position.z)
		var high=Vector2(box.end.x,box.end.z)
		var eye=house.center+(a-house.center).rotated(-house.angle)
		if eye.distance_squared_to(eye.clamp(low,high))>r*r:continue
		for p in [low,high,Vector2(low.x,high.y),Vector2(high.x,low.y)]:
			var theta=(house.point(p)-a).angle()
			for sign0 in [-1,1]:dirs.append(wrapf(theta+sign0*.00045,0.,TAU))
	dirs.sort()
	var result=PackedVector2Array()
	for theta in dirs:
		var vec=Vector2.from_angle(theta)
		var length=r
		if absf(vec.x)>.00001:length=minf(length,(Bounds.edge(0,vec.x)-a.x)/vec.x)
		if absf(vec.y)>.00001:length=minf(length,(Bounds.edge(1,vec.y)-a.y)/vec.y)
		var edge=clip(a,a+vec*maxf(0.,length))
		if result.is_empty() or result[-1].distance_squared_to(edge)>.0005:result.append(edge)
	return result

# Only the one-metre terrain overlay uses this sampled fan. For each house
# the projected bounding circle gives a small contiguous run of ray indices.
# Intersect those rays against the actual rotated rectangle. No broad
# query, sort or world-space ray traversal is needed for each angle.
const RESOLUTION=160
const BINS=float(RESOLUTION)/TAU
var vectors:=PackedVector2Array()

func fan(a:Vector2,r:float,heading:float,outer:float,inner:float)->PackedVector2Array:
	if vectors.is_empty():
		for i in RESOLUTION:vectors.append(Vector2.from_angle(i/BINS))
	var front=Vector2.from_angle(heading)
	var result=PackedVector2Array()
	result.resize(RESOLUTION)
	for i in RESOLUTION:
		var vec=vectors[i]
		var dot=front.dot(vec)
		var d=r if dot>=outer else (minf(25.,r) if dot>=inner else 8.)
		result[i]=a+vec*d
	var origin=Vector3(a.x,0.,a.y)
	for box:House in hulls:
		var delta=box.center-a
		var distance=delta.length()
		if distance>r+box.radius:continue
		if distance>25.+box.radius and front.dot(delta)<outer*distance-box.radius*1.6:continue
		var left=0
		var end=RESOLUTION
		if distance>box.radius:
			var mid=delta.angle()*BINS
			var width=asin(box.radius/distance)*BINS
			left=ceili(mid-width)
			end=floori(mid+width)+1
		var eye=box.inverse*origin
		if box.local.has_point(eye):return PackedVector2Array()
		for j in range(left,end):
			var k=posmod(j,RESOLUTION)
			var q=result[k]
			var hit=box.local.intersects_segment(eye,box.inverse*Vector3(q.x,0.,q.y))
			if hit!=null:
				var p=box.world*hit
				result[k]=Vector2(p.x,p.z)
	if terrain!=null:
		var eye_y=terrain.ground(a)+1.49
		for i in RESOLUTION:
			var q=result[i]
			if maxf(a.x,q.x)<=terrain.FOOT or minf(a.x,q.x)>=terrain.CREST:continue
			var stop=terrain.horizon(a,q,eye_y,terrain.grade(q)+1.49)
			if stop<1.:result[i]=a.lerp(q,stop)
	if smoke:
		for i in result.size():
			var q=result[i]
			result[i]=a.lerp(q,smoke_limit(a,q))
	return result
