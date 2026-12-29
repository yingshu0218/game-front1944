extends Node3D
## One draw batch for lingering smoke, with a separate budget from new flashes.
const Air=preload("res://src/smoke_field.gd")
const Surface=Air.Surface
const Layer=Air.Layer
const PALE=[Color("b39b7c"),Color("dcc08f"),Color("d3deea"),Color("bcbab5"),
	Color("b7946b"),Color("d8edf1"),Color("57504a"),Color("c9c4ba")]
const DEEP=[Color("48392e"),Color("806444"),Color("6d7780"),Color("696560"),
	Color("503728"),Color("b7cdd1"),Color("1e1c1a"),Color("88847d")]
const LIMIT=Air.MAX_PLUMES*22+Air.MAX_TRAILS
const COOL=[.36,0.,.57,.8,1.72]
const RESIDUE=Color("393637")
var mist=MultiMesh.new()
var material=ShaderMaterial.new()
var reduction=.0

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
	mist.custom_aabb=AABB(Vector3(-386,-20,-135),Vector3(586,90,270))
	var batch=MultiMeshInstance3D.new()
	batch.multimesh=mist
	batch.material_override=material
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)

# A fresh flash also lights any older drifting smoke in its vicinity.
# Only observed flashes reach this pass, including on a paused frame.
func illuminate(lamp:OmniLight3D):
	var pulse=Vector4.ZERO
	if lamp:
		var p=lamp.position
		pulse=Vector4(p.x,p.y,p.z,lamp.light_energy)
	material.set_shader_parameter("pulse",pulse)

func seen(view,s,c)->bool:
	if view.vision.visible_at(s,c.at):return true
	# A dense bank can hide its own center. Only reveal an observed edge.
	for eye in view.vision.eyes:
		var near=c.at.move_toward(eye[1],c.radius)
		if s.Mind.can_look(s,eye[0],eye[1],near,eye[2]) and s.sight.observed(eye[1],near):return true
	return false

func draw(view,part:Air.Puff,clock:float,alpha:float,cloud=null,fold=false,weight=1.):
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
	var opacity=part.opacity*(1.-smoothstep(.34,1.,t))*(1.-.28*stir)*weight
	var w=part.radius*(.21+.89*swell+.57*t)
	var h=w*(.87+.19*cos(4.*s))
	var fade=smoothstep(.07,.92,t)
	var tone=DEEP[kind].lerp(PALE[kind],.08+.66*fade)
	var mode=.0
	var heat=.0
	if cloud and kind!=Surface.SURF:
		heat=(1.-smoothstep(.07,COOL[cloud.kind],age))*(.73+.24*cos(s*17.))
	if low:
		# The skirt rolls up at the advancing edge, then settles.
		w*=1.26+.27*stir
		h=w*(.48+.09*sin(s*5.)+.18*stir-.16*t)
		tone=DEEP[kind].lerp(PALE[kind],.41+.38*fade)
		at.y+=h*(.11+.1*stir)
		mode=-1.
		heat*=.29
		opacity*=smoothstep(.02,.34 if dust else .38,age)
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
			h=w*(1.24+.23*sin(s*9.)-.41*t)
			mode=1.
			heat*=.54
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
		# Burnt residue and lifted substrate travel together but don't
		# become the same colour, even against bright snow or dry sand.
		if kind!=Surface.SURF and kind!=Surface.FUEL:
			var soot=(.79 if peak else .39)*(.88+.12*sin(s*11.))
			tone=tone.lerp(RESIDUE,soot*(1.-smoothstep(.08,.68,t)))
			if peak:
				opacity*=1.15
				h*=1.16
	if view.skies.weights.y>.0 and not view.season.winter and kind in [Surface.SAND,Surface.LOAM]:
		tone=tone.darkened(.21*view.skies.weights.y)
		opacity*=1.-view.skies.weights.y*.38*t
	if opacity<.012:return
	var stretch=part.last_stretch.lerp(part.stretch,alpha)
	var tile=3 if low or mode==3. else int(absf(s*4.23))%3
	# Connect the foot to the moving body, following actual displacement by
	# wind, shocks and tracks. A wake tears this thinner mantle open first.
	if fold and stir<.83:
		var root=Vector3(cloud.at.x,cloud.height,cloud.at.y)
		var mid=at.lerp(root,.48)
		var depth=maxf(h,absf(at.y-root.y)+.49*h)
		var drift=Vector2(at.x-root.x,at.z-root.z).limit_length(3.)*.33
		var veil=opacity*.76*(1.-smoothstep(.06,.83,stir))*(1.-smoothstep(.32,.79,t))
		stamp(view,mid,w*1.34,depth,-spin,stretch*.52+drift,stir,tone.darkened(.09),veil,3.-seed0,age,t,mode,heat)
	stamp(view,at,w,h,spin,stretch,stir,tone,opacity,tile+seed0,age,t,mode,heat)

func stamp(view,at:Vector3,w:float,h:float,spin:float,stretch:Vector2,stir:float,tone:Color,opacity:float,id:float,age:float,t:float,mode:float,heat:float):
	var n=mist.visible_instance_count
	if n>=LIMIT or opacity<.012:return
	var clearance=at.y-view.model.site.ground(Vector2(at.x,at.z))
	# The current stays in world XZ when the camera turns. Extra entries
	# carry the local ground height and the short-lived interior glow.
	var axes=Basis(Vector3(w,spin,clearance),Vector3(heat,h,0.),Vector3(stretch.x,stir,stretch.y))
	mist.set_instance_transform(n,Transform3D(axes,at))
	mist.set_instance_color(n,Color(tone,minf(1.,opacity)))
	mist.set_instance_custom_data(n,Color(id,age,t,mode))
	mist.visible_instance_count=n+1

func fract_seed(a:float)->float:
	return .49+.47*sin(19.71*a)

func sync(view,s,alpha:float):
	mist.visible_instance_count=0
	# Fade alternating lobes away over a zoom interval, preserving the
	# same particles and their wind history in both quality tiers.
	var range_end=44. if view.lite else 63.
	reduction=smoothstep(range_end-10.,range_end,view.zoom)
	var clock=s.tick+alpha+s.aftermath
	var limit=pow(view.last_radius+15.,2)
	for c in s.air.plumes:
		if c.at.distance_squared_to(view.focus)>limit or not seen(view,s,c):continue
		var t=(clock-c.born)/c.linger
		var fade=smoothstep(.06,.6,(clock-c.born)*s.STEP)*(1.-smoothstep(.32,.93,t))
		var center=c.at+s.air.wind*c.strength*.39*smoothstep(.0,2.,t*10.)
		if c.material!=Surface.SURF:
			view.blasts.shadow(s,view.point(center),c.strength*(3.12+.91*t),fade*.51)
		var bodies=0
		for i in c.parts.size():
			var part=c.parts[i]
			var fold=false
			if part.layer==Layer.BODY:
				fold=bodies%2==0 and c.material!=Surface.SURF
				bodies+=1
			var weight=1.-reduction if i%2 else 1.+.25*reduction
			if weight>.01:draw(view,part,clock,alpha,c,fold,weight)
	for i in s.air.trails.size():
		var part=s.air.trails[i]
		var weight=1.
		if (part.born+int(part.seed0*3.))%2:
			if view.lite or reduction>=1.:continue
			weight=1.-reduction
		var p=Vector2(part.at.x,part.at.z)
		if p.distance_squared_to(view.focus)>limit:continue
		if part.owner!=view.vision.team and not view.vision.visible_at(s,p):continue
		draw(view,part,clock,alpha,null,false,weight)
