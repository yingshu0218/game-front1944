extends RefCounted
## Sparse, fixed-step air movement. Each puff remembers its own velocity and
## last two positions. The camera only interpolates, including on pause.
enum Surface { LOAM, SAND, SNOW, MASONRY, TIMBER, SURF, FUEL, POWDER }
enum Layer { SKIRT, BODY, CROWN, TRACK, STACK, MUZZLE }
const DEFAULT_WIND=Vector2(.76,-.32)
const MAX_PLUMES=32
const MAX_TRAILS=144
# Suspension times in ticks, separate from the dense sight footprint.
const LINGER=[45,0,76,99,153]
const SIZE=[1.67,0.,3.35,4.1,5.4]
const DENSE=[0,0,44,59,98]
# Relative loft and sideways spread for each surface, in Surface order.
const LIFT=[1.,.67,.74,1.09,.86,1.43,1.52,1.]
const WIDTH=[1.,1.28,1.16,.87,1.07,.91,.78,1.]

class Puff:
	var layer:int
	var material:int
	var born:int
	var life:int
	var seed0:float
	var radius:float
	var opacity:float
	var at:Vector3
	var previous:Vector3
	var velocity:Vector3
	var flow:Vector2
	var last_stretch:Vector2
	var stretch:Vector2
	var spin:float
	var previous_spin:float
	var stir=.0
	var old_stir=.0
	var owner=-1
	var angular=.0

class Cloud:
	var at:Vector2
	var origin:Vector2
	var height:float
	var kind:int
	var born:int
	var radius=.0
	var strength:float
	var life:int
	var linger:int
	var material:int
	var parts:Array[Puff]=[]
	var updated:int

	func drift(tick:int,step:float,wind:Vector2):
		if tick<=updated:return
		at+=wind*(tick-updated)*step*.92
		updated=tick

var plumes:Array[Cloud]=[]
var trails:Array[Puff]=[]
var wind=DEFAULT_WIND
var last_tick=-1

# Use the actual collider before a light wall is removed by the blast.
# Ground types follow the terrain's beach contour and cut banks.
static func surface(s,at:Vector3,hit=-1)->int:
	var p=Vector2(at.x,at.z)
	if hit<0:
		var cell=Vector2i((p/s.Grenades.CELL).floor())
		for item in s.grenades.tiles.get(cell,[]):
			var local=at if item[2]==null else item[2].inverse*at
			if item[0].grow(.1).has_point(local):
				hit=item[1]
				break
	if hit==s.Grenades.STONE or hit==s.Grenades.HOUSE:return Surface.MASONRY
	if hit==s.Grenades.TIMBER or hit==s.Grenades.LEAVES:return Surface.TIMBER
	if s.scenario==s.VILLAGE:return Surface.SNOW
	if s.scenario==s.COAST:
		var shore=p.x+112.-s.site.inlet(p.y)+2.7*sin(.098*p.y)+1.12*sin(.248*p.y)
		var seconds=s.tick*s.STEP
		var tide=shore-2.15*sin(seconds*.94+.128*p.y)-.94*sin(seconds*1.56+p.y*.41)
		if tide<.0:return Surface.SURF
		if p.x<s.site.FOOT:return Surface.SAND
		if p.x<s.site.CREST:return Surface.MASONRY
	return Surface.LOAM

static func puff(at:Vector3,born:int,life:int,layer:int,material:int,seed0:float,radius:float,opacity:float)->Puff:
	var part=Puff.new()
	part.at=at
	part.previous=at
	part.born=born
	part.life=life
	part.layer=layer
	part.material=material
	part.seed0=seed0
	part.radius=radius
	part.opacity=opacity
	part.spin=.38*sin(seed0*17.)
	part.previous_spin=part.spin
	return part

