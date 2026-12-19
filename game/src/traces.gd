extends Node3D
## Short-lived cosmetic tracks around the camera. No scene nodes per boot.
## The pressure texture repeats every 32 m; only one 30 m circle is written.
const COUNT=384
const Water=preload("res://src/runoff.gd")
const SIZE=128
const LIFE=6.7
var seen={}
var prints=[]
var steps=0
var batch=MultiMesh.new()
var used=0
var material=ShaderMaterial.new()
var dirt=PackedByteArray()
var imprint=Image.new()
var pressure=ImageTexture.new()
var last_update=-1.
var now=0.
var center=Vector2.ZERO
var write=false
var amount=1.
var dust=[]
var quality=true
var noise=preload("res://assets/mottle.png")
var earth=preload("res://assets/earth.jpg")

func _ready():
	dirt.resize(SIZE*SIZE)
	imprint.set_data(SIZE,SIZE,false,Image.FORMAT_L8,dirt)
	pressure.set_image(imprint)
	var node=MultiMeshInstance3D.new()
	var base=PlaneMesh.new()
	base.size=Vector2.ONE
	batch.mesh=base
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=true
	batch.instance_count=COUNT+640
	batch.visible_instance_count=0
	batch.custom_aabb=AABB(Vector3(-154.,-2.,-120.),Vector3(310.,8.,241.))
	node.multimesh=batch
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material.shader=preload("res://src/traces.gdshader")
	material.set_shader_parameter("grain",noise)
	material.set_shader_parameter("earth",earth)
	node.material_override=material
	add_child(node)
	visible=false

func reset():
	seen.clear()
	prints.clear()
	dust.clear()
	steps=0
	used=0
	last_update=-1.
	batch.visible_instance_count=0
	dirt.fill(0)
	flush()
	visible=false

func flush():
	imprint.set_data(SIZE,SIZE,false,Image.FORMAT_L8,dirt)
	pressure.update(imprint)

func begin(t:float,focus:Vector2,zoom:float,low:bool):
	now=t
	center=focus
	quality=not low
	amount=1.-smoothstep(8.,18.,zoom)
	visible=amount>.001
	if not visible:return
	used=0
	material.set_shader_parameter("strength",amount)
	write=absf(now-last_update)>.069 or last_update<0.
	if write:
		last_update=now
		dirt.fill(0)
	while not prints.is_empty() and now-prints[0].w>LIFE:prints.pop_front()
	while prints.size()>COUNT:prints.pop_front()

func quad(at:Vector2,angle:float,x:float,z:float,opacity:float,mode:int):
	if opacity<.007 or used>=COUNT+640:return
	var tr=Transform3D(Basis(Vector3.UP,-angle).scaled_local(Vector3(x,1.,z)),Vector3(at.x,.012+.002*mode,at.y))
	batch.set_instance_transform(used,tr)
	batch.set_instance_custom_data(used,Color(float(mode),opacity,0.,0.))
	used+=1

func press(p:Vector2,weight:float):
	if not write:return
	var x=roundi(p.x*4.-.5)
	var y=roundi(p.y*4.-.5)
	for b in range(y-1,y+2):
		for a in range(x-1,x+2):
			var k=posmod(a,SIZE)+SIZE*posmod(b,SIZE)
			var dx=p.x*4.-a-.5
			var dz=p.y*4.-b-.5
			var v=roundi(weight*maxf(0.,1.26-.603*(dx*dx+dz*dz))*255.)
			dirt[k]=maxi(dirt[k],mini(255,v))

func new_print(key:int,plant:Vector4,cycle:float,pace:float):
	if plant.w<0. or cycle<plant.w or cycle>plant.w+.388:return
	if seen.get(key,-1)==int(plant.w):return
	seen[key]=int(plant.w)
	var spot=Vector2(plant.x,plant.y)
	if Water.wet(spot):
		if dust.size()<12:dust.append(Vector4(spot.x,spot.y,plant.z,pace))
		return
	prints.append(Vector4(spot.x,spot.y,plant.z,now))
	steps+=1
	if quality and spot.distance_squared_to(center)<67. and pace>.15 and dust.size()<7:
		dust.append(Vector4(spot.x,spot.y,plant.z,pace))

