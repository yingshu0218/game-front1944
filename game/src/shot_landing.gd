extends RefCounted
## A single sample in the game's stylized target space. The event keeps
## both the intended aim (slot 2) and the resolved landing (slot 11).
## x/y/z are scene coordinates, w is the surface. No rendering RNG here.
const Gear=preload("res://src/gear.gd")
const FLOOR=0
const WALL=1
const ACTOR=2

static func sample(s,origin:Vector2,focus:Vector2,score:float,draw:float,key:int,height:float,large:bool=false) -> Vector4:
	var delta=focus-origin
	var d=delta.length()
	var along=delta/maxf(d,.001)
	var across=along.orthogonal()
	# Reuse the original random draw. A stable variation per pulse keeps
	# the display independent of camera cuts, speed and particle density.
	var seed0=hash(Vector3i(s.tick,key,int(draw*1048576.)))
	var side=1. if (seed0&1)==0 else -1.
	var wobble=float((seed0>>1)&1023)/1023.
	var depth=float((seed0>>11)&2047)/1023.5-1.
	var rim=.85 if large else .26
	var ratio=draw/maxf(.000001,score)
	var point:Vector2
	var y:float
	if ratio<1. and score>0.:
		point=focus+across*side*rim*sqrt(ratio)*.85
		y=height+depth*.13
	else:
		var spread=sqrt(clampf((draw-score)/maxf(1.-score,.0001),0.,1.))
		var width=(.96+2.44*smoothstep(6.,92.,d)+maxf(.0,d-Gear.FIELD)*.024)*(.21+.79*spread)
		point=focus+across*side*(rim+.19+width*(.5+.5*wobble))+along*depth*(.62+width*1.33)
		y=.09
	# Keep the same direction at the playable map boundary.
	var leg=point-origin
	var span=1.
	for axis in 2:
		if absf(leg[axis])>.00001:
			span=minf(span,(signf(leg[axis])*s.HALF[axis]-origin[axis])/leg[axis])
	point=origin+leg*maxf(.0,span)
	var contact=s.sight.clip(origin,point)
	if contact.distance_squared_to(point)>.000001:
		var wall_y=lerpf(1.27,y,origin.distance_to(contact)/maxf(.001,origin.distance_to(point)))
		return Vector4(contact.x,maxf(.36,wall_y),contact.y,WALL)
	var touches=y>.2 and point.distance_squared_to(focus)<=rim*rim
	return Vector4(point.x,y,point.y,ACTOR if touches else FLOOR)
