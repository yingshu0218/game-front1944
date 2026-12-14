extends Node3D
## Presentation time is separate from the battle. Only the light blend advances
## on a deliberate change while paused. Physics, drops and footprints stay put.
const NAMES=["斜阳","阴雨","晨雾"]
const COLD=["冬阳","飞雪","寒雾"]
const FROST_AMBIENT=[Color("b1c8ec"),Color("c6d4e8"),Color("ced8e2")]
const FROST_SUN=[Color("ffe2be"),Color("dae7ff"),Color("ffeed3")]
const FROST_SKY=[Color("c3cfda"),Color("99acbf"),Color("d4dce1")]
var winter=true
func title():
	return COLD[pick] if winter else NAMES[pick]

const STYLES=[Vector3.RIGHT,Vector3.UP,Vector3.BACK]
const AMBIENT=[Color("bfcede"),Color("b3c9df"),Color("c2d1d2")]
const SUNLIGHT=[Color("ffce91"),Color("c9def3"),Color("ffe7bf")]
const SKY=[Color("e3cb9d"),Color("899ca7"),Color("ced5cb")]
const DRIFT=Vector2(-1.,.34)
var pick=0
var weights=Vector3.RIGHT
var last=Vector3.ZERO
var storm=ShaderMaterial.new()
var drops=MultiMesh.new()
var mist=MultiMesh.new()
var cloud=ShaderMaterial.new()
var glow=Vector4.ZERO
var before_low=false
var timer=0.
var cloud_time=0.
var clear_time=0.

