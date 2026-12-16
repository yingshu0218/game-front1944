extends Node3D
## Short, stylized streaks. These are visual echoes of validated game events,
## with no projectile bodies or additional damage calculations.
const MAX_COUNT=260
const Landing=preload("res://src/shot_landing.gd")
const Contact=preload("res://src/contact.gd")
var rays=[]
var streams=[]
var counts=[0,0,0]
func _ready():
	for i in 3:
		var inst=MultiMeshInstance3D.new()
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		var shader=StandardMaterial3D.new()
		shader.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		shader.vertex_color_use_as_albedo=true
		shader.vertex_color_is_srgb=true
		if i==0:
			var bar=BoxMesh.new()
			bar.size=Vector3.ONE
			mm.mesh=bar
		elif i==2:
			var quad=QuadMesh.new()
			quad.size=Vector2.ONE
			mm.mesh=quad
			var glow=ShaderMaterial.new()
			glow.shader=preload("res://src/flare.gdshader")
			glow.set_shader_parameter("flecks",preload("res://assets/mottle.png"))
			shader=glow
		else:
			var spark=SphereMesh.new()
			spark.rings=3
			spark.radial_segments=6
			mm.mesh=spark
		mm.instance_count=MAX_COUNT
		mm.visible_instance_count=0
		mm.custom_aabb=AABB(Vector3(-156,-2,-120),Vector3(312,12,240))
		inst.multimesh=mm
		inst.material_override=shader
		inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
		streams.append(mm)

func reset():
	rays.clear()
	for mm in streams:mm.visible_instance_count=0

func remember(view,event):
	var vehicle=event[0]=="vehicle_shot"
	var main=vehicle and event.size()>7 and event[7]=="main"
	var mount=vehicle and event.size()>7 and event[7]=="mount"
	var big=vehicle and not mount
	var start:Vector2=event[1]
	var aim:Vector2=event[2]
	var resolved=event.size()>11 and event[11] is Vector4
	var landing:Vector4=event[11] if resolved else Vector4(aim.x,2.2 if big and event[5] else (1.13 if event[5] else .17),aim.y,-1.)
	var end=Vector2(landing.x,landing.z)
	var d=aim-start
	if d.length_squared()<.25:return
	if Geometry2D.get_closest_point_to_segment(view.focus,start,end).distance_to(view.focus)>view.zoom*1.12:return
	var dir=d.normalized()
	var lead=1.48 if not big else (4.38 if event[4]>=4 else 2.67)
	if not vehicle and event.size()>7:lead+=[-.05,.069,-.26,-.434,.027,.156,-.35,.116,.0][event[7]]
	var h=(2.65 if event[4]>=4 else 2.36) if big else 1.72-.48*event[4]
	var tip=start+dir*minf(lead,d.length()*.54)
	if main or mount:
		tip=event[8]
		h=event[9]
	elif not big:tip+=Vector2(-dir.y,dir.x)*.13
	var a=view.point(tip,h)
	var b=view.point(end,landing.y)
	if resolved and (b-a).dot(view.point(dir))<=0.:return
	var rapid=mount or (not vehicle and event.size()>7 and Contact.TRAIN[event[7]]>1)
	var lit=big or rapid or view.zoom<32. or view.vfx_rng.randf()<(.16 if view.lite else .29)
	var dust=resolved and landing.w!=Landing.ACTOR and (view.zoom<32. or lit or view.vfx_rng.randf()<.18)
	if rays.size()>=MAX_COUNT:rays.pop_front()
	rays.append([a,b,event[6],big,lit,dust,false,false,rapid,start,event[9] if not vehicle else -1,main,mount,event[10] if main else 0,int(landing.w)])
	
func show_mesh(i,basis,at,col):
	var k=counts[i]
	if k>=MAX_COUNT:return
	streams[i].set_instance_transform(k,Transform3D(basis,at))
	streams[i].set_instance_color(k,col)
	counts[i]+=1

