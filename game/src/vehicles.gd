extends Node3D
## Instanced original glTF vehicle bodies, separate rotating wheels, no per-frame mesh creation.
const ART=preload("res://assets/vehicles.glb")
var meshes={}
var rigs=[]
const HEIGHT=[0.,0.,1.686,2.229,2.016,2.236]
const SEAT=[0.,0.,-.44,-.8,.22,.11]
const Fleet=preload("res://src/fleet.gd")
var tracks=[]
var speed_sound=0.
var revs=.0
const Drive=preload("res://src/rolling.gd")
var motor_pos=Vector2.ZERO
var patina=ShaderMaterial.new()
var track_material=ShaderMaterial.new()
var winter=true
var armor_only=false

func _ready():
	var prototype=ART.instantiate()
	for child in prototype.get_children():
		meshes[str(child.name)]=child.mesh
	prototype.free()
	patina.shader=Shader.new()
	patina.shader.code="""
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform float winter=0.;
uniform sampler2D flecks:repeat_enable,filter_linear_mipmap;
varying vec3 up;
varying vec3 local;
uniform float scorch=0.;
uniform float hit=0.;
void vertex(){local=VERTEX;up=normalize(MODEL_NORMAL_MATRIX*NORMAL);}
void fragment(){
	vec3 c=pow(max(COLOR.rgb,vec3(.0005)),vec3(.4545));
	float speck=fract(sin(dot(floor(local*22.),vec3(19.77,76.32,54.19)))*4285.);
	ALBEDO=c*(.93+.087*speck)*(.9+.10*smoothstep(-.4,1.3,local.y));
	vec2 uv=local.xz+local.y*vec2(.618,.79);
	float broad=texture(flecks,uv*.019).r-.5;
	float grit=texture(flecks,uv*.11).r-.5;
	float mottled=texture(flecks,uv*.384).r-.5;
	ALBEDO*=.951+.326*broad+.317*grit+.249*mottled;
	float dirt=1.-smoothstep(.032,1.032,local.y+.323*grit);
	ALBEDO=mix(ALBEDO,vec3(.334,.261,.181),dirt*.23);
	float crown=smoothstep(.538,.961,up.y);
	float icy=smoothstep(.157,.628,broad*.61+grit*.531+mottled*.41+.466);
	float frost=crown*icy*.803+.29*dirt*smoothstep(.09,.4,grit+mottled);
	ALBEDO=mix(ALBEDO,vec3(.765,.814,.853),winter*frost*.851);
	ALBEDO=mix(ALBEDO,vec3(.113,.097,.083)+.065*c,scorch*.87);
	EMISSION=c*.049+vec3(.51,.255,.045)*hit;
}
"""
	patina.set_shader_parameter("flecks",preload("res://assets/mottle.png"))
	track_material.shader=preload("res://src/tyres.gdshader")
	track_material.set_shader_parameter("flecks",preload("res://assets/mottle.png"))
	for t in 2:
		for k in Fleet.PER_SIDE:
			if armor_only and k!=4:rigs.append(null)
			else:create(t,k)

func set_season(snow:bool):
	winter=snow
	for rig in rigs:
		if rig:rig.paint.set_shader_parameter("winter",1. if snow else 0.)
	track_material.set_shader_parameter("winter",1. if snow else 0.)

func part(root,model):
	var instance=MeshInstance3D.new()
	instance.mesh=meshes[model]
	instance.material_override=patina
	root.add_child(instance)
	return instance

