extends Node3D
## One draw batch for lingering smoke, with a separate budget from new flashes.
const Air=preload("res://src/smoke_field.gd")
const Surface=Air.Surface
const Layer=Air.Layer
const PALE=[Color("b39b7c"),Color("dcc08f"),Color("d3deea"),Color("bcbab5"),
	Color("b7946b"),Color("d8edf1"),Color("57504a"),Color("c9c4ba")]
const DEEP=[Color("48392e"),Color("806444"),Color("6d7780"),Color("696560"),
	Color("503728"),Color("b7cdd1"),Color("1e1c1a"),Color("88847d")]
const LIMIT=720
var mist=MultiMesh.new()
var material=ShaderMaterial.new()
var thin=false

func _ready():
	material.shader=preload("res://src/blast_smoke.gdshader")
	material.set_shader_parameter("billow",preload("res://assets/billow.png"))
	material.set_shader_parameter("flecks",preload("res://assets/mottle.png"))
	mist.mesh=QuadMesh.new()
	mist.mesh.size=Vector2.ONE
	mist.transform_format=MultiMesh.TRANSFORM_3D
	mist.use_custom_data=true
	mist.use_colors=true
	mist.instance_count=LIMIT
	mist.visible_instance_count=0
	mist.custom_aabb=AABB(Vector3(-200,-20,-135),Vector3(400,90,270))
	var batch=MultiMeshInstance3D.new()
	batch.multimesh=mist
	batch.material_override=material
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)

func seen(view,s,c)->bool:
	if view.vision.visible_at(s,c.at):return true
	# A dense bank can hide its own center. Only reveal an observed edge.
	for eye in view.vision.eyes:
		var near=c.at.move_toward(eye[1],c.radius)
		if s.Mind.in_view(eye[0],eye[1],near,eye[2]) and s.sight.observed(eye[1],near):return true
	return false

func draw(view,part:Air.Puff,clock:float,alpha:float):
	var n=mist.visible_instance_count
	if n>=LIMIT:return
	var t=(clock-part.born)/part.life
	if t<.0 or t>=1.:return
	var at=part.previous.lerp(part.at,alpha)
	var age=(clock-part.born)*view.model.STEP
	var kind=part.material
	if kind==Surface.SNOW and not view.season.winter:kind=Surface.LOAM
	var low=part.layer==Layer.SKIRT or part.layer==Layer.TRACK
	var stack=part.layer==Layer.STACK
	var dust=part.layer==Layer.TRACK
	var peak=part.layer==Layer.CROWN
	var stir=lerpf(part.old_stir,part.stir,alpha)
	var spin=lerpf(part.previous_spin,part.spin,alpha)
	var s=part.seed0
	var seed0=fract_seed(s)
	var swell=1.-exp(-age*3.18)
	var opacity=part.opacity*(1.-smoothstep(.37,.99,t))*(1.-.34*stir)
	var w=part.radius*(.19+.81*swell+.47*t)
	var h=w*(.87+.19*cos(4.*s))
	var fade=smoothstep(.07,.92,t)
	var tone=DEEP[kind].lerp(PALE[kind],.12+.74*fade)
	var mode=.0
	if low:
		w*=1.16+.31*stir
		h=w*(.69+.17*sin(s*5.))
		tone=PALE[kind].darkened(.13 if dust else .06)
		mode=-1.
		opacity*=smoothstep(.02,.34 if dust else .44,age)
	elif stack:
		w=part.radius*(.37+1.39*sqrt(t))
		h=w*1.16
		tone=DEEP[kind].lerp(PALE[kind],.44*t)
		mode=2.
		opacity*=smoothstep(.0,.49,age)
	elif part.layer==Layer.MUZZLE:
		mode=3.
		tone=PALE[kind]
		opacity*=smoothstep(.0,.19,age)
	else:
		opacity*=smoothstep(.04,.41 if peak else .31,age)
		if peak:
			h=w*(1.4+.19*sin(s*9.)-.46*t)
			mode=1.
		else:
			tone=tone.lerp(PALE[kind],.16)
		match kind:
			Surface.SAND:
				h*=.74
				w*=1.16
			Surface.SURF,Surface.SNOW:
				mode=3.
				opacity*=.92
				h*=1.48 if kind==Surface.SURF else .81
				tone=tone.lerp(PALE[kind],.42)
			Surface.MASONRY:
				h*=.87
				w*=1.12
			Surface.FUEL:
				mode=2.
				h*=1.28
	if view.skies.weights.y>.0 and not view.season.winter and kind in [Surface.SAND,Surface.LOAM]:
		tone=tone.darkened(.21*view.skies.weights.y)
		opacity*=1.-view.skies.weights.y*.38*t
	if opacity<.012:return
	# Basis columns carry width and roll, height, and the current in world XZ.
	# Don't rotate the wind with the player when orbiting the battlefield.
	var stretch=part.last_stretch.lerp(part.stretch,alpha)
	var axes=Basis(Vector3(w,spin,0.),Vector3(0.,h,0.),Vector3(stretch.x,stir,stretch.y))
	var tile=3 if low or mode==3. else int(absf(s*4.23))%3
	mist.set_instance_transform(n,Transform3D(axes,at))
	mist.set_instance_color(n,Color(tone,minf(1.,opacity*(1.15 if thin else 1.))))
	mist.set_instance_custom_data(n,Color(tile+seed0,age,t,mode))
	mist.visible_instance_count=n+1

func fract_seed(a:float)->float:
	return .49+.47*sin(19.71*a)

func sync(view,s,alpha:float):
	mist.visible_instance_count=0
	thin=view.zoom>58. or view.lite
	var clock=s.tick+alpha+s.aftermath
	var limit=pow(view.last_radius+15.,2)
	for c in s.air.plumes:
		if c.at.distance_squared_to(view.focus)>limit or not seen(view,s,c):continue
		var t=(clock-c.born)/c.linger
		var fade=smoothstep(.06,.6,(clock-c.born)*s.STEP)*(1.-smoothstep(.32,.93,t))
		var center=c.at+s.air.wind*c.strength*.53
		if c.material!=Surface.SURF:
			view.blasts.shadow(s,view.point(center),c.strength*(2.76+.59*t),fade*.44)
		for i in range(0,c.parts.size(),2 if thin else 1):
			draw(view,c.parts[i],clock,alpha)
	for i in s.air.trails.size():
		var part=s.air.trails[i]
		if thin and (part.born+int(part.seed0*3.))%2:continue
		var p=Vector2(part.at.x,part.at.z)
		if p.distance_squared_to(view.focus)>limit:continue
		if part.owner!=view.vision.team and not view.vision.visible_at(s,p):continue
		draw(view,part,clock,alpha)