func disturb(s,at:Vector3,size:float):
	var reach=3.3+size*2.13
	for c in plumes:
		if c.born==s.tick or c.at.distance_squared_to(Vector2(at.x,at.z))>pow(reach+10.,2):continue
		for part in c.parts:push(part,at,reach,size)
	for part in trails:
		if part.born<s.tick:push(part,at,reach,size)

static func push(part:Puff,at:Vector3,reach:float,size:float):
	var delta=part.at-at
	if delta.length_squared()>reach*reach:return
	var power=(1.-smoothstep(.15,reach,delta.length()))*minf(1.,size*.3)
	var dir=delta.normalized()
	if dir.length_squared()<.01:dir=Vector3(cos(part.seed0),0.,sin(part.seed0))
	dir.y=.32+maxf(.0,dir.y)*.45
	var turn=Vector3(-dir.z,.0,dir.x)*.31*sin(part.seed0*31.)
	part.velocity=(part.velocity+(dir+turn)*power*11.2).limit_length(19.)
	part.stir=minf(1.,part.stir+power)
	part.angular=power*2.12*sin(17.*part.seed0)

func burst(s,at:Vector3,kind:int,material:int)->Cloud:
	var c=Cloud.new()
	c.at=Vector2(at.x,at.z)
	c.origin=c.at
	c.height=at.y
	c.born=s.tick
	c.updated=s.tick
	c.kind=kind
	c.material=material
	c.strength=SIZE[kind]
	c.life=DENSE[kind]
	c.linger=LINGER[kind]
	if material==Surface.SURF:c.linger=maxi(c.life+6,roundi(c.linger*.67))
	disturb(s,at,c.strength)
	var phase=(hash(Vector3i(roundi(at.x*19.),roundi(at.z*19.),s.tick+kind))&4095)*.001534
	var ground=s.site.ground(c.at)
	var skirt=1.-smoothstep(1.1,3.6,c.height-ground)
	for i in (11 if kind==0 else 19):
		var layer=Layer.SKIRT if i%3==0 else (Layer.CROWN if i%3==1 else Layer.BODY)
		var a=phase+i*2.4+.29*sin(i*13.+phase)
		var d=Vector3(cos(a),0.,sin(a))
		var scale=.86+.23*cos(a*13.)
		var h=c.strength*LIFT[material]
		var span=WIDTH[material]*c.strength
		var w=c.strength*scale
		var life=c.linger
		var alpha=.77
		var pos=at
		var velocity:Vector3
		match layer:
			Layer.SKIRT:
				if skirt<.02:continue
				pos.y=ground+.32
				velocity=d*span*(2.36+.74*sin(a*15.))
				velocity.y=.61
				alpha=.69*skirt
				w*=1.43
				life=roundi(c.linger*(.61+.14*cos(a)))
			Layer.CROWN:
				velocity=d*span*(.61+.44*sin(a*7.))+Vector3.UP*h*(2.14+.79*sin(11.*a))
				w*=1.13
				life=roundi(c.linger*(.94+.06*sin(4.*a)))
			Layer.BODY:
				velocity=d*span*(1.6+.61*sin(4.*a))+Vector3.UP*h*(.71+.42*cos(a))
				w*=1.08
				life=roundi(c.linger*(.81+.11*sin(a)))
		if material==Surface.SURF:
			alpha*=.72
			velocity.y*=.82
		var part=puff(pos,s.tick,life,layer,material,a,w,alpha)
		part.velocity=velocity
		c.parts.append(part)
	if plumes.size()>=MAX_PLUMES:plumes.pop_front()
	plumes.append(c)
	if c.life>0:s.sight.smoke.append(c)
	return c

func trail(part:Puff,owner:int):
	if trails.size()>=MAX_TRAILS:trails.pop_front()
	part.owner=owner
	trails.append(part)

