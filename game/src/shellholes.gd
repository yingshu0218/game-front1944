extends RefCounted
## Immutable per-terrain crater index. Terrain, cover and collisions use
## the same profile, including cuts that override a crater on the map.
const RIM=.19
const CELL=6.
var pits:Dictionary
var rows:Array

func _init(craters:Array):
	rows=craters
	var index={}
	for row in rows:
		var c=Vector2(row.x,row.y)
		var extent=Vector2.ONE*row.z*1.14
		var lo=Vector2i(((c-extent)/CELL).floor())
		var hi=Vector2i(((c+extent)/CELL).floor())
		for i in range(lo.x,hi.x+1):
			for j in range(lo.y,hi.y+1):
				var key=Vector2i(i,j)
				if not index.has(key):index[key]=[]
				index[key].append(row)
	pits=index

func bowl(p:Vector2)->float:
	var local=pits.get(Vector2i((p/CELL).floor()))
	if local==null:return .0
	for row in local:
		var d=p.distance_squared_to(Vector2(row.x,row.y))
		if d>=1.14*1.14*row.z*row.z:continue
		var u=sqrt(d)/row.z
		var depth=clampf(.61+.079*row.z,.74,.91)
		return lerpf(-depth,RIM,smoothstep(.39,.86,u))*(1.-smoothstep(.86,1.14,u))
	return .0

# Clip to the low part of a segment before walking it. A bullet passing
# above the lip has zero work here. Refine the very first soil contact.
static func earth_hit(a:Vector3,b:Vector3,profile:Callable,rim:float=RIM):
	var start=.0
	var finish=1.
	if a.y>rim:start=(a.y-rim)/(a.y-b.y)
	if b.y>rim:finish=(rim-a.y)/(b.y-a.y)
	var count=maxi(1,ceili(a.distance_to(b)*(finish-start)/.24))
	var left=start
	for i in range(count+1):
		var t=lerpf(start,finish,float(i)/count)
		var p=a.lerp(b,t)
		if p.y>=profile.call(Vector2(p.x,p.z))-.002:
			left=t
			continue
		for j in 5:
			var mid=(left+t)*.5
			p=a.lerp(b,mid)
			if p.y<profile.call(Vector2(p.x,p.z)):t=mid
			else:left=mid
		p=a.lerp(b,t)
		var at=Vector2(p.x,p.z)
		var dx=profile.call(at+Vector2.LEFT*.07)-profile.call(at+Vector2.RIGHT*.07)
		var dz=profile.call(at+Vector2.UP*.07)-profile.call(at+Vector2.DOWN*.07)
		return [p,Vector3(dx,.14,dz).normalized()]
	return null

func seats(s,b):
	for row in rows:
		var c=Vector2(row.x,row.y)
		s.cover_tiles[s.cell(c)]=true
		# A single small depression or several separated arcs. The common
		# reservation index rejects close neighbours even across squads.
		var n=8 if row.z>=2.5 else 1
		for j in n:
			var offset=Vector2.from_angle(TAU*j/n)*row.z*.355 if n>1 else Vector2.ZERO
			var p=c+offset
			if s.site.ground(p)-s.elevation(p)>-.66:continue
			var id=b.spots.size()
			b.add(s,p,"弹坑",{},offset.normalized())
			if id<b.spots.size():b.pits[id]=row