func person(m,p:Vector2,angle:float,width:float,pose:Vector4,move:Vector3,stride:float,id:int,down:float):
	if m.on_bed:return
	var prone=maxf(smoothstep(.04,.97,pose.y),down)
	var walk=move.x
	var dir=Vector2.from_angle(angle)
	# Broad, soft body shadow with a smaller shadow at each contact.
	var tall=1.-.29*pose.x-.11*pose.z-.71*prone
	var shift=Vector2(-.524,-.65)*tall+dir*(.17*move.y-.11*pose.x)
	var mid=p+shift
	quad(mid,shift.angle(),clampf(shift.length()*2.13+.47,.77,2.52),.87,.29*(1.-prone),0)
	quad(p,angle,.95+prone*2.7,.74+prone*.37,.24+.19*prone,0)
	if prone>.08:
		press(p,prone)
		press(p+dir*.52,prone)
		press(p-dir*.48,prone)
		if prone>.72:
			# Forearm and knee pressures alternate, including on the dry grass.
			var lateral=Vector2(-dir.y,dir.x)
			for k in 2:
				var side0=1. if k==0 else -1.
				var cycle0=fposmod(stride/TAU+k*.5,1.)
				var pull=1.-smoothstep(.37,.58,cycle0)
				var hand=p+width*(dir*(.967-.887*minf(cycle0,.52))+lateral*(.3*side0))
				var knee=p+width*(dir*(-.222-.42*minf(cycle0,.52))-lateral*(.324*side0))
				var load0=lerpf(.51,pull,move.x)*(1.-down)
				press(hand,load0*.8)
				press(knee,load0*.75)
				quad(hand,angle,.51,.28,load0*.52,0)
				quad(knee,angle,.63,.36,load0*.47,0)
			return
	for i in 2:
		var side=1. if i==0 else -1.
		var plant=m.right_plant if i==0 else m.left_plant
		var cycle=stride/TAU+i*.5
		var progress=fposmod(cycle,1.)
		var contact=lerpf(.615,.372,move.y)
		var weight=1.-smoothstep(contact,contact+.18,progress)*(1.-smoothstep(.86,1.,progress))*walk
		var angle0=angle+.096*side
		var q=p+Vector2(-.085*side,side*.138).rotated(angle)*width
		if m.settle>.88 and pose.x<.42:
			var planted=m.rest_r if i==0 else m.rest_l
			q=Vector2(planted.x,planted.y)
			angle0=planted.z
			weight=1.-maxf(.0,planted.w)
		elif walk>.4 and plant.w>=0. and cycle>=plant.w and cycle-plant.w<contact+.132:
			q=q.lerp(Vector2(plant.x,plant.y),smoothstep(.0,.89,walk))
			angle0=lerp_angle(angle0,plant.z,walk)
		elif walk>.5:
			weight*=1.-walk
		q=q.lerp(p+Vector2(.394 if i==0 else -.421,side*.16).rotated(angle)*width,pose.x)
		if walk>.52 and pose.x<.42 and prone<.12 and down<.07:
			new_print(2*id+i,plant,cycle,move.y)
		press(q,weight*(1.-prone))
		quad(q+.047*dir,angle0,.71,.39,weight*.58*(1.-prone),0)

func finish():
	if not visible:return
	for mark in prints:
		var p=Vector2(mark.x,mark.y)
		if p.distance_squared_to(center)>210.:continue
		var time=maxf(.0,now-mark.w)
		if time<1.65:press(p,.68*(1.-smoothstep(.0,1.65,time)))
		var fade=(1.-smoothstep(2.1,LIFE,time))
		quad(p+Vector2.from_angle(mark.z)*.056,mark.z,.434,.217,fade,1)
	batch.visible_instance_count=used
	if write:flush()
