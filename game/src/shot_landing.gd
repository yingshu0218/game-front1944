extends RefCounted
## Event[2] is the aim, [11] the one resolved impact and [12] its flight.
## No retained actors, extra combat draws or camera-dependent outcomes.
const Gear=preload("res://src/gear.gd")
const Scenery=preload("res://src/grenades.gd")
const Roster=preload("res://src/roster.gd")
const FLOOR=0
const WALL=1
const ACTOR=2
# Short lanes share a straight centre line for the aim check and shot.
const DIRECT=44.

class Flight:
	var muzzle:Vector3
	var rise:Vector3
	var shoulder:Vector3
	var end:Vector3
	var up_to=.0
	var split=1.
	var normal=Vector3.UP
	var surface:int
	var material=Scenery.EARTH
	var seed_value:int
	var tracer:bool
	var duration:float
	var lead:float
	# Populated only after the resolved hit. No extra damage roll.
	var hit_weight=.0
	var visual_offset=Vector3.ZERO
	func visible_at(t:float)->Vector3:
		return at(t)+visual_offset*t
	# Closest time on the three actual flight segments. The chord
	# between the endpoints can pass underneath the visible round.
	func closest_time(listener:Vector3)->float:
		var best=INF
		var time=.0
		var p=muzzle
		var start=.0
		for i in 3:
			var q=rise if i==0 else (shoulder if i==1 else end)
			var stop=up_to if i==0 else (split if i==1 else 1.)
			var leg=q-p
			var fraction=clampf((listener-p).dot(leg)/maxf(leg.length_squared(),.000001),.0,1.)
			var d=listener.distance_squared_to(p+leg*fraction)
			if d<best:
				best=d
				time=lerpf(start,stop,fraction)
			p=q
			start=stop
		return time
	func at(t:float)->Vector3:
		if t<=up_to:return muzzle.lerp(rise,t/maxf(.00001,up_to))
		if t<=split:return rise.lerp(shoulder,(t-up_to)/maxf(.00001,split-up_to))
		return shoulder.lerp(end,(t-split)/(1.-split))

# The line of a burst walks, corrects, then walks again. The rest tick
# remains fixed for the burst. Its envelope moves with the current aim,
# so switching target or stopping early cannot leave a trail of future hits.
static func deviation(d:float,scatter:float,lateral:float,depth:float,m,rest=.0)->Vector2:
	var width=.85+2.15*smoothstep(5.,91.,d)+maxf(.0,d-Gear.FIELD)*.022
	var offset=Vector2(lateral*(.28+.72*scatter),depth*(.56+.67*scatter))
	if m!=null:
		width*=[.96,.73,1.12,1.17,.96,1.14,1.36,.95,1.][m.kit]
	if m!=null and Gear.TRAIN[m.kit]>1:
		var sub=m.kit in [Roster.COMPACT,Roster.US_COMPACT]
		var seed0=hash(Vector3i(m.identity,m.rest,m.kit))
		var sweep=(seed0&255)*TAU/256.
		var step=(m.series_step-1)*(.62 if sub else .386)
		var angle=sweep+step*(1. if seed0&256 else -1.)
		var drift=Vector2(sin(angle)*.65,cos(angle*.87+float((seed0>>9)&31))*.94)
		offset=drift+offset*(.52 if sub else .31)
		var support=maxf(rest,1. if m.motion.y>.75 else .0)
		width*=1.+Gear.climb(m)*lerpf(1.,.55,support)
	width*=1.-.22*rest
	var p=offset*Vector2(width,.54+width*1.58)
	# A short round can line up with the target. A passing one clears
	# the silhouette. Neither is an extra hit in the middle of a streak.
	p.y=maxf(p.y,-d*.43)
	if p.y>-.46 and absf(p.x)<.39:p.x=.39 if p.x>=0. else -.39
	return p

# Only defer wall clipping to the three-dimensional sweep on a path that
# can cross a slope. Preserve the original planar impact on level streets.
static func over_relief(s,a:Vector2,b:Vector2)->bool:
	if not s.land.has("relief"):return false
	if not s.land.has("rolling"):return true
	return minf(a.x,b.x)<s.site.CREST and maxf(a.x,b.x)>s.site.FOOT and minf(a.y,b.y)<s.site.Survey.SOUTH and maxf(a.y,b.y)>-s.site.Survey.SOUTH

static func sample(s,origin:Vector2,focus:Vector2,score:float,draw:float,key:int,height:float,large:bool=false,m=null,rest=.0) -> Vector4:
	var delta=focus-origin
	var d=delta.length()
	var along=delta/maxf(d,.001)
	var across=along.orthogonal()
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
		var off=deviation(d,spread,side*wobble,depth,m,rest)
		if large:off.x+=side*.85
		point=focus+across*off.x+along*off.y
		y=.045
	# Keep the same direction at the playable map boundary.
	var leg=point-origin
	var span=1.
	for axis in 2:
		if absf(leg[axis])>.00001:
			span=minf(span,(s.Bounds.edge(axis,leg[axis])-origin[axis])/leg[axis])
	point=origin+leg*maxf(.0,span)
	# A height-aware sweep resolves all the real obstructions on a bluff.
	# A 2D footprint would prematurely end a round above a stranded boat.
	var contact=point if over_relief(s,origin,point) else s.sight.clip(origin,point)
	if contact.distance_squared_to(point)>.000001:
		var wall_y=lerpf(1.27,y,origin.distance_to(contact)/maxf(.001,origin.distance_to(point)))
		return Vector4(contact.x,maxf(.36,wall_y),contact.y,WALL)
	var touches=y>.2 and point.distance_squared_to(focus)<=rim*rim
	return Vector4(point.x,y,point.y,ACTOR if touches else FLOOR)

