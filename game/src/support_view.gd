extends Node3D
## Shared batches for support weapon equipment, dust and ballistic debris.
## Visual clocks follow simulated time. They never advance combat or RNG.
const Arms=preload("res://src/battle_support.gd")
const Fleet=preload("res://src/vehicles.gd")
const Road=preload("res://src/roadside.gd")
const METAL=Color("373c37")
const OLIVE=Color("656137")
const BRASS=Color("bb8c45")
var fleet=Fleet.new()
var mounts=[]
var smoke=MultiMesh.new()
var gas=ShaderMaterial.new()
var box=BoxMesh.new().get_mesh_arrays()
var gear=StandardMaterial3D.new()

func _ready():
	fleet.armor_only=true
	add_child(fleet)
	gear.vertex_color_use_as_albedo=true
	gear.vertex_color_is_srgb=true
	gear.roughness=.82
	gas.shader=preload("res://src/blast_smoke.gdshader")
	gas.set_shader_parameter("noise_map",preload("res://assets/mottle.png"))
	var batch=MultiMeshInstance3D.new()
	smoke.mesh=QuadMesh.new()
	smoke.mesh.size=Vector2.ONE
	smoke.transform_format=MultiMesh.TRANSFORM_3D
	smoke.use_custom_data=true
	smoke.use_colors=true
	smoke.instance_count=320
	smoke.visible_instance_count=0
	smoke.custom_aabb=AABB(Vector3(-160,-6,-110),Vector3(320,58,220))
	batch.multimesh=smoke
	batch.material_override=gas
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)

func tube(tool,a:Vector3,b:Vector3,r:float,col:Color):
	var d=b-a
	var pipe=CylinderMesh.new()
	pipe.radial_segments=12
	pipe.rings=0
	pipe.top_radius=r
	pipe.bottom_radius=r
	pipe.height=d.length()
	var basis=Basis(Quaternion(Vector3.UP,d.normalized()))
	var mesh=pipe.get_mesh_arrays()
	tool.set_color(col)
	for i in mesh[Mesh.ARRAY_INDEX]:
		tool.set_normal(basis*mesh[Mesh.ARRAY_NORMAL][i])
		tool.add_vertex((a+b)*.5+basis*mesh[Mesh.ARRAY_VERTEX][i])

func mount(c):
	var t=SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	if c.kind==Arms.MORTAR:
		var foot=Vector3(.53,.092,0.)
		var muzzle=Vector3(1.24,1.44,0.)
		var axis=foot.direction_to(muzzle)
		var r=.057 if not c.team else .071
		tube(t,foot-Vector3.UP*.084,foot,.284,METAL)
		tube(t,foot,muzzle,r,METAL)
		tube(t,muzzle-axis*.112,muzzle,r+.013,Color("484c41"))
		tube(t,muzzle,muzzle+axis*.004,r-.009,Color("11130e"))
		var pivot=foot.lerp(muzzle,.62)
		tube(t,pivot,pivot+axis*.104,r+.036,OLIVE)
		for sign0 in [-1.,1.]:
			tube(t,pivot,Vector3(1.41,.043,.427*sign0),.032,OLIVE)
			tube(t,pivot,Vector3(1.18,.51,.195*sign0),.043,METAL)
		tube(t,Vector3(1.17,.53,-.207),Vector3(1.17,.53,.207),.024,METAL)
		tube(t,pivot,pivot+Vector3(0,.14,-.2),.025,METAL)
	else:
		var axis=Vector3(.83,.94,.118)
		tube(t,axis,axis+Vector3.UP*.16,.05,METAL)
		for foot in [Vector3(1.48,.035,.118),Vector3(.28,.035,-.44),Vector3(.28,.035,.676)]:
			tube(t,axis,foot,.032,METAL)
			tube(t,axis,axis.lerp(foot,.53),.046,Color("525238"))
			Road.piece(t,box,foot,Vector3(.14,.047,.098),METAL)
		for i in 22:
			var v=float(i)/21.
			var pt=Vector3(.65,1.109-v*.721,.182+.566*v)
			tube(t,pt,pt+Vector3(.079,.0,.0),.016,BRASS)
	for i in 2:
		var p=Vector3(.64-i*.57,.177,.77+i*.18)
		Road.piece(t,box,p,Vector3(.42,.34,.24),OLIVE)
		Road.piece(t,box,p+Vector3.UP*.17,Vector3(.435,.051,.246),METAL)
		Road.piece(t,box,p+Vector3.UP*.221,Vector3(.16,.043,.042),METAL)
		Road.piece(t,box,p+Vector3(0,0,.122),Vector3(.18,.06,.01),BRASS)
	var node=MeshInstance3D.new()
	node.mesh=t.commit()
	node.material_override=gear
	add_child(node)
	mounts.append(node)

func clear_tracks():
	for item in fleet.tracks:item.queue_free()
	fleet.tracks.clear()
	for rig in fleet.rigs:
		if rig:rig.last=Vector2.INF