func _ready():
	var rng=RandomNumberGenerator.new()
	rng.seed=121289
	var node=MultiMeshInstance3D.new()
	drops.mesh=QuadMesh.new()
	drops.transform_format=MultiMesh.TRANSFORM_3D
	drops.use_custom_data=true
	drops.instance_count=2700
	drops.custom_aabb=AABB(Vector3(-330,-64,-330),Vector3(660,128,660))
	for j in drops.instance_count:
		drops.set_instance_transform(j,Transform3D.IDENTITY)
		drops.set_instance_custom_data(j,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	storm.shader=preload("res://src/air.gdshader")
	node.multimesh=drops
	node.material_override=storm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var veil=MultiMeshInstance3D.new()
	mist.mesh=QuadMesh.new()
	mist.transform_format=MultiMesh.TRANSFORM_3D
	mist.use_custom_data=true
	mist.instance_count=124
	mist.custom_aabb=drops.custom_aabb
	for j in mist.instance_count:
		var p=Vector3(rng.randf_range(-143.,143.),rng.randf_range(.43,3.8),rng.randf_range(-110.,110.))
		mist.set_instance_transform(j,Transform3D(Basis.IDENTITY,p))
		mist.set_instance_custom_data(j,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	cloud.shader=preload("res://src/fog_bank.gdshader")
	cloud.set_shader_parameter("grain",preload("res://assets/mottle.png"))
	veil.multimesh=mist
	veil.material_override=cloud
	veil.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(veil)

func color(set0):
	return set0[0]*weights.x+set0[1]*weights.y+set0[2]*weights.z

func choose(i:int,immediate=false):
	pick=posmod(i,3)
	if immediate:weights=STYLES[pick]

func reset():
	timer=0.
	cloud_time=0.
	clear_time=0.
	glow=Vector4.ZERO
	last=Vector3.ZERO

func flash(p,scale):
	if scale<=glow.w:return
	glow=Vector4(p.x,p.y,3.2+scale*5.7,scale)

func step(dt):
	timer+=dt
	cloud_time+=dt*(1.-.39*weights.z)
	clear_time+=dt
	if glow.w>0.:glow.w=move_toward(glow.w,0.,dt*2.9)

func apply(view,dt:float):
	if weights!=STYLES[pick]:
		weights=weights.move_toward(STYLES[pick],dt*.787)
	var env=view.env
	var light=view.sun
	var z=view.zoom
	var intimacy=1.-smoothstep(6.,26.,z)
	var weather_changed=last!=weights or before_low!=view.lite
	var filming=view.actor and ((view.lens and z<3.65) or view.rehearsing)
	var zoom_factor=1.-smoothstep(4.,101.,z)
	var fog=weights.z
	var rain=weights.y
	if weather_changed:
		last=weights
		before_low=view.lite
		env.ambient_light_color=color(FROST_AMBIENT if winter else AMBIENT)
		env.background_color=color(FROST_SKY if winter else SKY)
		env.fog_light_color=color(FROST_SKY if winter else SKY)
		light.light_color=color(FROST_SUN if winter else SUNLIGHT)
		light.shadow_opacity=weights.dot(Vector3(.85,.34,.52))
		light.rotation_degrees=Vector3(-31. if winter else -37.-12.*rain-4.*fog,38.,0.)
		env.adjustment_saturation=weights.dot(Vector3(.793,.737,.694)) if winter else weights.dot(Vector3(.759,.713,.762))
		env.adjustment_contrast=weights.dot(Vector3(1.095,1.083,1.051)) if winter else weights.dot(Vector3(1.087,1.065,1.058))
		view.soil_mat.set_shader_parameter("skies",weights)
		view.meadow.shader.set_shader_parameter("rain",rain)
		for batch in view.cutaways:batch.set_shader_parameter("skies",weights)
		for actors in [view.ranks,view.marchers]:
			actors.mat.set_shader_parameter("weather",weights)
			actors.distant.set_shader_parameter("weather",weights)
	light.light_energy=weights.dot(Vector3(.723,.423,.498) if winter else Vector3(.753,.412,.532))+.027*intimacy
	env.ambient_light_energy=weights.dot(Vector3(.598,.732,.758) if winter else Vector3(.556,.732,.694))+.032*intimacy
	env.fog_density=.884 if winter else .811
	env.fog_depth_curve=1.28-.31*fog
	var field_size=lerpf(1.,.66,zoom_factor)
	if view.menu:
		env.fog_depth_begin=168.-fog*4.
		env.fog_depth_end=weights.dot(Vector3(265.,246.,229.))
	elif filming:
		env.fog_depth_begin=186.27
		env.fog_depth_end=weights.dot(Vector3(209.,205.,201.))
	else:
		env.fog_depth_begin=185.-fog*(6.+.062*z)-rain*3.
		env.fog_depth_end=185.+weights.dot(Vector3(127.,74.,49.) if winter else Vector3(149.,99.,57.))*field_size+smoothstep(84.,225.,z)*72.
	# Foreground motes and rain ribbons share a single camera-relative box.
	var height_scale=clampf(z*.57,3.91,36.)
	var span=maxf(4.5,z)
	var count=roundi(lerpf(158.,2650.,smoothstep(4.,47.,z))*lerpf(.68,1.,rain))
	if winter:count=roundi(lerpf(331.,2650.,smoothstep(3.,41.,z))*lerpf(.25,1.,rain))
	if view.lite:count=int(count*.63)
	drops.visible_instance_count=count if z<147. else 0
	mist.visible_instance_count=mist.instance_count if fog+rain>.017 and z>4. else 0
	storm.set_shader_parameter("time_local",timer)
	storm.set_shader_parameter("stand",Vector3(view.focus.x,height_scale,view.focus.y))
	storm.set_shader_parameter("span",span)
	storm.set_shader_parameter("aspect",maxf(1.1,get_viewport().get_visible_rect().size.aspect()))
	storm.set_shader_parameter("sky",weights)
	cloud.set_shader_parameter("time_local",cloud_time)
	cloud.set_shader_parameter("sky",weights)
	cloud.set_shader_parameter("focus",view.focus)
	view.soil_mat.set_shader_parameter("glow",glow)
	for batch in view.cutaways:
		batch.set_shader_parameter("glow",glow)
		batch.set_shader_parameter("breeze",cloud_time)
