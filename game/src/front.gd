extends Node3D
const Ranks = preload("res://src/ranks.gd")
const Model = preload("res://src/simulation.gd")
const TEAM = [Color("64bceb"),Color("e36851")]
var camera=Camera3D.new()
var sun=DirectionalLight3D.new()
var env=Environment.new()
var ranks=Ranks.new()
var bursts=preload("res://src/battle_fx.gd").new()
var cutaways=[]
var closeup=false
var scenic=[]
var last_draw=Vector2.INF
var last_radius=0.
var camera_last_size=0.
var saved_alpha=1.
var fleet_view=preload("res://src/vehicles.gd").new()
var med_signs=[]
var breezes=[]
var flags=[]
var tracks=preload("res://src/traces.gd").new()
var meadow=preload("res://src/undergrowth.gd").new()
var season=preload("res://src/season.gd").new()
var skies=preload("res://src/atmosphere.gd").new()
var soil_mat=ShaderMaterial.new()
var dust_clock=0.
var effect_time=0.
var track_unit=null
var track_patient=null
var lens=0
var lens_heading=0.
var pin_yaw=0.
var actor=null
var pair_shift=Vector2.ZERO
var street_view=false
var street_cover=MeshInstance3D.new()
var street_snow=MeshInstance3D.new()
var rehearsing=false
var test_run=false
var focus_height=.94
var detailed=false
var marchers=Ranks.new()
var focus=Vector2.ZERO
var zoom=85.
var yaw=.37
var tilt=.89
var target_zoom=85.
var target_yaw=.37
var flag_cloth=[]
var moving=Node3D.new()
var build_count=0
var puffs=[]
var stains=[]
var texture
var fx_mesh
var earth_mesh
var model
var menu=true
var movie_time=0.
var aftermath=preload("res://src/aftermath.gd").new()
var lite=false
var pixel_view=false
var direct=Vector2.ZERO
var column=[]
var tents=[]
var vfx_rng=RandomNumberGenerator.new()
func _ready():
	vfx_rng.seed=1944
	var scene=preload("res://assets/bocage.glb").instantiate()
	add_child(scene)
	var ornament=preload("res://assets/trim.glb").instantiate()
	add_child(ornament)
	for component in scene.get_children()+ornament.get_children():
		if component.name=="Orchard":season.orchard=component
		var detail=ShaderMaterial.new()
		detail.shader=preload("res://src/stipple.gdshader")
		detail.set_shader_parameter("flecks",preload("res://assets/mottle.png"))
		detail.set_shader_parameter("meadow",component.name=="Meadow")
		detail.set_shader_parameter("herb",component.name=="Verge")
		detail.set_shader_parameter("village",component.name in ["Masonry","Rail","Debris","Trim"])
		detail.set_shader_parameter("leaves",1. if component.name in ["Bocage","Orchard","Meadow","Verge"] else 0.)
		component.material_override=detail
		cutaways.append(detail)
		if component.name in ["Bocage","Orchard","Meadow","Verge"]:breezes.append(detail)
		component.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var soil=MeshInstance3D.new()
	var plane=PlaneMesh.new()
	plane.size=Vector2(432,432)
	soil_mat.shader=preload("res://src/loam.gdshader")
	soil_mat.set_shader_parameter("winter_data",preload("res://assets/winter_data.png"))
	soil_mat.set_shader_parameter("ground_data",preload("res://assets/ground_data.png"))
	soil_mat.set_shader_parameter("earth",preload("res://assets/earth.jpg"))
	plane.material=soil_mat
	soil_mat.set_shader_parameter("grit",preload("res://assets/mottle.png"))
	soil.mesh=plane
	soil.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(soil)
	add_child(tracks)
	add_child(meadow)
	meadow.shader.set_shader_parameter("pressure",tracks.pressure)
	ranks.ground_trace=tracks
	var border=MeshInstance3D.new()
	var field=PlaneMesh.new()
	field.size=Vector2(1450,1450)
	field.material=paint("80804d")
	season.margin=field.material
	border.mesh=field
	border.position.y=-.12
	add_child(border)
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("c7c6af")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("cedaed")
	env.ambient_light_energy=.66
	env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled=true
	env.fog_mode=Environment.FOG_MODE_DEPTH
	env.fog_depth_begin=195
	env.fog_depth_end=325
	env.fog_density=.73
	env.fog_light_color=Color("d9d4b8")
	env.fog_depth_curve=1.5
	env.adjustment_enabled=true
	env.adjustment_contrast=1.018
	env.adjustment_saturation=.79
	var air=WorldEnvironment.new()
	air.environment=env
	add_child(air)
	sun.rotation_degrees=Vector3(-38.,38.,0)
	sun.light_energy=.62
	sun.light_color=Color("ffe5b6")
	sun.shadow_enabled=true
	sun.shadow_normal_bias=.5
	sun.shadow_bias=.036
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance=348.
	sun.shadow_blur=1.16
	sun.shadow_opacity=.82
	add_child(sun)
	street_cover.mesh=preload("res://assets/company/cover.res")
	var patina=ShaderMaterial.new()
	patina.shader=preload("res://src/street_surface.gdshader")
	street_cover.material_override=patina
	street_cover.add_child(preload("res://src/street_props.gd").ground_shade())
	street_snow.mesh=preload("res://assets/company/snow_caps.res")
	street_cover.visible=false
	street_snow.visible=false
	add_child(street_cover)
	add_child(street_snow)
	add_child(moving)
	add_child(ranks)
	add_child(bursts)
	add_child(marchers)
	add_child(fleet_view)
	add_child(skies)
	add_child(aftermath)
	add_child(season)
	season.prepare(self)
	for actors in [ranks,marchers]:cutaways.append(actors.shadow)
	for rig in fleet_view.rigs:cutaways.append(rig.base_shadow)
	season.apply(self,true)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.near=1.
	camera.far=480
	add_child(camera)
	camera.current=true
	texture=smoke_texture()
	fx_mesh=quad_mat(true)
	earth_mesh=quad_mat(false)
	for i in 3:
		var pole=make_box(self,point(Model.POSTS[i],2.65),Vector3(.1,5.3,.1),"4a3f34")
		var flag=cloth(pole,Vector3(.98,1.9,0),Vector2(1.95,1.22),Color("dfd6ba"))
		flag_cloth.append(flag)
	for team in 2:
		var p=point(Model.HOMES[team],0)
		make_box(self,p+Vector3.UP*3.1,Vector3(.12,6.2,.12),"544138")
		cloth(self,p+Vector3(1.34,5.2,0),Vector2(2.6,1.59),TEAM[team])