func deploy(view,s):
	for node in mounts:node.queue_free()
	mounts.clear()
	smoke.visible_instance_count=0
	fleet.reset()
	fleet.set_season(view.season.winter)
	for rig in fleet.rigs:
		if rig:rig.node.visible=false
	if s.support:
		for c in s.support.posts:mount(c)

func puff(p:Vector3,w:float,h:float,col:Color,seed0:float,age:float,heat=.0):
	var n=smoke.visible_instance_count
	if n>=smoke.instance_count or col.a<.012:return
	smoke.set_instance_transform(n,Transform3D(Basis.IDENTITY.scaled(Vector3(w,h,1.)),p))
	smoke.set_instance_color(n,col)
	smoke.set_instance_custom_data(n,Color(seed0,age,heat,0.))
	smoke.visible_instance_count=n+1

func event(view,e):
	var p:Vector2=e[1]
	if e[0]=="vehicle_shot" and e[7]=="mount":
		if view.vision.visible_at(view.model,e[2]):view.bursts.remember(view,e,false)
		return
	if p.distance_to(view.focus)>view.zoom*1.48+5.:return
	if e[0]=="vehicle_shot":
		var origin=view.point(p,e[9])
		var axis=view.point(p.direction_to(e[2]),.08 if e[7]=="main" else 1.92).normalized()
		var size=2.3 if e[7]=="main" else 1.25
		view.skies.flash(p,.51)
		view.puff(origin+axis*.47,axis*5.,size,.14,Color("fff2cb"))
		view.puff(origin+axis*.77,axis*7.,size*1.69,.21,Color("ff9c3cbe"))
		for i in 5:
			var off=Vector3(sin(i*4.),.6+.37*i,cos(i*4.))
			view.puff(origin,(axis*(2.+.95*i)+off)*.81,size*(.67+.18*i),1.44+i*.19,Color("bcb09998"))
	elif e[0]=="breach":
		# Breaches throw material out along the wall without adding a
		# separate fireball to every broken section.
		for offset in [-1.2,.0,1.2]:
			var at=view.point(p+Vector2(0.,offset),e[2]+.34)
			view.aftermath.scatter(at,false,view.season.winter,view.lite)
			view.puff(at,Vector3(.58,1.37,offset*.52),2.53,1.24,Color("99846ab0"))
	else:
		var point=view.point(p,e[7])
		view.skies.flash(p,.96)
		view.aftermath.scatter(point,false,view.season.winter,view.lite)
		if e[7]-view.model.site.ground(p)<1.5:
			var mark=view.create_sprite(view.earth_mesh,Arms.p3(view.model,p,.042),Color("281c14dd"))
			mark.rotation.x=-PI*.5
			mark.scale=Vector3.ONE*(6.8 if e[2] else 5.3)
			view.stains.append(mark)
			if view.stains.size()>95:view.stains.pop_front().queue_free()
		view.puff(point,Vector3.UP*2.7,5.45,.19,Color("ffde95ff"))
		view.puff(point+Vector3.UP*.1,Vector3.UP*4.8,3.87,.13,Color("fffae4"))
		for i in 7:
			var d=Vector3(sin(2.4*i),.11,cos(2.4*i))
			view.puff(point,d*4.7,3.78,.68,Color("ad9471a9"))

func bank(s,c,clock:float,small:bool,fire):
	var age=maxf(.0,(clock-c.born+.78)*s.STEP)
	var t=age/(c.life*s.STEP)
	var swell=sqrt(smoothstep(.0,.23,t))
	var reach=c.strength*(.21+.79*swell)
	var base=Arms.p3(s,c.origin,.26)+Vector3(s.support.wind.x,.0,s.support.wind.y)*age*.92
	var shade=Color("302d29").lerp(Color("a39784"),smoothstep(.01,.67,t))
	if c.life>80:shade=shade.darkened(.38)
	for i in (6 if small else 11):
		var seed0=i*2.4+c.born*.567
		var ring=Vector3(sin(seed0),.0,cos(seed0))
		var core=i%3==0
		var p=base+ring*reach*(.24 if core else .67)
		var size=reach*(1.66+.38*cos(seed0*70.)+.58*t)
		p.y+=reach*(.13+.26*sin(seed0)*sin(seed0))
		if core:p.y+=minf(age*2.8,reach*1.37)
		var tone=shade if core else shade.lerp(Color("b7a589"),.4)
		tone.a=(.86 if core else .73)*(1.-smoothstep(.25,1.,t))
		puff(p,size,size*(1.29 if core else .83),tone,seed0,age,(1.-smoothstep(.04,.51,age))*(.97 if core else .21))
	if age>1.55:return
	for i in (12 if small else 35):
		var rnd=hash(Vector2i(i,c.born))
		var vel=Vector3(cos(2.4*i),.0,sin(2.4*i))*(1.7+(rnd&31)*.18)
		vel.y=1.7+((rnd>>5)&63)*.142
		var p=base-Vector3(.76,.08,-.32)*age*.92+vel*age-Vector3.UP*age*age*5.65
		if p.y<base.y-.2:continue
		if age<.21 and i%3==0:
			fire.streak(p-vel*.047,p,.125,true,1.-age*.7)
		else:
			var k=fire.chips.visible_instance_count
			if k>=fire.chips.instance_count:break
			var size=.042+((rnd>>11)&15)*.008
			var shape=Basis(Vector3.UP,i*2.41)*Basis(Vector3.RIGHT,i+age*12.)*Basis.IDENTITY.scaled(Vector3(size*.56,size,size*1.67))
			fire.chips.set_instance_transform(k,Transform3D(shape,p))
			fire.chips.set_instance_color(k,Color("4a3c30"))
			fire.chips.visible_instance_count=k+1

