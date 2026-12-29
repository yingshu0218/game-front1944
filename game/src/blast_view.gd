extends Node3D
## World-space blast rendering. Never feeds back into combat, visibility or RNG.
## The short impulse only starts from an observed event. Longer smoke is drawn
## by SmokeView from fixed-step air motion, including on a perspective change.
const Arms=preload("res://src/battle_support.gd")
const GRENADE=0
const LIMIT=16
const SCALE=[.48,0.,.83,1.,1.34]
const BURN=[.23,0.,.35,.53,1.17]
const FLASH_LIMIT=3
const DARK=Color("37302b")
const SmokeView=preload("res://src/smoke_view.gd")
const SMOKE=preload("res://src/billow.gdshader")
const LIGHT=preload("res://src/blast_light.gdshader")
var low:MultiMesh
var clouds:MultiMesh
var lights:MultiMesh
var grit:MultiMesh
var impulses=[]
var flashes:Array[OmniLight3D]=[]
var lit=0
var thin=false
var earth:Color

class Burst:
	var source:Vector3
	var ground:float
	var born:float
	var kind:int
	var phase:float
	var fresh=true
	var surface:int

func layer(shader:Shader,count:int,priority:int)->MultiMesh:
	var material=ShaderMaterial.new()
	material.shader=shader
	material.render_priority=priority
	if shader==SMOKE:
		material.set_shader_parameter("billow",preload("res://assets/billow.png"))
		material.set_shader_parameter("flecks",preload("res://assets/mottle.png"))
	var batch=MultiMesh.new()
	if shader==SMOKE or shader==LIGHT:
		batch.mesh=QuadMesh.new()
		batch.mesh.size=Vector2.ONE
	else:
		batch.mesh=grains()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_colors=shader==SMOKE
	batch.use_custom_data=true
	batch.instance_count=count
	batch.visible_instance_count=0
	batch.custom_aabb=AABB(Vector3(-386,-20,-135),Vector3(586,90,270))
	var node=MultiMeshInstance3D.new()
	node.multimesh=batch
	node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return batch

func grains()->ArrayMesh:
	var rng=RandomNumberGenerator.new()
	rng.seed=6731
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 43:
		var flight=Vector3(.41+.94*rng.randf(),rng.randf()*TAU,rng.randf_range(-1.,1.))
		var color=Color(rng.randf(),rng.randf(),rng.randf())
		for uv in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
			tool.set_color(color)
			tool.set_uv(uv)
			tool.add_vertex(flight)
	return tool.commit()

func _ready():
	low=layer(SMOKE,256,0)
	clouds=layer(SMOKE,512,1)
	lights=layer(LIGHT,416,3)
	grit=layer(preload("res://src/blast_grit.gdshader"),96,2)
	for i in FLASH_LIMIT:
		var lamp=OmniLight3D.new()
		lamp.visible=false
		lamp.shadow_enabled=false
		lamp.light_specular=.31
		lamp.omni_attenuation=1.26
		add_child(lamp)
		flashes.append(lamp)

# Give nearby helmets, vehicle sides and walls the same short reflected
# pulse. Cap simultaneous lights independently of the number of explosions.
func bounce(b:Burst,t:float,k:float):
	if lit>=(2 if thin else FLASH_LIMIT):return
	var length=.16+.23*k if b.kind!=Arms.WRECK else .69
	if t>=length:return
	var lamp=flashes[lit]
	lit+=1
	var white=1.-smoothstep(.012,.128,t)
	lamp.position=b.source+Vector3.UP*k*(1.37+t*1.52)
	lamp.light_color=Color("ff6221").lerp(Color("ffda98"),white)
	lamp.omni_range=2.13+7.9*k
	lamp.light_energy=(2.54+3.84*white)*(1.-smoothstep(.018,length,t))*k
	lamp.visible=true

func reset():
	impulses.clear()
	lit=0
	for lamp in flashes:lamp.visible=false
	low.visible_instance_count=0
	clouds.visible_instance_count=0
	lights.visible_instance_count=0
	grit.visible_instance_count=0

func begin(view):
	low.visible_instance_count=0
	clouds.visible_instance_count=0
	lights.visible_instance_count=0
	grit.visible_instance_count=0
	thin=view.lite or view.zoom>58.