func cloth(parent,pos,sz,col):
	var node=MeshInstance3D.new()
	var flag=PlaneMesh.new()
	flag.orientation=PlaneMesh.FACE_Z
	flag.size=sz
	flag.subdivide_width=12
	flag.subdivide_depth=3
	var m=ShaderMaterial.new()
	m.shader=Shader.new()
	m.shader.code="""
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform float tick=0.;
uniform vec4 dye:source_color;
void vertex(){
	float a=UV.x*8.-tick*5.2+UV.y*.65;
	VERTEX.z+=.28*UV.x*sin(a);
	VERTEX.y+=UV.x*(.082*cos(a*.76)-.116);
	NORMAL=normalize(vec3(-.84*cos(a)*UV.x,0.,1.));
}
void fragment(){
	ALBEDO=dye.rgb; EMISSION=dye.rgb*.34;
}
"""
	m.set_shader_parameter("dye",col)
	node.mesh=flag
	node.material_override=m
	parent.add_child(node)
	node.position=pos
	flags.append(node)
	return node

func quality(low):
	lite=low
	sun.shadow_enabled=not low
	get_viewport().msaa_3d=Viewport.MSAA_DISABLED if low else Viewport.MSAA_2X

func set_pixel_view(enabled:bool):
	# A lower-resolution 3D render target, then bilinear reconstruction.
	# HUD, canvas coordinates, shadows and the simulation stay independent.
	pixel_view=enabled
	var view=get_viewport()
	view.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale=.5 if enabled else 1.
	update_silhouettes()

