extends MultiMeshInstance3D
## A small, world-locked repeating patch at foot level. The same world coordinates feed foot pressure.
var shader=ShaderMaterial.new()
var builder=SurfaceTool.new()
var rng=RandomNumberGenerator.new()
func _ready():
	rng.seed=160644
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 13:
		var theta=rng.randf()*TAU
		var d=Vector3(cos(theta),0.,sin(theta))
		var across=d.cross(Vector3.UP)
		var root=d*rng.randf_range(.005,.145)
		var w=rng.randf_range(.007,.017)
		var high=rng.randf_range(.059,.19)
		var bend=d*rng.randf_range(.026,.11)
		var tip=root+Vector3.UP*high+bend
		var mid=root+Vector3.UP*high*.55+bend*.28
		builder.set_normal((Vector3.UP+.45*d).normalized())
		for v in [root-across*w,root+across*w,mid+across*.67*w,mid+across*.67*w,mid-across*.67*w,root-across*w,mid-across*.67*w,mid+across*.67*w,tip]:
			builder.set_uv(Vector2(v.y/high,rng.randf()*.14))
			builder.add_vertex(v)
	var mesh=builder.commit()
	var field=MultiMesh.new()
	field.transform_format=MultiMesh.TRANSFORM_3D
	field.custom_aabb=AABB(Vector3(-386,-2.,-176.),Vector3(593,5.,352.))
	field.mesh=mesh
	field.instance_count=5550
	for i in field.instance_count:
		var at=Vector3(rng.randf()*32.,0.,rng.randf()*32.)
		var b=Basis(Vector3.UP,rng.randf()*TAU)
		field.set_instance_transform(i,Transform3D(b.scaled(Vector3.ONE*rng.randf_range(.47,1.19)),at))
	multimesh=field
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shader.shader=Shader.new()
	shader.shader.code="""shader_type spatial;
render_mode cull_disabled, unshaded, world_vertex_coords;
uniform vec2 center=vec2(0.);
uniform float clock=0.;
uniform float strength=1.;
uniform float winter=0.;
uniform bool on_ridge=false;
uniform float rain=0.;
uniform sampler2D relief_map:repeat_disable,filter_linear;
uniform bool rolling=false;
uniform sampler2D pressure:repeat_enable,filter_linear;
uniform sampler2D earth: source_color, filter_linear_mipmap;
varying vec3 tint;
void vertex(){
	vec2 origin=MODEL_MATRIX[3].xz;
	vec2 diff=mod(origin-center+16.,32.)-16.;
	vec2 samplePoint=center+diff;
	vec2 uv=samplePoint/432.+.5;
	if(on_ridge)uv.x=(uv.x+.5)/1.5;
	vec3 color=textureLod(earth,uv,.0).rgb;
	float dirt=smoothstep(.03,.111,color.r-color.g);
	if(on_ridge){
		dirt=max(color.r,color.g);
		color=vec3(.324,.293,.125);
	}
	float patch=.8+.24*sin(dot(samplePoint,vec2(.91,2.14)))+.21*cos(dot(samplePoint,vec2(3.84,.77)));
	float fade=(1.-smoothstep(10.,15.93,length(diff)))*strength*(1.-dirt*.991)*patch;
	VERTEX.xz=samplePoint+(VERTEX.xz-origin)*fade;
	vec2 foot=samplePoint/32.;
	float bend=textureLod(pressure,foot,.0).r;
	float press=smoothstep(.04,.92,bend);
	vec2 weighted=vec2(.79,.48)+.41*vec2(sin(samplePoint.y*5.7),cos(samplePoint.x*7.9));
	VERTEX.xz+=weighted*VERTEX.y*press*fade;
	VERTEX.y*=fade*(1.-.87*press)*(1.-winter*.45);
	if(rolling){
		vec2 grid=((samplePoint+vec2(348.,84.))*.5+.5)/vec2(145.,85.);
		vec2 h=textureLod(relief_map,grid,.0).rg;
		VERTEX.y+=(dot(h,vec2(256.,1.))*255.-32768.)/4096.;
	}
	VERTEX.x+=UV.x*fade*(.031+.043*rain)*sin(clock*1.93+samplePoint.x*1.5+samplePoint.y);
	tint=color*(1.-press*.285)*mix(vec3(.98,.95,.842),vec3(.61,.76,.722),rain)*mix(vec3(.39,.46,.39),vec3(1.19,1.25,1.02),UV.x+UV.y);
	if(winter>.5){
		tint=mix(vec3(.292,.218,.14),vec3(.72,.67,.558),UV.x+UV.y);
		tint=mix(tint,vec3(.866,.888,.915),smoothstep(.627,.994,UV.x+.22*sin(samplePoint.x*2.7)));
		tint*=.845+patch*.112;
	}
}
void fragment(){ ALBEDO=tint; }"""
	shader.set_shader_parameter("earth",preload("res://assets/earth.jpg"))
	material_override=shader
	visible=false

func update_patch(center,zoom,t,menu):
	visible=not menu and zoom<18.
	if visible:
		shader.set_shader_parameter("center",center)
		shader.set_shader_parameter("strength",1.-smoothstep(8.,18.,zoom))
		shader.set_shader_parameter("clock",t)