func erupt(view,p:Vector2,y:float,tick:int,kind:int,material=-1):
	var b=Burst.new()
	b.ground=view.model.site.ground(p)
	b.source=view.point(p,maxf(b.ground+.13,y))
	b.kind=kind
	b.surface=material if material>=0 else view.model.air.surface(view.model,b.source)
	b.phase=(hash(Vector3i(roundi(p.x*13.),roundi(p.y*13.),tick+kind))&4095)*.001534
	b.born=(tick-1)*view.model.STEP
	if impulses.size()>=LIMIT:impulses.pop_front()
	impulses.append(b)
	view.skies.flash(p,.48*SCALE[kind])

func put(batch:MultiMesh,at:Vector3,axes:Basis,col:Color,data:Color):
	var n=batch.visible_instance_count
	if n>=batch.instance_count:return
	batch.set_instance_transform(n,Transform3D(axes,at))
	if batch.use_colors:batch.set_instance_color(n,col)
	batch.set_instance_custom_data(n,data)
	batch.visible_instance_count=n+1

func roll(batch:MultiMesh,p:Vector3,w:float,h:float,tone:Color,alpha:float,id:float,age:float,heat=.0,turn=.0,floor_y=-80.):
	if alpha<.014 or w<.035:return
	var axes=Basis.IDENTITY.scaled(Vector3(w,h,1.))
	axes.z.x=p.y-floor_y
	put(batch,p,axes,Color(tone,minf(1.,alpha)),Color(id,age,heat,(4. if batch==low else 1.)+turn))

func jet(a:Vector3,b:Vector3,w:float,id:float,t:float,opacity:float,heat:float):
	if opacity<.015:return
	var span=b-a
	var axes=Basis(span,Vector3.UP*w,Vector3.BACK)
	put(clouds,(a+b)*.5,axes,Color(DARK,opacity),Color(id,t,heat,-1.))

func glow(p:Vector3,size:float,alpha:float,white:float,clearance=1.):
	if alpha<.009:return
	put(lights,p,Basis.IDENTITY.scaled(Vector3(size,clearance,1.)),Color.WHITE,Color(alpha,white*2.,0.,white))

func spark(a:Vector3,b:Vector3,w:float,alpha:float,white:float):
	if alpha<.015:return
	put(lights,(a+b)*.5,Basis(b-a,Vector3.UP,Vector3.BACK),Color.WHITE,Color(alpha,w,1.,white))

func shadow(s,p:Vector3,size:float,opacity:float):
	if opacity<.01:return
	var at=Vector2(p.x,p.z)
	var y=s.site.ground(at)
	var dx=(s.site.ground(at+Vector2(.35,0.))-y)/.35
	var dz=(s.site.ground(at+Vector2(0.,.35))-y)/.35
	var basis=Basis(Vector3(1.,dx,0.)*size,Vector3(0.,dz*.78,.78)*size,Vector3.UP)
	put(low,Vector3(p.x,y+.058,p.z),basis,Color(.069,.047,.034,opacity),Color(.0,.0,.0,-2.))

func wreck(p:Vector3,age:float):
	if age<.0:return
	# The continuing exhaust column is carried away in the smoke field.
	for i in 3:
		var t=fposmod(age*1.13-i*.333,1.)
		if t>age*1.13:continue
		var q=p+Vector3(sin(6.*t+i)*.38,t*1.35,cos(i*14.)*.42)
		roll(clouds,q,1.31+t,1.66+t,DARK,1.-t*t,i+.4,t,1.14*(1.-t),.32*sin(i+t*9.))
	glow(p,4.21,.23+.08*sin(age*12.),.09)

func spray(b:Burst,t:float,k:float):
	# The flash is brief on water. Bright, narrow jets collapse under
	# gravity while the lower veil keeps drifting in the smoke field.
	var flash=1.-smoothstep(.018,.14,t)
	glow(b.source+Vector3.UP*.36*k,7.2*k,flash,.87,b.source.y-b.ground+.36*k)
	if t>1.21:return
	var fade=1.-smoothstep(.26,1.21,t)
	var rise=1.-exp(-7.*t)
	for i in (7 if thin else 14):
		var a=b.phase+i*2.41
		var h=.5+.48*cos(a*17.)
		var axis=Vector3(cos(a),0.,sin(a))
		var launch=(axis*(3.47-2.21*h)+Vector3.UP*(1.83+5.42*h))*k
		var foot=b.source+axis*k*t
		var tip=b.source+launch*rise-Vector3.UP*t*t*6.2
		if tip.y<=b.ground:continue
		var span=tip-foot
		var w=k*(.42+.71*t+.43*h)
		var shape=Basis(span,Vector3.UP*w,Vector3.BACK)
		var id=i%3+.45+.41*cos(a*13.)
		put(clouds,(foot+tip)*.5,shape,Color(.77,.86,.89,fade),Color(id,t,.0,-1.))
		roll(clouds,tip,w,w*1.36,earth,fade*.53,id,t)
		if not thin:put(grit,b.source,Basis(launch,Vector3.UP,Vector3.BACK),Color.WHITE,Color(t,k,a,1.))

