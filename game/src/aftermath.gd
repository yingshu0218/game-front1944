extends Node3D
## Cosmetic particles only. All positions are in the same space as the scenery.
const FIRES=[Vector3(-8.1,.69,-10.65),Vector3(-35.,1.24,-66.1),Vector3(6.6,.6,73.),Vector3(15.7,.51,11.38)]
const STRENGTH=[1.,.818,.93,.58]
const MAX_CLODS=290
var veil=ShaderMaterial.new()
var plumes=MultiMesh.new()
var debris=MultiMesh.new()
var rng=RandomNumberGenerator.new()
var active=[]
var near_fire=100.
const LIMIT=240
var flash_batch=MultiMesh.new()
var flash_mat=ShaderMaterial.new()
var phase=0.
var ticket=0
var remaining=0.
func transient(pos:Vector3,low:bool):
	var count=30 if low else 60
	for i in count:
		var j=ticket%LIMIT
		flash_batch.set_instance_transform(j,Transform3D(Basis.IDENTITY,pos))
		flash_batch.set_instance_custom_data(j,Color(phase, fposmod((i+ticket*.037)*.61803,1.),0. if i<count*.59 else .45 if i<count*.82 else .95,.88+sin(ticket*.77)*.28))
		ticket+=1
	remaining=2.31
	flash_batch.visible_instance_count=mini(ticket,LIMIT)
func attach(batch):
	var node=MultiMeshInstance3D.new()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.multimesh=batch
	batch.custom_aabb=AABB(Vector3(-386,-30,-235),Vector3(621,135,470))
	add_child(node)
func _ready():
	rng.seed=21073
	veil.shader=preload("res://src/plume.gdshader")
	veil.set_shader_parameter("flecks",preload("res://assets/mottle.png"))
	plumes.mesh=QuadMesh.new()
	plumes.mesh.material=veil
	plumes.transform_format=MultiMesh.TRANSFORM_3D
	plumes.use_custom_data=true
	plumes.instance_count=FIRES.size()*54
	var slot=0
	for k in 54:
		for i in FIRES.size():
			var phase=(k+.1*i)/[24.,10.,20.][0 if k<24 else 1 if k<34 else 2]
			plumes.set_instance_transform(slot,Transform3D(Basis.IDENTITY,FIRES[i]))
			plumes.set_instance_custom_data(slot,Color(phase,rng.randf(),.01 if k<24 else .55 if k<34 else .99,STRENGTH[i]))
			slot+=1
	attach(plumes)
	debris.mesh=BoxMesh.new()
	var material=StandardMaterial3D.new()
	material.vertex_color_use_as_albedo=true
	material.roughness=1.
	debris.mesh.material=material
	debris.transform_format=MultiMesh.TRANSFORM_3D
	debris.use_colors=true
	debris.instance_count=MAX_CLODS
	debris.visible_instance_count=0
	attach(debris)
	flash_mat.shader=preload("res://src/cinders.gdshader")
	flash_mat.set_shader_parameter("flecks",preload("res://assets/mottle.png"))
	flash_batch.mesh=QuadMesh.new()
	flash_batch.mesh.material=flash_mat
	flash_batch.transform_format=MultiMesh.TRANSFORM_3D
	flash_batch.use_custom_data=true
	flash_batch.instance_count=LIMIT
	flash_batch.visible_instance_count=0
	attach(flash_batch)

func reset():
	ticket=0
	phase=0.
	remaining=0.
	flash_batch.visible_instance_count=0
	flash_mat.set_shader_parameter("clock",phase)
	active.clear()
	debris.visible_instance_count=0
	rng.seed=82472

func scatter(p,heavy,wet,low):
	if heavy:transient(p,low)
	var num=(38 if heavy else 9)
	if low:num=ceili(num*.5)
	for i in mini(num,MAX_CLODS-active.size()):
		var dx=Vector2.from_angle(rng.randf_range(-PI,PI))
		var v=Vector3(dx.x,rng.randf_range(.52,3.8),dx.y)*rng.randf_range(1.53,4.1)
		var pos=p+Vector3(dx.x,.36,dx.y)*rng.randf_range(.24,.91)
		var sz=rng.randf_range(.046,.218)
		var color=Color("614532").lerp(Color("281f16"),rng.randf())
		if wet and i%2==1:
			color=Color("b1c8cc")
			sz*=.61
		if not heavy:
			sz*=.57
			v*=.54
		active.append([pos,v,sz,color,rng.randf_range(-3.,3.),0.,rng.randf_range(1.1,2.14),false])

func step(dt):
	phase+=dt
	remaining=maxf(0.,remaining-dt)
	if remaining<=0.:
		flash_batch.visible_instance_count=0
		ticket=0
	else:flash_mat.set_shader_parameter("clock",phase)
	var j=0
	for k in range(active.size()-1,-1,-1):
		var a=active[k]
		a[5]+=dt
		if a[5]>a[6]:
			active.remove_at(k)
			continue
		a[1].y-=14.5*dt
		a[0]+=a[1]*dt
		if a[0].y<a[2]*.49:
			a[0].y=a[2]*.49
			a[1]*=Vector3(.44,-.217,.44) if not a[7] else Vector3.ZERO
			a[7]=true
		if not a[7]:a[4]+=dt*13.
		var size=a[2]*(1.-smoothstep(.79,1.,a[5]/a[6]))
		var basis=Basis(Vector3(.57735,.57735,.57735),a[4]).scaled(Vector3(1.05,.78,.62)*size)
		debris.set_instance_transform(j,Transform3D(basis,a[0]))
		debris.set_instance_color(j,a[3])
		j+=1
	debris.visible_instance_count=j

func update_view(view):
	near_fire=100.
	if view.model and view.model.scenario!=view.model.VILLAGE:
		plumes.visible_instance_count=0
		return
	for p in FIRES:near_fire=minf(near_fire,Vector2(p.x,p.z).distance_to(view.focus))
	plumes.visible_instance_count=(34 if view.lite else 54)*FIRES.size() if near_fire<view.zoom*1.78+29. else 0
	veil.set_shader_parameter("time_field",view.skies.timer)
	if view.model:veil.set_shader_parameter("wind",view.model.air.wind)
	veil.set_shader_parameter("shower",view.skies.weights.y)
	veil.set_shader_parameter("fade",.087+.913*smoothstep(1.58,6.,view.zoom))