func update_silhouettes():
	# Approximate standing height in the internal viewport. Hysteresis keeps
	# the two render paths from toggling when zoom hovers near the boundary.
	var budget=16.5 if ranks.compact else 14.5
	var height=get_window().size.y*1.11/maxf(1.,zoom)
	ranks.set_compact(pixel_view and zoom>=36. and height<budget and not menu and not street_view and not rehearsing and not test_run)

func set_season(winter:bool):
	season.apply(self,winter)
	street_snow.visible=street_view and winter

func set_weather(i,immediate=false):
	skies.choose(i,immediate)
	if model:skies.apply(self,0.)

func point(p,h=0.):
	return Vector3(p.x,h,p.y)

func project(p,h=0.):
	return camera.unproject_position(point(p,h))

func ground(p):
	var origin=camera.project_ray_origin(p)
	var dir=camera.project_ray_normal(p)
	var loc=origin-dir*(origin.y/dir.y)
	return Vector2(loc.x,loc.z)

func paint(hex):
	var mat=StandardMaterial3D.new()
	mat.albedo_color=Color(hex)
	mat.roughness=1.
	return mat

func make_box(parent,pos,sz,hex):
	var inst=MeshInstance3D.new()
	var geom=BoxMesh.new()
	geom.size=sz
	geom.material=paint(hex)
	inst.mesh=geom
	inst.position=pos
	parent.add_child(inst)
	return inst

func reset(s,showcase=false):
	for c in moving.get_children():c.queue_free()
	stains.clear()
	med_signs.clear()
	ranks.subject=null
	ranks.companion=null
	pair_shift=Vector2.ZERO
	fleet_view.reset()
	tracks.reset()
	bursts.reset()
	track_unit=null
	track_patient=null
	actor=null
	lens=0
	focus_height=.94
	effect_time=0.
	skies.reset()
	scenic=[]
	movie_time=0.
	aftermath.reset()
	dust_clock=0.
	puffs.clear()
	tents.clear()
	build_count=0
	menu=showcase
	street_cover.visible=street_view
	street_snow.visible=street_view and season.winter
	flag_cloth[1].get_parent().visible=not street_view
	marchers.visible=menu
	ranks.visible=not menu
	model=s
	target_zoom=84. if not s.editing else 213.
	target_yaw=.41 if not s.editing else 0.
	zoom=target_zoom
	yaw=target_yaw
	focus=Vector2(0.,14.) if s.editing else Vector2(-60 if s.side==0 else 60,0)
	tilt=.9
	column.clear()
	if menu:
		for i in 3:
			var group=s.spawn(0,i,Vector2(-30,0),1)
			column.append(group)
		s.units=column.duplicate()
		for i in 7:
			for j in 3:
				var p=Vector2(-12,10)+Vector2(i*1.1,j*1.65)
				if i%2==0:soot(p)
		for p in [Vector2(-24,4),Vector2(-36,9),Vector2(-1,4),Vector2(19,5),Vector2(32,-12)]:
			soot(p)
	if s.mode==Model.BASE and not menu:focus.x= -85 if s.side==0 else 85
	set_view(0.)
	sync(1.)

# The three lenses follow the same live trooper and simulation clock.
func use_lens(index):
	lens=index if actor else 0
	if not actor:return
	lens_heading=actor.visible_heading(saved_alpha)
	var orbit=[.7,1.135,.24][lens]
	target_yaw=yaw+angle_difference(yaw,orbit-lens_heading)
	target_zoom=[4.65,.89,1.68][lens]

