extends RefCounted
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

	func _init(r:Rect2,yaw:float):
		center=r.get_center()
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
		if absf(vec.x)>.00001:length=minf(length,(signf(vec.x)*144.-a.x)/vec.x)
		if absf(vec.y)>.00001:length=minf(length,(signf(vec.y)*108.-a.y)/vec.y)
		var edge=clip(a,a+vec*maxf(0.,length))
		if result.is_empty() or result[-1].distance_squared_to(edge)>.0005:result.append(edge)
	return result
