extends MeshInstance3D
## A shallow thaw in the worn track along the village road. The bank mesh,
## footsteps, bullet strikes and local sound all sample the same profile.
const END=79.
const SAMPLES=632
const CAP=12
var water=ShaderMaterial.new()
var circles=PackedVector4Array()
var count=0

static func profile(x:float)->Vector2:
	var bend=1.6*sin(.045*x)
	var center=bend+1.46+.25*sin(.23*x)+.087*cos(.77*x)
	var width=.36+.091*sin(.45*x)+.066*sin(1.27*x+.1)
	width+=.32*pow(.5+.5*cos(.214*x+.3),4.)
	# Taper out by the bridge of compacted snow at the crossroads.
	width*=smoothstep(1.1,6.7,absf(x))*(1.-smoothstep(71.,END,absf(x)))
	return Vector2(center,maxf(.0,width))

static func wet(p:Vector2)->bool:
	if absf(p.x)>=END or p.y< -1.4 or p.y>4.4:return false
	var data=profile(p.x)
	return data.y>.076 and absf(p.y-data.x)<data.y*.89

static func level(p:Vector2,zoom:float)->float:
	if zoom>=21. or absf(p.x)>=END:return .0
	var data=profile(p.x)
	var distance=maxf(.0,absf(p.y-data.x)-data.y)
	return smoothstep(.08,.51,data.y)*(1.-smoothstep(.1,5.2,distance))*(1.-smoothstep(6.,21.,zoom))

func _ready():
	var strip=SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var travel=.0
	for i in SAMPLES+1:
		var x=lerpf(-END,END,float(i)/SAMPLES)
		var data=profile(x)
		# Travel time grows faster in broad pools. Texture advection
		# accelerates at the narrow sections without seams or a reset.
		travel+=2.*END/SAMPLES*(.52+1.24*data.y)
		for side in [-1.,1.]:
			strip.set_uv(Vector2(travel,side*1.43))
			strip.set_uv2(Vector2(data.y,x))
			strip.set_normal(Vector3.UP)
			strip.add_vertex(Vector3(x,.009,data.x+side*1.43*data.y))
	mesh=strip.commit()
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.shader=preload("res://src/runoff.gdshader")
	water.set_shader_parameter("grain",preload("res://assets/mottle.png"))
	water.set_shader_parameter("bank",preload("res://assets/winter_data.png"))
	water.render_priority=-5
	material_override=water
	reset()

func reset():
	count=0
	circles.resize(CAP)
	circles.fill(Vector4(.0,.0,-3.,.0))
	water.set_shader_parameter("ripples",circles)
	sync(.0,90.)

func touch(p:Vector2,t:float,strength:float):
	if not wet(p):return
	circles[count%CAP]=Vector4(p.x,p.y,t,strength)
	count+=1
	water.set_shader_parameter("ripples",circles)

func sync(t:float,zoom:float):
	water.set_shader_parameter("clock",t)
	water.set_shader_parameter("closeup",zoom<28.)