func portrait_height(pose):
	var walk=actor.previous_walk.lerp(actor.walking,saved_alpha)
	var leverage=actor.was_impulse.lerp(actor.impulse,saved_alpha)
	var lag=actor.was_follow.lerp(actor.follow,saved_alpha)
	var speed=walk.x
	var seated=smoothstep(.092,.91,pose.x)
	var low=pose.z*(1.-pose.y)
	var rise=.909-(.023+.027*walk.y)*speed-.396*seated-.126*low*(1.-seated)
	rise-=.068*leverage.y+.041*leverage.x+.033*lag.w+.034*sin(PI*seated)
	var bending=.052+(.209*walk.y+.085)*speed*(1.-seated*.93)+.139*leverage.x-.079*leverage.y+.065*lag.x+.161*seated+.288*low*(1.-.86*seated)+.13*sin(PI*seated)
	bending+=actor.brace*.26+.24*actor.work_pose
	var prone=smoothstep(.19,.984,pose.y)
	bending=lerpf(bending,1.322,smoothstep(.0,.72,pose.y))
	var gather=sin(PI*smoothstep(.055,.972,pose.y))
	var x=-.044*seated-.043*low+.052*leverage.x-.072*leverage.y+sin(bending)*.62+.129*gather
	var y=lerpf(rise,.192,prone)+.068*gather+cos(bending)*.605-.034
	if actor.wounded>0.:
		y=lerpf(y,.29+.75*actor.height,actor.down)
		x=lerpf(x,-.61,actor.down)
	return Vector2(x,y)*1.14

