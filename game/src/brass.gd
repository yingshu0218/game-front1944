extends RefCounted
## A short-lived record of the visible weapons. Positions are evaluated
## from match time, so single stepping and revisiting a frame are safe.
const Gear=preload("res://src/gear.gd")
const Roster=Gear.Roster
const LIMIT=192
const TTL=4.2
const G=9.81
class Casing:
	var born:float
	var port:Vector3
	var travel:Vector2
	var speed:float
	var first:float
	var skip:float
	var twist:float
	var size:Vector3
	var tint:Color
	var landing:Vector2

var waiting={}
var live:Array[Casing]=[]
var instances:MultiMesh

func build(fx):
	var metal=StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo=true
	metal.vertex_color_is_srgb=true
	metal.metallic=.52
	metal.roughness=.34
	var shell=CylinderMesh.new()
	shell.radial_segments=6
	shell.rings=0
	shell.height=1.
	shell.top_radius=.41
	shell.bottom_radius=.5
	instances=fx.batch(shell,metal,LIMIT,true)

func reset():
	waiting.clear()
	live.clear()
	if instances:instances.visible_instance_count=0

func shot(e,born:float,s):
	var id=e[9]
	var kit=e[7]
	if kit==Roster.LONG:
		# Opening the bolt (or loading an empty rifle) is what extracts
		# the spent case. No cycle after a casualty means no ejection.
		waiting[id]=e[12].seed_value
		return
	var dir=e[1].direction_to(e[2])
	var tip=e[12].muzzle
	var m=s.contact_system.actors.get(id)
	var width=Gear.width(Gear.build_id(m)) if m else 1.14
	var grip=Vector2(tip.x,tip.z)-dir*(Gear.BARREL[kit]-.085)*width
	eject(s,kit,e[12].seed_value,born+.017,grip,dir,tip.y-.034)

func action(e,s,visible:bool):
	var id=e[2]
	if not waiting.has(id):return
	if e[0]=="cycle":
		if e[4]:return
	elif e[0]!="reload" or e[4]!=Roster.LONG or e[5]:return
	var key=waiting[id]
	waiting.erase(id)
	if not visible:return
	var m=s.contact_system.actors.get(id)
	if not m or m.lost or m.kit!=Roster.LONG:return
	var dir=Vector2.from_angle(m.heading)
	var grip=e[1]+Vector2(.44+.54*m.motion.y,.13+.29*m.peek).rotated(m.heading)
	var y=s.site.ground(e[1])+1.57-.48*m.action.depth(m)+m.arc.y
	eject(s,m.kit,key,e[3]*.1,grip,dir,y)

func eject(s,kit:int,key:int,stamp:float,grip:Vector2,dir:Vector2,y:float):
	var c=Casing.new()
	var a=float(key&255)/255.
	var b=float((key>>8)&255)/255.
	var down=kit in [Roster.SUPPORT,Roster.US_SUPPORT]
	var compact=kit in [Roster.COMPACT,Roster.US_COMPACT]
	var forward=.41 if kit==Roster.SEMI else -.43
	c.born=stamp
	c.travel=(-dir.orthogonal()*(1.57+.96*a)+dir*(forward+b-.5))*(.21 if down else 1.)
	c.speed=-1.24 if down else 1.28+1.15*b
	c.twist=(24.+a*21.)*(-1. if key&256 else 1.)
	c.size=Vector3(.022,.042 if compact else (.056 if kit==Roster.LIGHT else .079),.022)
	c.tint=Color(.73+.19*b,.52+.19*b,.27+.1*a)
	c.port=Vector3(grip.x,maxf(y,s.site.ground(grip)+.052),grip.y)
	# Solve for the local ground beneath the arc, including trench lips.
	# Shorten a throw into a building so the casing stays on this side.
	var floor_y=s.site.ground(grip)
	var bound=grip+c.travel*.99
	if not s.sight.clear(grip,bound):
		var lo=.0
		var hi=1.
		for j in 5:
			var frac=(lo+hi)*.5
			if s.sight.clear(grip,grip.lerp(bound,frac)):lo=frac
			else:hi=frac
		c.travel*=lo
	for j in 3:
		var fall=sqrt(maxf(.0,c.speed*c.speed+2.*G*(c.port.y-floor_y-.012)))
		c.first=maxf(.018,(c.speed+fall)/G)
		c.skip=clampf(.36*fall/G,.05,.22)
		c.landing=grip+c.travel*(c.first+c.skip*.32)
		var at=grip+c.travel*c.first
		var terrain=s.site.ground(at)
		if absf(terrain-floor_y)<.01:break
		floor_y=terrain
	if live.size()==LIMIT:live.pop_front()
	live.append(c)

func pose(c:Casing,age:float,site)->Transform3D:
	var t=minf(age,c.first)
	var bounce=clampf(age-c.first,.0,c.skip)
	var at=Vector2(c.port.x,c.port.z)+c.travel*(t+.32*bounce)
	var y=c.port.y+c.speed*t-.5*G*t*t
	if age>=c.first:y=site.ground(at)+.012+.5*G*bounce*(c.skip-bounce)
	var spin=c.twist*(t+.32*bounce)
	var end_spin=c.twist*(c.first+c.skip*.32)
	var pitch=lerpf(spin,roundf((end_spin-PI*.5)/PI)*PI+PI*.5,smoothstep(.0,c.skip,bounce))
	var rot=Basis(Vector3.UP,spin*.37)*Basis(Vector3.RIGHT,pitch)
	return Transform3D(rot.scaled_local(c.size*(1.-smoothstep(TTL-.58,TTL,age))),Vector3(at.x,y,at.y))

func sync(view,clock:float,site):
	var n=0
	var radius=maxf(view.zoom*1.35,8.)
	for i in range(live.size()-1,-1,-1):
		var c=live[i]
		var age=clock-c.born
		if age>=TTL:
			live.remove_at(i)
			continue
		if age<.0 or view.zoom>23. or c.landing.distance_squared_to(view.focus)>radius*radius:continue
		instances.set_instance_transform(n,pose(c,age,site))
		instances.set_instance_color(n,c.tint)
		n+=1
	instances.visible_instance_count=n