func create(t,k):
	var base=Node3D.new()
	add_child(base)
	var contact=MeshInstance3D.new()
	var base_shadow=ShaderMaterial.new()
	base_shadow.shader=preload("res://src/underbody.gdshader")
	base_shadow.set_shader_parameter("radius",Vector2(3.11 if k<5 else 3.44,1.55 if k>=4 else 1.24))
	contact.mesh=PlaneMesh.new()
	contact.mesh.size=Vector2(15.,12.)
	contact.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact.material_override=base_shadow
	contact.position.y=.019
	base.add_child(contact)
	var body=part(base,"Vehicle%d%d"%[t,k])
	var material=patina.duplicate()
	body.material_override=material
	var crown
	if k>=2:
		crown=part(body,"Crown%d%d"%[t,k])
		crown.material_override=material
		crown.position=Vector3(SEAT[k],HEIGHT[k],0)
	var sliding=null
	var roof=null
	if k==4:
		sliding=part(crown,"Throw%d4"%t)
		roof=part(crown,"Echo%d4"%t)
		roof.position=Vector3(-.38,1.339,-.37)
		sliding.material_override=material
		roof.material_override=material
	var running=null
	var shoes=[]
	if k>=3:
		running=part(base,"Belt%d%d"%[t,k])
		running.material_override=material
		shoes=make_shoes(base,k)
	var wheels=[]
	for side in [-1,1]:
		var positions=[-2.26,-1.,2.1]
		if k==2:positions=[-1.66,0.,1.54]
		if k==3:positions=[-2.31,-1.62,-.93,-.24,.45,2.02]
		if k==4:
			positions=[-2.28,-1.37,-.456,.456,1.37,2.28] if t==0 else [-2.341,-1.672,-1.003,-.334,.334,1.003,1.672,2.341]
		if k==5:positions=[-2.58,-1.73,-.87,0.,.87,1.73,2.58]
		for x in positions:
			var hub=Node3D.new()
			base.add_child(hub)
			var tracked=k>=4 or (k==3 and x<1.6)
			var radius=(.373 if k==3 else .473) if tracked else .592
			if k==4 and t==1:radius=.362
			var width=[1.103,1.103,1.045,1.117,1.331,1.57][k]
			var elevation=.58 if not tracked else (.52 if k==3 else .58)
			if k==4 and t==1:elevation=.469
			if tracked and absf(x)>2.1:elevation+=.09
			hub.position=Vector3(x,elevation,side*width)
			if side==-1:hub.rotation.y=PI
			var wheel=part(hub,"Road%d4"%t if k==4 else ("Hub" if tracked else "Rim")+str(t))
			if tracked:wheel.scale=Vector3.ONE*(radius/.492)
			wheel.material_override=material
			wheels.append([hub,wheel,x,side,radius,not tracked and x>1.])
	rigs.append({"sliding":sliding,"roof":roof,"running":running,"shoes":shoes,"track_angle":0.,"base_shadow":base_shadow,"base_plane":contact,"node":base,"cab":body,"crown":crown,"paint":material,"wheels":wheels,"smoke":0.,"last":Vector2.INF,"dust":-1.0,"trail":Vector2.INF})

func reset():
	for a in tracks:a.queue_free()
	tracks.clear()
	for rig in rigs:
		if not rig:continue
		rig.last=Vector2.INF
		if rig.roof:
			rig.roof.rotation.y=0.
			rig.sliding.position.x=0.
		rig.cab.visible=true
		if rig.running:rig.running.visible=true
		for row in rig.shoes:row.node.visible=true
		rig.base_plane.visible=true
		for wheel in rig.wheels:wheel[0].visible=true
		rig.paint.set_shader_parameter("scorch",0.)
		rig.paint.set_shader_parameter("hit",0.)
		rig.smoke=0.
		rig.node.scale=Vector3.ONE
		rig.trail=Vector2.INF
		rig.dust=-1.
	speed_sound=0.

# One continuous, closed shoe path per side. The two sides can travel
# unequal distances and can even run in opposite directions in a pivot.
func make_shoes(base,k):
	var length=[3.82,5.85,6.45][k-3]
	var h=[1.17,1.30,1.49][k-3]*.5
	var width=[.48,.64,.744][k-3]
	var offset=[1.,1.151,1.361][k-3]
	var x=-.92 if k==3 else .0
	var pts=[Vector2(-length/2,h*.33),Vector2(-length/2+.24,h*.91),Vector2(length/2-.23,h*.91),Vector2(length/2,h*.43),Vector2(length/2-.04,-h*.12),Vector2(length/2-.6,-h*.91),Vector2(-length/2+.64,-h*.91),Vector2(-length/2,-h*.13)]
	var curve=Curve2D.new()
	curve.bake_interval=.072
	for i in 9:curve.add_point(pts[i%8]+Vector2(x,h+.017))
	var rail=curve.get_baked_length()
	var count=roundi(rail/.236)
	var pitch=rail/count
	var mesh=BoxMesh.new()
	mesh.size=Vector3(pitch*.72,.089,width+.022)
	var metal=StandardMaterial3D.new()
	metal.albedo_color=Color("635e51")
	metal.roughness=.91
	mesh.material=metal
	var rows=[]
	for sign0 in [-1,1]:
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=mesh
		mm.instance_count=count
		var node=MultiMeshInstance3D.new()
		node.multimesh=mm
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		base.add_child(node)
		rows.append({"node":node,"mm":mm,"pts":curve,"length":rail,"pitch":pitch,"z":offset*sign0,"last":INF})
	return rows