func vehicle(view,s,v,alpha,clock):
	var idx=v.team*Fleet.Fleet.PER_SIDE+4
	var r=fleet.rigs[idx]
	r.node.visible=v.team==view.vision.team or view.vision.visible_at(s,v.at)
	if not r.node.visible:
		r.last=Vector2.INF
		return
	var p=v.before.lerp(v.at,alpha)
	var turn=lerp_angle(v.last_angle,v.angle,alpha)
	var head=lerp_angle(v.last_head,v.head,alpha)
	var travel=lerpf(v.old_travel,v.travel,alpha)
	var kick=1.-smoothstep(.0,3.95,clock-v.last+.56)
	var bounce=sin(travel*3.5)*minf(.022,v.speed*.007)
	fleet.display(idx,p,turn,travel,.0,lerpf(v.old_spin,v.spin,alpha),Vector3(.0,bounce,-kick*.034),Vector2.ONE*travel,view.zoom<62.)
	r.node.position.y+=s.site.ground(p)
	r.crown.rotation.y=-angle_difference(turn,head)
	r.sliding.position.x=-.286*kick
	r.paint.set_shader_parameter("scorch",1.-v.hp)
	r.paint.set_shader_parameter("hit",1.-smoothstep(.0,2.4,clock-v.hit))
	if r.last.is_finite() and p.distance_to(r.last)>1.45 and absf(r.node.position.y)<.08:
		if p.distance_to(r.last)<4.3 and (not view.vision.enabled or view.vision.team==v.team):
			fleet.track(r.last,p,r.track_angle,turn,true,1.27)
		r.last=Vector2.INF
	if not r.last.is_finite():
		r.last=p
		r.track_angle=turn
	var exhaust=Arms.p3(s,p-Vector2.from_angle(turn)*2.35,1.36)
	if v.hp<=.0:
		for i in 9:
			var t=fposmod((clock-v.destroyed)*.022-i*.111,1.)
			if t*45.>clock-v.destroyed:continue
			var pt=exhaust+Vector3(t*3.+sin(6.3*t)*.6,t*7.,-t*1.27)
			puff(pt,2.15+3.91*t,2.3+3.4*t,Color(.15,.14,.13,1.-t*t),i*1.3,t,maxf(.0,1.-t*4.))
	elif v.speed>.16:
		for i in 6:
			var t=fposmod(clock*.076+i*.1667,1.)
			var pt=exhaust-view.point(Vector2.from_angle(turn))*t*v.speed*.84
			pt.y-=1.-.73*t
			puff(pt,1.+2.5*t,1.+1.3*t,Color(.63,.56,.45,.43*(1.-t)),i*1.6,t)

func sync(view,s,alpha):
	var clock=s.tick-1.+alpha
	var x=s.support
	smoke.visible_instance_count=0
	gas.set_shader_parameter("clock",clock*s.STEP)
	for i in x.posts.size():
		var c=x.posts[i]
		var node=mounts[i]
		node.visible=c.team==view.vision.team or view.vision.visible_at(s,c.at)
		node.position=Arms.p3(s,c.at,.0)
		node.rotation.y=-lerp_angle(c.prev,c.heading,alpha)
	for v in x.armor:vehicle(view,s,v,alpha,clock)
	var fire=view.bursts.fire
	for c in s.sight.smoke:
		if view.vision.enabled and not view.vision.visible_at(s,c.at):
			var edge=false
			for eye in view.vision.eyes:
				var near=c.at.move_toward(eye[1],c.radius)
				if s.Mind.in_view(eye[0],eye[1],near,eye[2]) and s.sight.observed(eye[1],near):
					edge=true
					break
			if not edge:continue
		bank(s,c,clock,view.lite or view.zoom>58.,fire)
	for r in x.rounds:
		var t=clampf((clock-r.born)/r.duration,.0,1.)
		var p=r.point(t)
		if not view.vision.visible_at(s,Vector2(p.x,p.z)):continue
		var width=clampf(view.zoom*.012,.16,.88)
		for i in 4:
			var a=maxf(.0,t-(i+1)*.16/r.duration)
			var b=maxf(.0,t-i*.16/r.duration)
			fire.streak(r.point(a),r.point(b),width,r.kind==Arms.GUN,1.-i*.18,.75-i*.25,1.-i*.25)