func discharge(s,at:Vector3,target:Vector3,team:int,gun:bool,axis=Vector3.ZERO):
	if axis==Vector3.ZERO:axis=at.direction_to(target) if gun else Vector3.UP
	var side=Vector3(-axis.z,.0,axis.x) if gun else Vector3.RIGHT
	for i in 5:
		var a=s.tick*.19+i*2.4
		var w=(2.46 if gun else 1.51)+.64*cos(a)
		var part=puff(at,s.tick,26+i*2,Layer.MUZZLE,Surface.POWDER,a,w,.43)
		part.velocity=axis*(1.8+1.28*i)+side*sin(a)*2.81+Vector3.UP*(.81+sin(a*9.))
		trail(part,team)

# Moving hulls split the low layer at the bow. Eddies drag the two sides
# inwards behind the tracks. A parked vehicle contributes no wake.
static func displace(part:Puff,front:Vector2,dir:Vector2,speed:float,y:float):
	var offset=Vector2(part.at.x,part.at.z)-front
	if offset.length_squared()>31.:return
	var height=part.at.y-y
	if height>3.75 or height< -1.:return
	var along=offset.dot(dir)
	var axis=dir.orthogonal()
	var across=offset.dot(axis)
	var side=1. if across>.0 or (is_zero_approx(across) and sin(part.seed0)>.0) else -1.
	var strength=(1.-smoothstep(.4,3.7,absf(across)))*(1.-smoothstep(2.2,4.9,absf(along)))
	strength*=(1.-smoothstep(.8,3.75,height))*minf(1.,speed/4.35)
	if strength<.002:return
	var wake=1.-smoothstep(-3.,-.54,along)
	var dv=(axis*side*(2.54-3.02*wake)+dir*(.45-1.19*wake))*strength
	part.angular=lerpf(part.angular,-side*(1.72+2.24*wake),strength*.51)
	part.velocity+=Vector3(dv.x,strength*(.52+1.03*wake),dv.y)
	part.stir=maxf(part.stir,strength)

func vehicle(s,v):
	var dir=Vector2.from_angle(v.angle)
	var rear=v.at-dir*2.12
	var floor_y=s.site.ground(v.at)
	var seed0=s.tick*.73+v.team*1.76
	if v.hp<=.0:
		if posmod(s.tick-v.destroyed,3)==0:
			var p=Vector3(rear.x,floor_y+1.44,rear.y)
			var part=puff(p,s.tick,83,Layer.STACK,Surface.FUEL,seed0,3.24+.84*sin(seed0*3.),.93)
			part.velocity=Vector3(.82*sin(seed0),3.1,.84*cos(seed0*1.61))
			trail(part,v.team)
		return
	var move=v.at-v.before
	if move.length_squared()<.000012:return
	var speed=move.length()/s.STEP
	var mid=v.before.lerp(v.at,.5)
	dir=move.normalized()
	for c in plumes:
		if c.at.distance_squared_to(mid)>400.:continue
		for part in c.parts:displace(part,mid,dir,speed,floor_y)
	for part in trails:displace(part,mid,dir,speed,floor_y)
	if s.tick%2 or speed<.29:return
	var material=surface(s,Vector3(rear.x,floor_y,rear.y),s.Grenades.EARTH)
	for sign0 in [-1.,1.]:
		var p=rear+dir.orthogonal()*sign0*1.24
		var size=clampf(speed*.22,.26,1.)
		var part=puff(Vector3(p.x,s.site.ground(p)+.25,p.y),s.tick,32,Layer.TRACK,material,seed0+sign0,2.57*size,.53*size)
		var outflow=dir.orthogonal()*sign0*2.19-dir*1.09
		part.velocity=Vector3(outflow.x,1.13,outflow.y)*size
		part.angular=-sign0*3.34
		trail(part,v.team)

