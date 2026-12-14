extends RefCounted
## Occlusion is based on the same footprints as navigation. Cache only the
## broad phase. Exact endpoints always use the current simulation positions.
const TILE=18.
var cells:Dictionary={}
var hulls:Array[AABB]=[]
var revision=0

func add(r:Rect2):
	hulls.append(AABB(Vector3(r.position.x,-1.,r.position.y),Vector3(r.size.x,2.,r.size.y)))
	cells.clear()
	revision+=1

func candidates(a:Vector2,b:Vector2)->Array:
	var lo=Vector2i(((a.min(b)+Vector2(180.,144.))/TILE).floor())
	var hi=Vector2i(((a.max(b)+Vector2(180.,144.))/TILE).floor())
	var key=Vector4i(lo.x,lo.y,hi.x,hi.y)
	if cells.has(key):return cells[key]
	var query=AABB(Vector3(lo.x*TILE-180.01,-.5,lo.y*TILE-144.01),Vector3((hi.x-lo.x+1)*TILE+.02,1.,(hi.y-lo.y+1)*TILE+.02))
	var nearby:Array[AABB]=[]
	for box in hulls:
		if query.intersects(box):nearby.append(box)
	cells[key]=nearby
	return nearby

func clear(a:Vector2,b:Vector2)->bool:
	var p=Vector3(a.x,0.,a.y)
	var q=Vector3(b.x,0.,b.y)
	for box:AABB in candidates(a,b):
		if box.intersects_segment(p,q)!=null:return false
	return true

func clip(a:Vector2,b:Vector2)->Vector2:
	var p=Vector3(a.x,0.,a.y)
	var q=Vector3(b.x,0.,b.y)
	for box:AABB in candidates(a,b):
		if box.has_point(p):return a
		var point=box.intersects_segment(p,q)
		if point!=null:q=point
	return Vector2(q.x,q.z)

func outline(a:Vector2,r:float)->PackedVector2Array:
	var dirs:Array[float]=[]
	for i in 112:dirs.append(TAU*i/112.)
	# Cast either side of corners as well to keep the silhouette sharp.
	for box in hulls:
		var low=Vector2(box.position.x,box.position.z)
		var high=Vector2(box.end.x,box.end.z)
		if a.distance_squared_to(a.clamp(low,high))>r*r:continue
		for p in [low,high,Vector2(low.x,high.y),Vector2(high.x,low.y)]:
			var theta=(p-a).angle()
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