# Sample the part of the silhouette below the sight line. Only a real
# surface between the shooter and the lower body can take this shot.
# This also covers someone without a reserved slot, e.g. a moving medic.
static func shield(s,target,tip:Vector3):
	var level=lerpf(lerpf(.83,.57,target.motion.x),.23,target.motion.y)
	var p=Vector3(target.at.x,level+s.site.ground(target.at),target.at.y)
	# A crouched soldier on the far side of a basin may be more than
	# a wall clearance away from the lip facing the shooter.
	var reach=2.42
	if s.behavior.pits.has(target.seat):
		reach=maxf(reach,s.behavior.pits[target.seat].z*1.6)
	return s.grenades.obstruction(p,p.move_toward(tip,reach))

static func exposure(target,material:int)->float:
	if material==Scenery.LEAVES:return .86
	if material==Scenery.HOUSE:return .68
	var up=target.rise if target.barrier else 1.-target.motion.x
	var exposed=lerpf(.51,.69,clampf(up,.0,1.))
	if material==Scenery.EARTH:exposed-=.06
	if material==Scenery.TIMBER and target.barrier==2:exposed+=.08
	return exposed

# Reuse the original shot sample. A marginal on-target round may
# strike the parapet, but no miss is converted to an actor hit.
static func intercept(s,target,tip:Vector3,hit:Vector4,ratio:float)->Vector4:
	if hit.w!=ACTOR or ratio<.45:return hit
	var block=shield(s,target,tip)
	if block==null or ratio<exposure(target,block[2]):return hit
	var point=block[0]
	return Vector4(point.x,point.y,point.z,WALL)

static func incline(s,m,dist:float)->float:
	return pitch(s,m.at,m.aim_at,dist)

static func pitch(s,feet:Vector2,aim:Vector2,dist:float)->float:
	return clampf(atan2(s.site.ground(aim)-s.site.ground(feet),maxf(1.,dist)),-.32,.32)

# The same socket feeds the sweep, flash, smoke and both arms. The barrel
# has its full length even at close range. Never project it through cover.
# A trial position is on open ground without a rest. Do not move the
# actor or substitute a target in his live weapon state to test a lane.
static func muzzle(s,m,origin:Vector2,dist:float,pose:float,trial=Vector2.INF)->Vector3:
	var testing=trial.is_finite()
	var aim=trial if testing else m.aim_at
	var feet=origin if testing else m.at
	var dir=origin.direction_to(aim)
	var model=Gear.build_id(m)
	var width=Gear.width(model)
	var prone=smoothstep(1.12,2.46,pose)
	var axis=pitch(s,feet,aim,dist)
	var length=Gear.BARREL[m.kit]
	var grip=.351+.498*prone
	var tip=origin+dir*((grip+length*cos(axis))*width)-dir.orthogonal()*(.114*width)
	var cap=.0 if testing else s.walls.support(m)
	var level=s.site.ground(feet)+(1.72-.48*pose)*Gear.height(model)/1.14
	if cap>.0:
		# On a rest, pitch about the supporting edge. Only the section
		# beyond that edge drops below the supported line on a downslope.
		var wall=s.walls.by_slot[m.seat]
		var normal=wall.normal*signf((wall.at-m.at).dot(wall.normal))
		var face=wall.width if axis<.0 else -wall.width
		var overhang=clampf(((tip-wall.at).dot(normal)-face)/maxf(.1,dir.dot(normal)),.0,length*width)
		return Vector3(tip.x,cap+.111+tan(axis)*overhang,tip.y)
	return Vector3(tip.x,level+sin(axis)*length*width,tip.y)

# Find a visible point on the exposed figure. A low wall can hide
# the chest while leaving the shoulders clear. Never raise the aim
# arbitrarily to clear a wall or shoot past a covered muzzle.
static func visible_level(s,origin:Vector2,tip:Vector3,aim:Vector2,level:float,prone:float)->float:
	if s.grenades.obstruction(Vector3(origin.x,tip.y,origin.y),tip)!=null:return -1.
	var center=Vector3(aim.x,level+s.site.ground(aim),aim.y)
	if s.grenades.obstruction(tip,center)==null:return level
	var above=lerpf(.21,.075,prone)
	center.y+=above
	return level+above if s.grenades.obstruction(tip,center)==null else -1.