# Advect at the simulation rate. Low dust moves in the slower boundary
# layer. Hot soot rises through it and catches the faster, gusting wind.
func transport(s,part:Puff,tick:int):
	if part.born>=tick:return
	part.previous=part.at
	part.previous_spin=part.spin
	var dt:float=s.STEP
	var time=tick*dt
	var flat=Vector2(part.at.x,part.at.z)
	var floor_y=s.site.ground(flat)
	var h=maxf(.0,part.at.y-floor_y)
	var a=part.seed0
	var upper=smoothstep(.2,5.,h)
	var weather=time*.81+.078*flat.x-.06*flat.y
	var gust=1.+.26*sin(weather)+.16*cos(weather*2.4+.13*h)
	var breeze=wind*(.49+upper*.98)*gust+wind.orthogonal()*(.26*sin(weather*.62+.24*h))
	part.flow=part.flow.lerp(breeze,.27)
	var roll=sin(a*29.+time*1.68+flat.y*.43)
	var turn=cos(a*13.+time*1.14+flat.x*.37)
	var eddy=Vector2(roll,turn)*(.24+.29*upper+1.31*part.stir)
	var flow=part.flow+eddy
	var lift=.16+.12*turn
	var gravity=.0
	match part.layer:
		Layer.CROWN:
			lift=(.59+.31*roll)*LIFT[part.material]
			if part.material==Surface.SURF:
				# A plume of droplets rises sharply then settles into spray.
				gravity=minf(1.94,h*.71)*smoothstep(.6,2.5,(tick-part.born)*dt)
			elif part.material==Surface.SNOW:
				gravity=minf(.78,h*.62)*smoothstep(.5,2.9,(tick-part.born)*dt)
		Layer.SKIRT,Layer.TRACK:
			lift=.04+.06*turn
			gravity=maxf(.0,h-.46)*1.52
		Layer.STACK:lift=1.52+.36*turn
		Layer.MUZZLE:lift=.33
	part.at+=(part.velocity+Vector3(flow.x,lift-gravity,flow.y))*dt
	part.at.y=maxf(floor_y+.17,part.at.y)
	part.spin+=dt*(.23*roll+(.29+.37*part.stir)*turn+part.angular*.46)
	part.last_stretch=part.stretch
	var drift=Vector2(part.velocity.x,part.velocity.z)
	var t=float(tick-part.born)/part.life
	part.stretch=(part.flow*(.43+.71*t)+drift*(.064+.19*part.stir)).limit_length(1.95)
	if absf(part.angular)>.01:
		part.velocity=part.velocity.rotated(Vector3.UP,-part.angular*dt)
		part.angular*=.86
	part.velocity*=exp(-dt*(2.86-.88*part.stir))
	part.old_stir=part.stir
	part.stir*=.86

func advance(s,prevailing:Vector2):
	wind=prevailing
	if s.tick<=last_tick:return
	# Skip over intervals with no smoke, e.g. a long approach march.
	var first=maxi(last_tick+1,s.tick-153)
	last_tick=s.tick
	for i in range(s.sight.smoke.size()-1,-1,-1):
		var c:Cloud=s.sight.smoke[i]
		var t=float(s.tick-c.born)/c.life
		if t>=1.:
			c.radius=.0
			s.sight.smoke.remove_at(i)
			if not s.sight.smoke:s.sight.revision+=1
			continue
		c.drift(s.tick,s.STEP,wind)
		c.radius=c.strength*smoothstep(.0,.2,t)*(1.-smoothstep(.51,1.,t))
	for i in range(plumes.size()-1,-1,-1):
		var c=plumes[i]
		if s.tick-c.born>=c.linger:
			plumes.remove_at(i)
			continue
		c.drift(s.tick,s.STEP,wind)
		for part in c.parts:
			if s.tick-part.born>=part.life:continue
			for tick in range(maxi(first,part.born+1),s.tick+1):transport(s,part,tick)
	for i in range(trails.size()-1,-1,-1):
		var part=trails[i]
		if s.tick-part.born>=part.life:
			trails.remove_at(i)
			continue
		for tick in range(maxi(first,part.born+1),s.tick+1):transport(s,part,tick)
