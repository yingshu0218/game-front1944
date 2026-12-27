extends Node3D
## World-space blast rendering. Never feeds back into combat, visibility or RNG.
## The short impulse only starts from an observed event. Longer smoke is drawn
## separately from visible Dust records, including after a perspective change.
const Arms=preload("res://src/battle_support.gd")
const GRENADE=0
const LIMIT=16
const SCALE=[.48,0.,.83,1.,1.34]
const BURN=[.22,0.,.34,.46,1.1]
const DARK=Color("37302b")
const ASH=Color("968d82")
const SMOKE=preload("res://src/billow.gdshader")
const LIGHT=preload("res://src/blast_light.gdshader")
var low:MultiMesh
var clouds:MultiMesh
var lights:MultiMesh
var grit:MultiMesh
var impulses=[]
var thin=false
var earth:Color

class Burst:
	var source:Vector3
	var ground:float
	var born:float
	var kind:int
	var phase:float
	var fresh=true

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
	batch.custom_aabb=AABB(Vector3(-200,-20,-135),Vector3(400,90,270))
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

func reset():
	impulses.clear()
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
	earth=Color("aa9073")
	if view.season.winter:earth=Color("cacaca")
	elif view.coast.visible:earth=Color("d1b792")

func erupt(view,p:Vector2,y:float,tick:int,kind:int):
	var b=Burst.new()
	b.ground=view.model.site.ground(p)
	b.source=view.point(p,maxf(b.ground+.13,y))
	b.kind=kind
	b.phase=(hash(Vector3i(roundi(p.x*13.),roundi(p.y*13.),tick+kind))&4095)*.001534
	b.born=(tick-1)*view.model.STEP
	if impulses.size()>=LIMIT:impulses.pop_front()
	impulses.append(b)
	view.skies.flash(p,.94*SCALE[kind])

func put(batch:MultiMesh,at:Vector3,axes:Basis,col:Color,data:Color):
	var n=batch.visible_instance_count
	if n>=batch.instance_count:return
	batch.set_instance_transform(n,Transform3D(axes,at))
	if batch.use_colors:batch.set_instance_color(n,col)
	batch.set_instance_custom_data(n,data)
	batch.visible_instance_count=n+1

func roll(batch:MultiMesh,p:Vector3,w:float,h:float,tone:Color,alpha:float,id:float,age:float,heat=.0,turn=.0):
	if alpha<.014 or w<.035:return
	var axes=Basis.IDENTITY.scaled(Vector3(w,h,1.))
	put(batch,p,axes,Color(tone,minf(1.,alpha)),Color(id,age,heat,(4. if batch==low else 1.)+turn))

func jet(a:Vector3,b:Vector3,w:float,id:float,t:float,opacity:float,heat:float):
	if opacity<.015:return
	var span=b-a
	var axes=Basis(span,Vector3.UP*w,Vector3.BACK)
	put(clouds,(a+b)*.5,axes,Color(DARK,opacity),Color(id,t,heat,-1.))

func glow(p:Vector3,size:float,alpha:float,white:float):
	if alpha<.009:return
	put(lights,p,Basis.IDENTITY.scaled(Vector3.ONE*size),Color.WHITE,Color(alpha,white*2.,0.,white))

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

# The footprint follows the same wind and dispersal clock used by sight lines.
# The turbulent head rises faster than the ground-hugging skirt.
func column(s,origin:Vector2,height:float,wind:Vector2,age:float,life:float,strength:float,oil:bool):
	if age<.045:return
	var t=age/life
	var fade=(1.-smoothstep(.35,1.,t))*smoothstep(.045,.39,age)
	if fade<.015:return
	var drift=Vector3(wind.x,.0,wind.y)*age*.92
	var base=Vector3(origin.x,height,origin.y)+drift
	var phase=origin.dot(Vector2(.71,.29))
	var reach=strength*(1.-exp(-age*3.3))
	var tone=Color("24201e") if oil else DARK
	tone=tone.lerp(ASH,smoothstep(.38,life,age)*(.44 if oil else .94))
	shadow(s,base+Vector3(.41,0.,.26)*reach,reach*2.94,.48*fade)
	for i in (5 if thin else 9):
		var a=i*2.4+phase
		var ring=Vector3(cos(a),.0,sin(a))
		var d=.56+.32*sin(a*19.+i*3.7)
		var p=base+ring*reach*d
		var w=reach*(1.03+.19*sin(a*9.)+.39*t)
		p.y=s.site.ground(Vector2(p.x,p.z))+.31+reach*(.05+.09*d)
		roll(low,p,w*1.46,w*1.28,earth.lerp(ASH,.46),.44*fade,3.+.49+.46*cos(a),age,.0,.38*sin(a+age))
	for i in (4 if thin else 8):
		var a=i*2.4+phase
		var tall=i%3==0
		var h=1.21+.36*cos(a*17.) if tall else .04+.46*absf(cos(a*5.))
		var lift=reach*h*(1.-exp(-age*1.63))
		var side=Vector3(cos(a),.0,sin(a))*reach*(.19 if tall else .54)
		var p=base+side+Vector3.UP*lift+drift*h*.24
		var w=reach*(1.02+.27*sin(a*7.)+.47*t)
		var shade=tone if tall else tone.lerp(earth,.19)
		var alpha=(.9 if tall else .68)*fade
		roll(clouds,p,w,w*(1.14 if tall else .92),shade,alpha,i%3+.49+.46*sin(a),age,.0,.37*sin(a+age*.91))

