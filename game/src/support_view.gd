extends Node3D
## Shared batches for support weapon equipment, dust and ballistic debris.
## Visual clocks follow simulated time. They never advance combat or RNG.
const Arms=preload("res://src/battle_support.gd")
const Steel=Arms.Steel
const Fleet=preload("res://src/vehicles.gd")
const Road=preload("res://src/roadside.gd")
const METAL=Color("373c37")
const OLIVE=Color("656137")
const BRASS=Color("bb8c45")
var fleet=Fleet.new()
var mounts=[]
var flashes=[]
var box=BoxMesh.new().get_mesh_arrays()
var gear=StandardMaterial3D.new()

func _ready():
	fleet.armor_only=true
	add_child(fleet)
	gear.vertex_color_use_as_albedo=true
	gear.vertex_color_is_srgb=true
	gear.roughness=.82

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
		var foot=Arms.MORTAR_FOOT
		var muzzle=Arms.MORTAR_LIP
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
	flashes.clear()
	for node in mounts:node.queue_free()
	mounts.clear()
	fleet.reset()
	fleet.set_season(view.season.winter)
	for rig in fleet.rigs:
		if rig:rig.node.visible=false
	if s.support:
		for c in s.support.posts:mount(c)

func event(view,e):
	var p:Vector2=e[1]
	if e[0]=="vehicle_shot":
		if e[7]=="mount" and view.vision.visible_at(view.model,e[2]):
			view.bursts.remember(view,e,false)
		else:
			# Queue only the flash for a shot into the fog. Never draw
			# its hidden endpoint or a tracer leading all the way to it.
			flashes.append(e)
		return
	if e[0]=="tank_bloom":view.blasts.erupt(view,p,e[7],e[6],e[5],e[8] if e.size()>8 else -1)
	if p.distance_to(view.focus)>view.zoom*1.48+5.:return
	if e[0]=="breach":
		# Breaches throw material out along the wall without adding a
		# separate fireball to every broken section.
		for offset in [-1.2,.0,1.2]:
			var at=view.point(p+Vector2(0.,offset),e[2]+.34)
			view.aftermath.scatter(at,false,view.season.winter,view.lite)
			view.puff(at,Vector3(.58,1.37,offset*.52),2.53,1.24,Color("99846ab0"))
	else:
		if e[7]-view.model.site.ground(p)<1.5 and (e.size()<9 or e[8]!=view.model.air.Surface.SURF):
			var mark=view.create_sprite(view.earth_mesh,Arms.p3(view.model,p,.042),Color("281c14dd"))
			mark.rotation.x=-PI*.5
			mark.scale=Vector3.ONE*(6.8 if e[2] else 5.3)
			view.stains.append(mark)
			if view.stains.size()>95:view.stains.pop_front().queue_free()