func set_view(dt):
	if menu:
		yaw=-.53+sin(movie_time*.072)*.079
		tilt=.59+sin(movie_time*.05)*.018
		focus=Vector2(-8.2,-16.3)+Vector2(2.2*sin(movie_time*.068),1.2*cos(movie_time*.068))
		zoom=45.4
		env.fog_depth_begin=172
		env.fog_depth_end=254.
	else:
		env.fog_depth_begin=195
		env.fog_depth_end=340.
		var speed=1.-exp(-dt*12.5)
		var follow_height=.94
		if actor:
			var at=actor.visible_at(saved_alpha)
			var pose=actor.previous_pose.lerp(actor.motion,saved_alpha)
			follow_height=lerpf(1.02-.17*pose.x,.54,pose.y)
			if actor.wounded>0.:follow_height=.61+actor.height*.54
			if rehearsing and actor:
				var level=smoothstep(.04,.91,pose.y)
				var offset=lerpf(.18,.087,level)+.16*sin(level*PI)
				at+=Vector2.from_angle(actor.visible_heading(saved_alpha))*offset
				focus=at
				follow_height=lerpf(1.05-.204*pose.x,.57,level)
				var drop=smoothstep(.065,.884,lerpf(actor.old_pose.w,actor.down,saved_alpha))
				var link=0. if not ranks.companion else smoothstep(.16,1.,ranks.companion.work_pose)
				focus_height=lerpf(follow_height,.486+.198*link,drop)
				follow_height=focus_height
				var forward=Vector2.from_angle(actor.visible_heading(saved_alpha))
				focus+=forward*(.37*actor.impact_pose.z-offset)*drop
				if ranks.companion:focus+=(ranks.companion.visible_at(saved_alpha)-at).limit_length(1.55)*.281*drop
			elif lens:
				var turn=actor.visible_heading(saved_alpha)
				target_yaw-=angle_difference(lens_heading,turn)
				lens_heading=turn
				var head=portrait_height(pose)
				if lens==1:
					at+=Vector2.from_angle(turn)*head.x
					follow_height=head.y+lerpf(.147,.061,pose.y)
				else:
					at+=Vector2.from_angle(turn)*lerpf(-.056,-.73,pose.y)
					follow_height=lerpf(.357,.209,pose.y)
				focus=focus.lerp(at,1.-exp(-dt*52.))
			else:
				focus=focus.lerp(at,1.-exp(-dt*17.))
		elif track_patient!=null:
			focus=focus.lerp(track_patient.at,1.-exp(-dt*11.))
		elif track_unit!=null:
			var tracked=track_unit.pos if track_unit is Model.Unit else track_unit.visible_at(saved_alpha)
			if test_run:
				focus=tracked
				follow_height=1.31 if track_unit.kind!=2 else 1.16
			elif track_unit is Model.Unit:focus=focus.lerp(tracked,1.-exp(-dt*6.6))
			else:focus=focus.lerp(tracked,1.-exp(-dt*18.))
		focus_height=follow_height if rehearsing else lerpf(focus_height,follow_height,1.-exp(-dt*25.) if lens else speed)
		zoom=lerpf(zoom,target_zoom,speed)
		yaw=lerpf(yaw,target_yaw,speed)
		tilt=lerpf(.72,1.19,clampf((zoom-28.)/152.,0.,1.))
		if zoom<23.:tilt=lerpf(.225,.72,smoothstep(3.,22.,zoom))
		if street_view and not actor:tilt=.868
		if test_run:tilt=.222+.68*smoothstep(5.,29.,zoom)
		if rehearsing and actor:
			var low=maxf(pose_for_camera(),lerpf(actor.old_pose.w,actor.down,saved_alpha))
			tilt=.181+.247*smoothstep(.085,1.,low)+.128*smoothstep(4.,9.,zoom)
		if lens and actor:
			var cinematic=1.-smoothstep(2.2,3.8,zoom)
			tilt=lerpf(tilt,(.134+.119*actor.motion.y) if lens==1 else .275,cinematic)
			env.fog_depth_begin=lerpf(195.,186.25,cinematic)
			env.fog_depth_end=lerpf(340.,204.,cinematic)
		if street_view and actor:
			var head=Vector2.from_angle(actor.visible_heading(saved_alpha))
			var down=smoothstep(.04,.87,lerpf(actor.old_pose.w,actor.down,saved_alpha))
			var pose0=actor.previous_pose.lerp(actor.motion,saved_alpha)
			focus+=head*lerpf(.245,-.11,down)
			follow_height=lerpf(1.13-.22*pose0.x,.51,pose0.y)
			focus_height=lerpf(follow_height-.225*smoothstep(1.78,4.1,zoom),.414,down)
			tilt=lerpf(tilt,.358,down)
			if ranks.companion:
				var dv=ranks.companion.visible_at(saved_alpha)-actor.visible_at(saved_alpha)
				var intended=dv.limit_length(1.83)*.405
				pair_shift=intended if dt<=.0 else pair_shift.lerp(intended,1.-exp(-dt*5.2))
				focus+=pair_shift
				focus_height=lerpf(focus_height,.674,down)
				tilt=lerpf(tilt,.298,down)
			else:pair_shift=Vector2.ZERO
			env.fog_depth_begin=188.4
			env.fog_depth_end=209.
		focus+=direct.rotated(-yaw)*dt*zoom*.88
		focus=focus.clamp(Vector2(-143,-106),Vector2(143,106))
		if not scenic.is_empty():
			if focus!=scenic[0] or target_zoom!=scenic[1] or actor or track_patient or track_unit:
				scenic=[]
			else:tilt=scenic[3]
	if zoom<21. or closeup:
		closeup=zoom<21.
		for mat in cutaways:
			mat.set_shader_parameter("subject",Vector4(focus.x,1.,focus.y,1.-smoothstep(11.,21.,zoom)))
	meadow.update_patch(focus,zoom,effect_time,menu)
	soil_mat.set_shader_parameter("edge",1.-smoothstep(7.,23.,zoom))
	# Tighter depth span improves the parallel shadow map around the subject.
	var intimate=1.-smoothstep(6.,26.,zoom)
	camera.near=lerpf(1.,161.,intimate)
	if lens and actor:camera.near=lerpf(camera.near,177.05,1.-smoothstep(2.1,3.7,zoom))
	var was_subject=ranks.subject
	ranks.subject=actor if actor and ((lens and zoom<3.6) or (rehearsing and zoom<6.) or (not lens and zoom<4.96)) else null
	var reframe=was_subject!=ranks.subject
	if ranks.subject:
		ranks.subject_at=actor.visible_at(saved_alpha)
		ranks.towards=Vector2(sin(yaw),cos(yaw))
		reframe=reframe or absf(angle_difference(pin_yaw,yaw))>.014
	if was_subject or ranks.subject:fleet_view.foreground(self)
	camera.far=lerpf(480.,212.,intimate)
	sun.directional_shadow_max_distance=lerpf(348.,211.,intimate)
	sun.shadow_normal_bias=lerpf(.5,.32,intimate)
	sun.shadow_bias=lerpf(.036,.021,intimate)
	skies.apply(self,dt)
	aftermath.update_view(self)
	camera.size=zoom
	update_silhouettes()
	var n=Vector3(sin(yaw)*cos(tilt),sin(tilt),cos(yaw)*cos(tilt))
	var at_height=scenic[4] if not scenic.is_empty() else focus_height*(1.-smoothstep(7.,20.,zoom))
	camera.position=point(focus,at_height)+n*185.
	camera.rotation=Vector3(-tilt,yaw,0.)
	# Camera motion is also available on pause. Keep the visible instance set
	# up to date even when the simulation clock is stopped.
	if not menu and (reframe or detailed!=(zoom<22.) or focus.distance_squared_to(last_draw)>36. or render_radius()>last_radius+4. or tracks.visible!=(zoom<17.815) or (zoom<18. and absf(zoom-camera_last_size)>.68)):
		sync_infantry(saved_alpha)