static func masked(s,tip:Vector3,aim:Vector2,origin=Vector2.INF)->bool:
	if origin.is_finite() and s.grenades.obstruction(Vector3(origin.x,tip.y,origin.y),tip)!=null:return true
	var p=Vector2(tip.x,tip.z).move_toward(aim,3.4)
	return s.grenades.obstruction(tip,Vector3(p.x,tip.y,p.y))!=null

# A passing miss crosses the target plane at its sampled lateral
# offset and continues to the next surface. Short rounds land in front.
static func carry_miss(s,f,aim:Vector2,level:float):
	var start=Vector2(f.muzzle.x,f.muzzle.z)
	var axis=start.direction_to(aim)
	var off=Vector2(f.end.x,f.end.z)-aim
	if off.dot(axis)<-.46:return
	var lateral=off.dot(axis.orthogonal())
	if absf(lateral)<.32:return
	var pass_by=aim+axis.orthogonal()*lateral
	var travel=start.direction_to(pass_by)
	var span=7.+float((f.seed_value>>12)&127)*.064
	for i in 2:
		if absf(travel[i])>.0001:
			span=minf(span,(s.Bounds.edge(i,travel[i])-pass_by[i])/travel[i])
	if span<=.1:return
	var behind=pass_by+travel*span
	var height=level+s.site.ground(aim)+float((f.seed_value>>5)&255)*.0018-.21
	f.shoulder=Vector3(pass_by.x,maxf(height,s.site.ground(pass_by)+.12),pass_by.y)
	f.end=Vector3(behind.x,.045+s.site.ground(behind),behind.y)

# Sweep the actual path through the scene's 3D cover index. A solid
# strike terminates even a shot initially on target.
static func flight(s,m,tip:Vector3,hit:Vector4,level:float=-1.)->Flight:
	var f=Flight.new()
	f.seed_value=hash(Vector3i(m.identity,s.tick,m.series_step))
	var rapid=Gear.TRAIN[m.kit]>1
	f.tracer=(m.exchanges+m.identity)%3==0 if rapid else f.seed_value%7==0
	f.lead=.1-Gear.delay(m.kit,m.series_step) if rapid else .048+float(f.seed_value&15)*.0016
	f.surface=int(hit.w)
	f.muzzle=tip
	f.end=Vector3(hit.x,hit.y,hit.z)
	if hit.w!=WALL:f.end.y+=s.site.ground(Vector2(hit.x,hit.z))
	var d=f.muzzle.distance_to(f.end)
	var last=minf(d*.5,3.6+float((f.seed_value>>6)&255)*.031)
	f.shoulder=f.muzzle.lerp(f.end,1.-last/maxf(.001,d))
	# Fade into the field trajectory outside the direct-fire band.
	# At close range the line cannot arc over an intervening wall.
	var arc=smoothstep(DIRECT,DIRECT+5.,d)
	var lift=1.72+float((f.seed_value>>15)&255)*.0018
	var lead=lift
	var sloped=over_relief(s,m.at,Vector2(hit.x,hit.z))
	if sloped:
		# Both ends of the high arc stay relative to the firing line.
		# A rising shot must not dive below the plateau in the last metres.
		var low=s.elevation(m.at)
		var high=s.elevation(Vector2(hit.x,hit.z))
		lift+=lerpf(low,high,1.-last/maxf(.001,d))
		lead+=lerpf(low,high,minf(.5,6./maxf(.001,d)))
	f.shoulder.y=lerpf(f.shoulder.y,lift,arc)
	if hit.w==FLOOR and level>.0 and d<DIRECT+5. and m.aim_at.is_finite():
		carry_miss(s,f,m.aim_at,level)
	f.rise=f.muzzle.lerp(f.shoulder,minf(1.,6./maxf(.001,f.muzzle.distance_to(f.shoulder))))
	if not sloped:lead=f.shoulder.y
	f.rise.y=lerpf(f.rise.y,lead,arc)
	var impact=s.grenades.obstruction(f.muzzle,f.rise)
	if impact!=null:
		f.rise=impact[0]
		f.shoulder=impact[0]
	else:
		impact=s.grenades.obstruction(f.rise,f.shoulder)
		if impact!=null:f.shoulder=impact[0]
	if impact==null:
		var extra=.012 if hit.w==WALL else .0
		impact=s.grenades.obstruction(f.shoulder,f.end+f.shoulder.direction_to(f.end)*extra)
	if impact!=null:
		f.end=impact[0]
		f.normal=impact[1]
		f.surface=WALL
		f.material=impact[2]
	elif hit.w==WALL:
		f.normal=(f.muzzle-f.end).normalized()
		f.material=Scenery.HOUSE
	elif hit.w==FLOOR:
		f.end.y=.026+s.site.ground(Vector2(f.end.x,f.end.z))
	var up=f.muzzle.distance_to(f.rise)
	var first=up+f.rise.distance_to(f.shoulder)
	var total=first+f.shoulder.distance_to(f.end)
	f.up_to=up/maxf(.00001,total)
	f.split=first/maxf(.00001,total)
	f.duration=.114+.158*minf(1.,total/86.)+float((f.seed_value>>4)&7)*.002
	return f