func eject(s,b:Burst,t:float,k:float):
	var hot=1.-smoothstep(.04,BURN[b.kind],t)
	var center=b.source
	var up=Vector3.UP
	var rise=1.-exp(-t*7.7)
	var debris=1.-smoothstep(.17,.63,t)
	var ground_scale=1.-smoothstep(.65,2.5,b.source.y-b.ground)
	# A shallow, broken wave of displaced soil. Each sector stalls separately.
	for i in (6 if thin else 12):
		var a=b.phase+2.4*i
		var d=Vector3(cos(a),.0,sin(a))
		var reach=k*(2.87+1.56*cos(a*13.))*(1.-exp(-t*6.1))
		var p=center+d*reach
		p.y=s.site.ground(Vector2(p.x,p.z))+.31+k*t*.5
		var w=k*(1.36+3.06*rise+1.05*sin(12.*a))
		var density=ground_scale*.69*(1.-smoothstep(.15,.94,t))
		roll(low,p,w,w*(.76+.22*rise),earth.darkened(.38),density,3.49+.46*sin(a),t,.51*hot,-.27*cos(a+t*3.),p.y-.31-k*t*.5)
	if debris>.01:
		# Soil fingers, carried by the impulse, separate from the smoke head.
		for i in (7 if thin else 12):
			var a=b.phase*2.1+i*2.37+.35*sin(i*11.)+.23*cos(i*4.+b.phase)
			var d=Vector3(cos(a),.0,sin(a))
			var steep=.5+.49*sin(a*19.+i*3.7)
			var spread=(4.7-3.12*steep)*(.96+.36*sin(a*8.))
			var apex=(1.12+steep*5.13)*(1.08+.29*cos(a*12.))
			if b.kind==Arms.MORTAR:
				spread*=.81
				apex*=1.26
			elif b.kind==GRENADE:apex*=.68
			var dir=d*spread+up*apex
			dir+=Vector3(cos(b.phase),0.,sin(b.phase))*.79
			if not thin:
				put(grit,center,Basis(dir*k,up,Vector3.BACK),Color.WHITE,Color(t,k,a,.0))
			var tip=center+k*(dir*(1.-exp(-t*10.))-up*t*t*4.84)
			var thick=k*(.94+.59*steep+2.76*t)*(.91+.25*cos(7.*a))
			var foot=center.lerp(tip,.52*t)
			var heat=hot*(.27+.74*absf(cos(a*16.)))*(1.-smoothstep(.08,.34,t))
			var seed0=i%3+.48+.46*sin(a*5.)
			jet(foot,tip+dir*.07*k,thick,seed0,t,debris*.8,heat)
			var side=d.cross(up)
			# The jet breaks into a narrowing line of turbulent lobes.
			for j in (1 if thin else 3):
				var u=.54+.158*j+.07*cos(a*8.+j)
				var pos=foot.lerp(tip,u)+side*thick*.22*sin(a*11.+j*4.6)
				var w=thick*(.86-.17*j+.15*sin(j*3.+5.*a))
				roll(clouds,pos,w,w*(1.08+.35*cos(7.*a)),DARK,debris*.96,seed0,t,heat*(1.-u*.42),.53*sin(a*3.+t*2.),b.ground)
			if t<.32:
				spark(center.lerp(tip,.21),tip,thick*.37,.51*hot*(1.-smoothstep(.052,.24,t)),.27)
			if not thin:
				var r=side*k*(.33+.21*sin(a*6.))*(1.+t)
				jet(center,tip+r,thick*.35,3.99-seed0,t,debris*.47,heat*.66)
				jet(center,tip-r,thick*.21,3.99-seed0,t,debris*.55,heat*.92)
	# Expanding luminous pockets curl upward and cool from the outside in.
	var life=BURN[b.kind]
	for i in (7 if thin else 11):
		var a=i*2.4+b.phase*3.1
		var d=Vector3(cos(a),.0,sin(a))
		var u=(.72+.37*cos(a*5.))
		var w=k*(.57+(1.32+.51*sin(a*11.))*rise+1.77*t)
		var reach=rise*(1.02+1.79*u)
		var p=center+k*(d*reach+up*(rise*(1.08+.96*cos(a*8.))+t*1.74))
		var fire=1.-smoothstep(life*.19,life*(.91+.39*u),t)
		if b.kind==Arms.MORTAR:fire*=.79
		var opacity=1.-smoothstep(life*.54,life+.48,t)
		var width=w*(1.16-.36*u)
		roll(clouds,p,width,w*(.91+.64*u),DARK,opacity,i%3+.49+.48*sin(a),t,fire*(.91+.33*sin(a*4.)),.67*sin(a+t*3.4),s.site.ground(Vector2(p.x,p.z)))
	if hot>.01:
		var p=center+up*(.31+rise+t)*k
		var w=k*(.87+rise*1.92)
		var white=1.-smoothstep(.041,.153,t)
		# A brief common ignition splits into pockets instead of a bright
		# round sprite obscuring the cooler soot as it overtakes the flame.
		roll(clouds,p,w*1.24,w*.84,DARK,hot*(.49+white*.51),1.71,t,hot*(1.03+.24*white),.0,b.ground)
		var height=p.y-b.ground
		glow(p,k*(10.2+rise*6.37),hot*(.22+white*.78),white*.64,height)
		glow(p,w*1.87,hot*(.18+.56*white),white*.94,height)