func pose_for_camera():
	return lerpf(actor.previous_pose.y,actor.motion.y,saved_alpha) if actor else .0

func render_radius():
	var screen=get_viewport().get_visible_rect().size
	var wide=maxf(1.,screen.x/screen.y)
	return zoom*.5*sqrt(wide*wide+1./pow(sin(tilt),2.))

func sync_infantry(alpha):
	pin_yaw=yaw
	camera_last_size=zoom
	last_draw=focus
	last_radius=render_radius()
	saved_alpha=alpha
	detailed=zoom<22.
	var stamp=maxf(0.,model.age-(1.-alpha)*.1)
	tracks.begin(stamp,focus,zoom,lite)
	ranks.sync(model,alpha,-1.,focus,last_radius+13.,minf(14. if lite else 18.,maxf(9.5,last_radius+3.8)) if detailed else 0.)
	tracks.finish()
	for hit in tracks.dust:
		var dir=Vector2.from_angle(hit.z)
		var p=Vector2(hit.x,hit.y)
		var size=.149+.132*hit.w
		puff(point(p,.067),Vector3(-.2-dir.x*.19,.237,-dir.y*.18),size,.61,Color(.85,.9,.96,.29+hit.w*.16) if season.winter else Color(.674,.574,.426,.165+hit.w*.107).lerp(Color(.64,.73,.79,.21),skies.weights.y))
	tracks.dust.clear()

func smoke_texture():
	var im=Image.create(96,96,false,Image.FORMAT_RGBA8)
	var noise=FastNoiseLite.new()
	noise.seed=787
	noise.frequency=.1
	for y in 96:
		for x in 96:
			var d=Vector2(x-48,y-48).length()/47.
			var cloud=noise.get_noise_2d(x,y)
			im.set_pixel(x,y,Color(1.,1.,1.,clampf((1.-d)*1.6+cloud*.39,0.,1.)*clampf((1.-d)*3.,0.,1.)))
	return ImageTexture.create_from_image(im)

func quad_mat(billboard):
	var q=QuadMesh.new()
	var mat=StandardMaterial3D.new()
	mat.albedo_texture=texture
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	if billboard:
		mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale=true
	q.material=mat
	return q

func create_sprite(mesh,p,col):
	var node=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=mesh.material.duplicate()
	node.material_override.albedo_color=col
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	moving.add_child(node)
	node.position=p
	return node

func soot(p):
	var mark=create_sprite(earth_mesh,point(p,.034),Color(.14,.099,.071,.86))
	mark.rotation.x=-PI/2
	mark.scale=Vector3.ONE*vfx_rng.randf_range(3.,6.2)
	stains.append(mark)
	if stains.size()>95:stains.pop_front().queue_free()