func animate_shoes(row,metres):
	var offset=fposmod(metres,row.pitch)
	if absf(row.last-offset)<.00015:return
	row.last=offset
	for id in row.mm.instance_count:
		var at=id*row.pitch+offset
		var p=row.pts.sample_baked(at)
		var q=row.pts.sample_baked(fposmod(at+.031,row.length))
		row.mm.set_instance_transform(id,Transform3D(Basis(Vector3.BACK,(q-p).angle()),Vector3(p.x,p.y,row.z)))

func display(j,p,angle,travel,steer,spin,spring,front,close):
	var r=rigs[j]
	var k=j%Fleet.PER_SIDE
	r.node.position=Vector3(p.x,.012,p.y)
	r.node.rotation.y=-angle
	# Rotate the sprung body about an axis above the wheels. Keep contact
	# patches, axles and the two track frames on the terrain.
	r.cab.rotation=Vector3(spring.x,0.,spring.z)
	var pivot=Vector3(0.,.87,0.)
	r.cab.position=pivot-r.cab.basis*pivot+Vector3.UP*spring.y
	for w in r.wheels:
		var side=w[3]
		var distance=travel-side*Drive.SPAN[k]*spin
		if w[5]:
			var wheel_angle=atan2(tan(steer)*Drive.BASE[k],Drive.BASE[k]-side*Drive.SPAN[k]*tan(steer))
			w[0].rotation.y=(PI if side<0 else 0.)-wheel_angle
			distance=front[0 if side<0 else 1]
		w[1].rotation.z=-side*fmod(distance/w[4],TAU)
	for row in r.shoes:
		row.node.visible=close and r.cab.visible
		if row.node.visible:animate_shoes(row,travel-row.z*spin)

func showcase(time):
	for i in rigs.size():
		var r=rigs[i]
		r.node.visible=i in [2,3,4,5]
		if not r.node.visible:continue
		var distance=time*2.9+10.0-13.*(i-2)
		var x=fposmod(distance+48.,104.)-48.
		var p=Vector2(x,1.7*sin(x*.045)+2.22)
		display(i,p,.076*cos(x*.045),distance,0.,0.,Vector3.ZERO,Vector2.ONE*distance,false)
		r.crown.rotation.y=.18*sin(time*.8+i)

func track(a,b,rotation0,rotation1,heavy,width):
	var d=b-a
	var center=a.lerp(b,.5)
	# A double strip in one mesh; retire old segments to bound draw calls.
	var node=MeshInstance3D.new()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var surface=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in [-1.,1.]:
		var left=Vector2.from_angle(rotation0+PI*.5)
		var right=Vector2.from_angle(rotation1+PI*.5)
		var band=.32 if heavy else .17
		var near_edge=k*width-band
		var far_edge=k*width+band
		var edge=[a+left*near_edge,a+left*far_edge,b+right*far_edge,b+right*near_edge]
		for index in [0,2,1,0,3,2]:
			var q=edge[index]-center
			surface.set_uv(Vector2(1. if index==0 or index==3 else 0.,d.length() if index>1 else 0.))
			surface.add_vertex(Vector3(q.x,0,q.y))
	node.mesh=surface.commit()
	node.material_override=track_material
	node.position=Vector3(center.x,.037,center.y)
	add_child(node)
	tracks.append(node)
	if tracks.size()>60:tracks.pop_front().queue_free()

func foreground(view):
	for r in rigs:
		var cover=false
		if view.ranks.subject!=null:
			var delta=Vector2(r.node.position.x,r.node.position.z)-view.ranks.subject_at
			var line=view.ranks.towards
			cover=delta.dot(line)>-3.98 and absf(delta.cross(line))<6.35
		if r.cab.visible==cover:
			r.cab.visible=not cover
			if r.running:r.running.visible=not cover
			for row in r.shoes:row.node.visible=not cover
			r.base_plane.visible=not cover
			for tire in r.wheels:tire[0].visible=not cover