func fragments(view,b:Burst,t:float,k:float):
	var chips=view.bursts.fire.chips
	var n=chips.visible_instance_count
	var end=1.-smoothstep(1.47,2.24,t)
	for i in (25 if thin else 93):
		var h=hash(Vector2i(i,int(b.phase*4096.)))
		var a=b.phase+(h&1023)*.006136
		var d=Vector3(cos(a),.0,sin(a))
		var fast=((h>>10)&63)/63.
		var high=((h>>16)&63)/63.
		var grain=((h>>22)&63)/63.
		var velocity=(d*(2.71+7.31*fast)+Vector3.UP*(1.96+9.57*high))*k
		# Incandescent splinters flare at the start, decelerate and go dark.
		if i%2==0 and t<.59:
			var life=.13+.37*grain
			var alpha=1.-smoothstep(.07,life,t)
			var travel=velocity*(1.-exp(-6.*t))*.79
			var head=b.source+travel-Vector3.UP*5.6*t*t
			var tail=head-travel*minf(.85,(.012+.041*grain)/t)
			spark(tail,head,(.083+.15*fast)*k,alpha*.91,.06+.56*alpha)
		if n>=chips.instance_count:continue
		var pos=b.source+velocity*t-Vector3.UP*5.8*t*t
		if pos.y<b.ground and pos.y<view.model.site.ground(Vector2(pos.x,pos.z)):continue
		var r=k*(.024+.088*grain*grain)*end
		var spin=Basis(Vector3.UP,a)*Basis(Vector3.RIGHT,t*(6.+high*13.)+i)
		chips.set_instance_transform(n,Transform3D(spin.scaled_local(Vector3(r*.72,r,r*1.69)),pos))
		chips.set_instance_color(n,DARK.lerp(earth,grain*.79))
		n+=1
	chips.visible_instance_count=n

func sync(view):
	var s=view.model
	lit=0
	for i in range(impulses.size()-1,-1,-1):
		var b:Burst=impulses[i]
		# Frame skips can deliver several events together. Guarantee a
		# visible onset without replaying the impulse on paused redraws.
		if b.fresh:
			b.born=maxf(b.born,view.battle_time-.038)
			b.fresh=false
		var t=maxf(.0,view.battle_time-b.born)
		if t>2.54:
			impulses.remove_at(i)
			continue
		var p=Vector2(b.source.x,b.source.z)
		if p.distance_to(view.focus)>view.last_radius+14.:continue
		var k:float=SCALE[b.kind]
		var thaw=b.surface==s.air.Surface.SNOW and not view.season.winter
		earth=SmokeView.PALE[s.air.Surface.LOAM if thaw else b.surface]
		if b.surface==s.air.Surface.SURF:
			spray(b,t+.033,k)
			continue
		bounce(b,t,k)
		# Give the first displayed frame some radius even on an exact tick.
		if t<maxf(1.28,BURN[b.kind]+.54):eject(s,b,t+.033,k)
		if t<2.24:fragments(view,b,t+.033,k)
	for i in range(lit,flashes.size()):flashes[i].visible=false
	view.haze.illuminate(flashes[0] if lit else null)