func puff(p,vel,sz,dur,col,offset=0.):
	if puffs.size()>(94 if lite else 169):return
	var n=create_sprite(fx_mesh,p,col)
	n.scale=Vector3.ONE*sz
	puffs.append([n,p,vel,sz,dur,col,offset])

func armor_effect(p,wreck):
	if wreck:soot(p)
	skies.flash(p,.84 if wreck else .47)
	if p.distance_to(focus)>zoom*1.25:return
	aftermath.scatter(point(p,1.2),wreck,false,lite)
	var q=point(p,2.1)
	if wreck:
		puff(q,Vector3.UP*2.35,6.7,.45,Color("ffb564"))
		for i in 5:
			var a=i*TAU/5.
			puff(q,Vector3(cos(a)*1.8-1.,2.+.17*i,sin(a)*1.87),3.7,3.8,Color(.18,.15,.13,.61))
	else:
		puff(q,Vector3(.34,1.56,.14),2.93,.17,Color("fff1a7"))
		puff(q,Vector3(-1.,1.24,.94),1.69,1.33,Color(.63,.55,.44,.49))
	for j in 4:
		var a=vfx_rng.randf_range(0.,TAU)
		puff(q,Vector3(cos(a)*4.88,2.+j*.3,sin(a)*4.88),.275,.49,Color("f6c471"))

func ground_contact(p):
	if zoom>27. or p.distance_squared_to(focus)>88.:return
	var c=Color(.87,.899,.918,.29) if season.winter else Color(.663,.584,.469,.19)
	var size=.29 if lite else .37
	for i in 2:
		var dir=Vector3(.34-i*.63,.217+i*.054,.18-i*.23)
		puff(point(p,.065)+dir*.38,dir,size,.41+i*.14,c)

func hit(p,heavy):
	if heavy:soot(p)
	skies.flash(p,.65 if heavy else .21)
	if p.distance_to(focus)>zoom*1.4:return
	aftermath.scatter(point(p),heavy,season.winter or skies.weights.y>.5,lite)
	var x=point(p,.49)
	var amount=4 if heavy else 2
	var mult=1.7 if heavy else .74
	puff(x+Vector3.UP*.7,Vector3.UP*2.,3.3*mult,.33,Color("ffb456"))
	puff(x+Vector3.UP*1.,Vector3.UP*2.7,2.4*mult,.24,Color("ffefd1"))
	if heavy:
		puff(x,Vector3(-1.5,2.41,.4),4.6,4.35,Color(.18,.16,.13,.76))
	for i in amount:
		var a=vfx_rng.randf_range(0,TAU)
		var v=Vector3(sin(a),vfx_rng.randf_range(1.6,3.8),cos(a))*mult
		puff(x,v,1.84*mult,vfx_rng.randf_range(1.57,3.44),[Color("564833ce"),Color("b2a183c6")][i%2].lerp(Color("95a7afa0"),skies.weights.y*.86))