func wreck(p:Vector3,age:float,wind:Vector2):
	if age<.0:return
	for i in (6 if thin else 12):
		var t=fposmod(age*.241-i/12.*(2. if thin else 1.),1.)
		if t>age*.241:continue
		var drift=Vector3(wind.x,.0,wind.y)*t*4.2
		var q=p+Vector3(sin(i*16.+t*5.)*.48,t*7.2,cos(i*14.)*.48)+drift
		var w=1.36+3.18*t
		roll(clouds,q,w,w*1.31,Color("201e1e"),1.-t*t,i%3+.4,t*4.,1.14*(1.-smoothstep(.02,.24,t)),.27*sin(i+t*9.))
	glow(p,4.21,.23+.08*sin(age*12.),.09)

func eject(s,b:Burst,t:float,k:float):
	var hot=1.-smoothstep(.04,BURN[b.kind],t)
	var center=b.source
	var up=Vector3.UP
	var rise=1.-exp(-t*7.7)
	var debris=1.-smoothstep(.22,.74,t)
	var ground_scale=1.-smoothstep(.65,2.5,b.source.y-b.ground)
	# A shallow, broken wave of displaced soil. Each sector stalls separately.
	for i in (6 if thin else 12):
		var a=b.phase+2.4*i
		var d=Vector3(cos(a),.0,sin(a))
		var reach=k*(2.87+1.56*cos(a*13.))*(1.-exp(-t*6.1))
		var p=center+d*reach
		p.y=s.site.ground(Vector2(p.x,p.z))+.31+k*t*.5
		var w=k*(1.36+3.06*rise+1.05*sin(12.*a))
		var density=ground_scale*.68*(1.-smoothstep(.16,1.28,t))
		roll(low,p,w,w*(.76+.22*rise),earth.darkened(.17),density,3.49+.46*sin(a),t,.41*hot,-.27*cos(a+t*3.))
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
				roll(clouds,pos,w,w*(1.08+.35*cos(7.*a)),DARK,debris*.96,seed0,t,heat*(1.-u*.42),.53*sin(a*3.+t*2.))
			if t<.32:
				spark(center.lerp(tip,.12),tip,thick*.51,.94*hot*(1.-smoothstep(.075,.32,t)),.62)
			if not thin:
				var r=side*k*(.33+.21*sin(a*6.))*(1.+t)
				jet(center,tip+r,thick*.35,3.99-seed0,t,debris*.47,heat*.66)
				jet(center,tip-r,thick*.21,3.99-seed0,t,debris*.55,heat*.92)
	# Expanding luminous pockets curl upward and cool from the outside in.
	var life=BURN[b.kind]
	for i in (5 if thin else 9):
		var a=i*2.4+b.phase*3.1
		var d=Vector3(cos(a),.0,sin(a))
		var u=(.72+.37*cos(a*5.))
		var w=k*(.64+(1.49+.62*sin(a*11.))*rise+1.47*t)
		var p=center+k*(d*rise*1.78*u+up*(rise*u*1.27+t*1.81))
		var fire=1.-smoothstep(life*.17,life*(.84+.31*u),t)
		if b.kind==Arms.MORTAR:fire*=.8
		var opacity=1.-smoothstep(life*.56,life+.54,t)
		roll(clouds,p,w,w*(.91+.41*u),DARK,opacity,i%3+.49+.48*sin(a),t,fire*(.99+.37*sin(a*4.)),.57*sin(a+t*2.6))
	if hot>.01:
		var p=center+up*(rise+t)*k*.92
		var w=k*(1.16+rise*2.31)
		roll(clouds,p,w,w*.95,DARK,hot,1.71,t,hot*1.5)
		var white=1.-smoothstep(.025,.16,t)
		glow(p,k*(11.9+rise*7.44),hot*(.31+white*.53),white*.53)
		glow(p,w*1.64,hot*.42,white*.94)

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
			spark(tail,head,(.101+.18*fast)*k,alpha,.27+.55*alpha)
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
		if b.kind==GRENADE:
			column(s,p,b.source.y,Vector2(.76,-.32),t,2.54,1.67,false)
		# Give the first displayed frame some radius even on an exact tick.
		if t<maxf(1.28,BURN[b.kind]+.54):eject(s,b,t+.033,k)
		if t<2.24:fragments(view,b,t+.033,k)