func sync(view,sim,alpha):
	speed_sound=0.
	var recent=INF
	for j in rigs.size():
		var v=sim.fleet.cars[j]
		var r=rigs[j]
		r.node.visible=v.active or (v.disabled and sim.age-v.wreck_time<29.)
		if not r.node.visible:continue
		var p=v.old_body.lerp(v.body,alpha)
		var rot=lerp_angle(v.old_angle,v.angle,alpha)
		var roll=lerpf(v.wheels,v.travel,alpha)
		var d=p.distance_to(view.focus)
		var m=v.drive
		var rotation=lerpf(m.old_spin,m.spin,alpha)
		var steering=lerpf(m.old_steer,m.steer,alpha)
		var spring=m.old_bounce.lerp(m.bounce,alpha)
		display(j,p,rot,roll,steering,rotation,spring,m.old_rims.lerp(m.rims,alpha),d<view.zoom*.97 and view.zoom<62.)
		var speed=v.visible_speed(alpha)
		if v.kind>=2:
			r.crown.rotation.y=-angle_difference(rot,lerp_angle(v.last_top,v.top,alpha))
			var wear=1.-float(v.hp)/Fleet.Armor.INTEGRITY[v.kind]
			r.paint.set_shader_parameter("scorch",wear*.64 if v.active else 1.)
			r.paint.set_shader_parameter("hit",maxf(v.flash-.14,0.))
			if v.dual:
				var clock=sim.tick-1.+alpha
				var age=clock-v.dual.last_main+.64
				var kick=smoothstep(.0,.54,age)*(1.-smoothstep(.54,4.7,age))
				r.sliding.position.x=-.292*kick if v.active else .0
				var heading=lerp_angle(v.dual.prev_head,v.dual.head,alpha)
				r.roof.rotation.y=-angle_difference(lerp_angle(v.last_top,v.top,alpha),heading) if not view.test_run or v.dual.rounds+v.dual.pulses>0 else 0.
				r.roof.position.y=1.339-.021*(1.-smoothstep(.0,.78,clock-v.dual.last_secondary+.92))
				r.cab.rotation.z-=.026*kick*cos(r.crown.rotation.y)
				r.cab.rotation.x+=.018*kick*sin(r.crown.rotation.y)
			elif v.flare>0.:
				r.cab.rotation.z-=.026*v.flare/.34
			r.node.scale.y=1. if v.active else .74*clampf((29.+v.wreck_time-sim.age)*.6,0.,1.)
			if d<view.zoom*.97 and wear>.60 and sim.age>r.smoke:
				r.smoke=sim.age+(.48 if v.active else .29)
				var point=p-Vector2.from_angle(rot)*1.71
				view.puff(view.point(point,1.84),Vector3(-1.22,1.68,.56),1.37 if v.active else 1.92,2.85,Color(.17,.142,.12,.43))
			if not v.active:continue
		if (speed>.1 or absf(m.yaw_rate)>.03 or m.manual) and d<recent:
			recent=d
			speed_sound=maxf(.2,speed)
			revs=m.rpm
			motor_pos=p
		var behind=p-Vector2.from_angle(rot)*(.0 if v.kind>=4 else Drive.ARM[v.kind])
		if sim.editing or (speed<.34 and absf(m.yaw_rate)<.1) or d>view.zoom*1.05:
			r.trail=behind
			r.track_angle=rot
			r.dust=roll
			continue
		if (not view.lite or winter) and view.zoom<132.:
			if not r.trail.is_finite() or r.trail.distance_to(behind)>7.:
				r.trail=behind
				r.track_angle=rot
			elif r.trail.distance_to(behind)>1.82 or absf(angle_difference(r.track_angle,rot))>.196:
				track(r.trail,behind,r.track_angle,rot,v.kind>=3,Drive.SPAN[v.kind])
				r.trail=behind
				r.track_angle=rot
		if absf(roll-r.dust)>(2.2 if view.lite else 1.24):
			r.dust=roll
			var v3=Vector3(-.69,.67,.29)
			var dust=Color(.82,.881,.948,.44) if winter else Color(.77,.658,.47,.29)
			view.puff(view.point(behind,.42),v3,1.56,1.83,dust)