# Simulation events arrive one interpolation interval before the barrel
# reaches its launch pose. Delay the flash, not the actual projectile.
func synchronize_flashes(view,clock:float):
	for i in range(flashes.size()-1,-1,-1):
		var e=flashes[i]
		if clock<e[6]:continue
		flashes.remove_at(i)
		if clock-e[6]>1.5 or e[8].distance_to(view.focus)>view.zoom*1.48+5.:continue
		var origin=view.point(e[8],e[9])
		var axis=e[11] if e[11] is Vector3 else view.point(e[8].direction_to(e[2]))
		if e[7]=="mount":
			view.puff(origin,axis*.98,.37,.093,Color("ffe7a7"))
			continue
		var size=2.3 if e[7]=="main" else 1.25
		view.skies.flash(e[8],.51)
		view.puff(origin,axis*5.,size*.73,.12,Color("fff2cb"))
		view.puff(origin+axis*.38,axis*7.,size*1.21,.17,Color("ff9c3cbe"))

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
	var kick=Steel.recoil(clock-v.last)
	var spring=Steel.spring(travel,lerpf(v.old_speed,v.speed,alpha),kick)
	fleet.display(idx,p,turn,travel,.0,lerpf(v.old_spin,v.spin,alpha),spring,Vector2.ONE*travel,view.zoom<62.)
	r.node.position.y+=s.site.ground(p)
	r.node.basis=Basis(Vector3.UP,-turn)
	r.crown.basis=Basis(Vector3.UP,-angle_difference(turn,head))
	if s.land.has("rolling") and p.x<s.site.CREST:
		# Seat the tracks on the surveyed slope. Rotate about the sprung
		# ring and counter-rotate the crown to preserve both muzzle sockets.
		var dx=s.elevation(p-Vector2.RIGHT*1.6)-s.elevation(p+Vector2.RIGHT*1.6)
		var dz=s.elevation(p-Vector2.DOWN*1.6)-s.elevation(p+Vector2.DOWN*1.6)
		var lean=Basis(Quaternion(Vector3.UP,Vector3(dx,3.2,dz).normalized()))
		var anchor=r.node.basis*(r.cab.transform*r.crown.position)
		var ring=r.node.basis*r.cab.basis
		r.node.position+=anchor-lean*anchor
		r.node.basis=lean*r.node.basis
		r.crown.basis=ring.inverse()*lean.inverse()*ring*r.crown.basis
	r.sliding.transform=Steel.barrel(lerpf(v.old_pitch,v.pitch,alpha),kick)
	r.roof.transform=Steel.mount_frame(lerp_angle(v.old_mount,v.mount,alpha)-head,lerpf(v.old_mg_pitch,v.mg_pitch,alpha))
	r.paint.set_shader_parameter("scorch",1.-v.hp)
	r.paint.set_shader_parameter("hit",1.-smoothstep(.0,2.4,clock-v.hit))
	if r.last.is_finite() and p.distance_to(r.last)>1.45 and absf(r.node.position.y)<.08:
		if p.distance_to(r.last)<4.3 and (not view.vision.enabled or view.vision.team==v.team):
			fleet.track(r.last,p,r.track_angle,turn,true,1.27)
		r.last=Vector2.INF
	if not r.last.is_finite():
		r.last=p
		r.track_angle=turn
	if v.hp<=.0:
		var exhaust=Arms.p3(s,p-Vector2.from_angle(turn)*2.12,1.44)
		view.blasts.wreck(exhaust,(clock-v.destroyed)*s.STEP)

func sync(view,s,alpha):
	var clock=s.tick-1.+alpha+s.aftermath
	var x=s.support
	synchronize_flashes(view,clock)
	for i in x.posts.size():
		var c=x.posts[i]
		var node=mounts[i]
		node.visible=not c.unit.packing and (c.team==view.vision.team or view.vision.visible_at(s,c.at))
		node.position=Arms.p3(s,c.at,.0)
		node.rotation.y=-lerp_angle(c.prev,c.heading,alpha)
	for v in x.armor:vehicle(view,s,v,alpha,clock)
	var fire=view.bursts.fire
	for r in x.rounds:
		var t=clampf((clock-r.born)/r.duration,.0,1.)
		var p=r.point(t)
		if not view.vision.visible_at(s,Vector2(p.x,p.z)):continue
		var width=clampf(view.zoom*.012,.16,.88)
		# Keep a short luminous core at the tube, even when the shell
		# has crossed the camera window between two frames.
		var age=clock-r.born
		if age>=.0 and age<.94:
			var jet=r.start.direction_to(r.point(.001))
			var scale=(1. if r.kind==Arms.GUN else .52)*(1.-smoothstep(.13,.94,age))
			fire.streak(r.start,r.start+jet*(1.78*scale),1.16*scale,true,2.7*scale,.89,.18)
			fire.streak(r.start,r.start+jet*(1.31*scale),.52*scale,true,2.1*scale,.96,.46)
		for i in 4:
			var streak=minf(t,.64/r.duration)
			var a=t-streak*(i+1)*.25
			var b=t-streak*i*.25
			var fade=.35 if age<.64 else .0
			fire.streak(r.point(a),r.point(b),width,r.kind==Arms.GUN,1.-i*.18,lerpf(fade,1.,.75-i*.25),lerpf(fade,1.,1.-i*.25))