func sync(view,s,alpha):
	var now=s.tick-1.+alpha
	counts[0]=0
	counts[1]=0
	counts[2]=0
	for k in range(rays.size()-1,-1,-1):
		var r=rays[k]
		var time=(now-r[2])*.1+(.094 if r[8] else .056)
		if time<0.:continue
		var big=r[3]
		var a:Vector3=r[0]
		var b:Vector3=r[1]
		var distance=a.distance_to(b)
		var lifetime=r[13]*.1 if r[11] else .09+.13*minf(1.,distance/76.)
		var t=clampf(time/lifetime,0.,1.)
		var dir=(b-a).normalized()
		var side=dir.cross(Vector3.UP).normalized()
		var top=side.cross(dir)
		var fleck=clampf(view.zoom*.00088,.021,.12)*(1.6 if big else 1.)
		# When close-ups hide a foreground actor, hide its stray light and dust.
		# The primary flash for infantry now moves with the actor's own mesh.
		if r[10]>=0 and view.ranks.subject!=null and view.ranks.occludes_subject(r[9]):
			var unit=s.contact_system.by_id.get(r[10]/Contact.BLOCK)
			if unit==null or unit.people[r[10]%Contact.BLOCK]!=view.ranks.subject:
				rays.remove_at(k)
				continue
		var flash=.11 if r[8] else .124
		if time<flash:
			if r[11] or r[12]:
				var factor=clampf(time/flash,.0,1.)
				var size=(1.-.52*factor)*(2.68 if r[11] else .672)
				var off=.516 if r[11] else .141
				show_mesh(2,Basis.IDENTITY.scaled(Vector3(size*1.17,size,1.)),a+dir*off,Color(1.-factor*factor,1.,1.))
			elif big:
				var size=(1.-time/flash)*.86
				var m=Basis(dir*size*2.15,top*size*.82,side*size*.82)
				show_mesh(1,m,a+dir*.06,Color("ffdc7f") if time>.055 else Color("fff7d1"))
			if not r[6] and a.distance_to(view.point(view.focus))<view.zoom*.69 and (big or view.zoom<54.):
				r[6]=true
				if r[11]:
					view.skies.flash(Vector2(a.x,a.z),.59)
					for j in 3:
						var radial=side*float(j-1)*1.78
						view.puff(a,dir*2.35+radial+Vector3.UP*.87,1.58+.21*j,.78+.23*j,Color(.73,.687,.61,.46))
					view.puff(a+dir*.52,dir*2.51+Vector3.UP*.53,1.89,.21,Color("ffbb59ed"))
				else:view.puff(a,dir*.44+Vector3.UP*.43,.77 if big else .29,.45 if big else .25,Color(1.,.84,.61,.43))
		if r[4] and t<1.:
			var tail=clampf(t-.21,0.,1.)
			var length=minf(distance*(t-tail),4.3 if big else 2.8)
			if r[11]:
				length=minf(distance*(t-tail),3.7)
				fleck*=2.6
				show_mesh(1,Basis.IDENTITY.scaled(Vector3.ONE*maxf(.174,fleck*2.3)),a.lerp(b,t),Color("fff3b7"))
			if length>.005:
				var p=a.lerp(b,t)-dir*length*.5
				show_mesh(0,Basis(dir*length,top*fleck,side*fleck),p,Color("fff3b1") if not big else Color("ffd475"))
		if t>=1. and r[5] and b.distance_to(view.point(view.focus))<view.zoom:
			var wall=r[14]==Landing.WALL
			var color=Color("b8a391") if wall else (Color("e3edf4") if view.season.winter else Color("bba583"))
			var age=time-lifetime
			if not r[7]:
				r[7]=true
				var lift=Vector3.UP*(.66 if wall else 1.28)-dir*(.78 if wall else .24)
				view.puff(b,lift,.49 if wall else .58,.36,Color(color,.65))
			# A few short-lived flecks let the eye follow the streak to
			# the exact landing, even against the winter ground.
			if age<.225 and view.zoom<55.:
				for i in (2 if view.lite else 4):
					var part=Vector3.UP*(1.32+.45*i)+side*(float(i)-1.5)*.88-dir*(1.15 if wall else .32)
					var q=b+part*age-Vector3.UP*6.*age*age
					var size=(.053+.007*i)*(1.-age/.225)
					show_mesh(1,Basis.IDENTITY.scaled(Vector3.ONE*size),q,color.darkened(.22+.12*(i%2)))
		if time>lifetime+(.225 if r[5] else .05):rays.remove_at(k)
	for i in 3:streams[i].visible_instance_count=counts[i]