func simulate_fx(dt):
	movie_time+=dt
	effect_time+=dt
	soil_mat.set_shader_parameter("time_field",effect_time)
	skies.step(dt)
	aftermath.step(dt)
	for i in flags.size():flags[i].material_override.set_shader_parameter("tick",effect_time+i*1.1)
	for j in range(med_signs.size()-1,-1,-1):
		var pulse=med_signs[j]
		pulse[1]+=dt
		if pulse[1]>1.38:
			pulse[0].queue_free()
			med_signs.remove_at(j)
		else:
			pulse[0].position.y=2.2+pulse[1]*1.3
			pulse[0].scale=Vector3.ONE*maxf(.001,sin(pulse[1]*PI/1.38)*.91)
			pulse[0].rotation=camera.rotation
	dust_clock-=dt
	if not menu and not lite and dust_clock<=0 and zoom>=14. and zoom<106:
		dust_clock=.24
		var amount=0
		for u in model.units:
			if u.aboard or u.alive<=0 or u.pos.distance_to(focus)>zoom*.85:continue
			if u.entrench>0 or u.pos.distance_squared_to(u.last)>.02:
				var p=u.people[(int(effect_time*5)+u.id)%u.people.size()].at
				puff(point(p,.13),Vector3(-.61,.39,.2),.93,1.15,Color(.795,.843,.917,.153) if season.winter else Color(.72,.63,.49,.21).lerp(Color(.56,.64,.71,.077),skies.weights.y))
				amount+=1
				if amount>7:break
	if menu:
		for j in column.size():
			var u=column[j]
			for i in u.people.size():
				var m=u.people[i]
				var dx=fposmod(movie_time*2.68+j*34.0+(i/2)*2.19+23,102.)-52.
				m.prev=m.at
				m.at=Vector2(dx,sin(dx*.045)*1.6+(i%2-.5)*1.7+.26*sin(i*7.61))
				m.face=0.
				m.heading=0.
				m.stride=.81
				m.gait=dx*3.77
				m.walking=Vector3(1.,.32,0.)
				m.step_cycle=dx*3.56+i*1.81
		marchers.sync(model,1.,movie_time)
		fleet_view.showcase(movie_time)
	for i in range(puffs.size()-1,-1,-1):
		var f=puffs[i]
		f[6]+=dt
		var t=f[6]/f[4]
		if t>=1:
			f[0].queue_free()
			puffs.remove_at(i)
		else:
			f[0].position=f[1]+f[2]*f[6]*(1.-.49*t)+Vector3(-.43,.07,.17)*f[6]*f[6]
			f[0].scale=Vector3.ONE*(f[3]*(.81+t*2.7))
			f[0].material_override.albedo_color=Color(f[5],f[5].a*(1.-t))
	for i in 3:
		flag_cloth[i].rotation.y=.13*sin(movie_time*2+i)-.29

func healed(pos):
	if pos.distance_to(focus)>zoom or med_signs.size()>8:return
	var cross=Node3D.new()
	moving.add_child(cross)
	cross.position=point(pos,2.1)
	for sz in [Vector3(.25,1.14,.085),Vector3(1.14,.25,.085)]:
		var b=make_box(cross,Vector3.ZERO,sz,"96e1b4")
		b.mesh.material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		b.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	med_signs.append([cross,0.])

func trench(pos):
	var base=Node3D.new()
	moving.add_child(base)
	base.position=point(pos)
	for i in 9:
		var k=i-4
		var x=abs(k)*.35
		make_box(base,Vector3(x,.043,k*1.25),Vector3(2.5,.074,1.39),"4c3926")
		for s in [-1,1]:
			var h=vfx_rng.randf_range(.42,.78)
			make_box(base,Vector3(x+s*1.32,h*.5,k*1.25),Vector3(.67,h,1.27),"745b39")
			make_box(base,Vector3(x+s*1.32,h,k*1.25),Vector3(.79,.18,1.23),"a59167")

func facility(s):
	var base=Node3D.new()
	base.position=point(s.pos)
	moving.add_child(base)
	make_box(base,Vector3(0,1.1,0),Vector3(7,2.2,5.8),["73674a","635843","aaa27f"][s.kind])
	for j in [-1,1]:
		var tile=make_box(base,Vector3(0,2.86,j*1.51),Vector3(7.46,.21,3.5),"6c694c")
		tile.rotation.x=j*.42
	make_box(base,Vector3(0,1,2.92),Vector3(1.55,2.01,.08),"343934")
	make_box(base,Vector3(0,3.6,0),Vector3(1.43,.22,.93),TEAM[s.team])
	tents.append(base)

func sync(alpha):
	if not menu:
		sync_infantry(alpha)
		bursts.sync(self,model,alpha)
		fleet_view.sync(self,model,alpha)
		if ranks.subject:fleet_view.foreground(self)
	for i in 3:
		var o=model.owner[i]
		flag_cloth[i].material_override.set_shader_parameter("dye",TEAM[o] if o>=0 else Color("e2d4b6"))
	while tents.size()<model.structures.size():facility(model.structures[tents.size()])
	for i in tents.size():
		tents[i].scale.y=1.-.91*(model.structures[i].timer/8.)

