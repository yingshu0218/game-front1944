extends Node3D
const FieldMesh=preload("res://src/fieldworks_mesh.gd")
const Ranks = preload("res://src/ranks.gd")
const Model = preload("res://src/simulation.gd")
const TEAM = [Color("64bceb"),Color("e36851")]
var camera=Camera3D.new()
var sun=DirectionalLight3D.new()
var env=Environment.new()
var ranks=Ranks.new()
var vision=preload("res://src/field_vision.gd").new()
var haze=preload("res://src/smoke_view.gd").new()
var blasts=preload("res://src/blast_view.gd").new()
var support_view=preload("res://src/support_view.gd").new()
var damage_nodes=[{},{},{},{}]
var damage_seen=[0,0,0,0]
var bursts=preload("res://src/battle_fx.gd").new()
var cutaways=[]
var closeup=false
var last_draw=Vector2.INF
var last_radius=0.
var camera_last_size=0.
var saved_alpha=1.
var med_signs=[]
var breezes=[]
var flags=[]
var battle_time=.0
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
var focus_height=.94
var detailed=false
var focus=Vector2.ZERO
var zoom=85.
var yaw=.37
var tilt=.89
var target_zoom=85.
# A high-resolution wheel can send many button presses for one movement.
# Spend at most two notches immediately, then refill in real camera time.
const WHEEL_RATE=14.
const WHEEL_BURST=2.
var wheel_credit:=WHEEL_BURST
var wheel_time:=0
var wheel_direction:=0
var target_yaw=.37
var flag_cloth=[]
var moving=Node3D.new()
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
var vfx_rng=RandomNumberGenerator.new()
var village=Node3D.new()
var ridge=Node3D.new()
var coast=Node3D.new()
var pine=Node3D.new()
var pine_ground
var pine_data
var pine_feet=PackedVector2Array()
var soil=MeshInstance3D.new()
var border=MeshInstance3D.new()
var village_ground
var ridge_ground
var edges=[null,null,null,null]
var surveys=[null,null,null,null]
var ridge_data
var coast_ground
var coast_data
var forest_feet=PackedVector2Array()

func prepare_materials(components,open_field:bool):
	for component in components:
		var scene=Model.RIDGE if open_field else Model.VILLAGE
		if component.get_parent()==coast:scene=Model.COAST
		if component.get_parent()==pine:scene=Model.PINE
		if component.name in ["GardenWalls","Fieldworks","SeaObstacles"]:
			damage_nodes[scene][str(component.name)]=component
		if component.name=="Orchard":season.orchard=component
		var detail=ShaderMaterial.new()
		detail.shader=preload("res://src/stipple.gdshader")
		detail.set_shader_parameter("flecks",preload("res://assets/mottle.png"))
		detail.set_shader_parameter("meadow",component.name=="Meadow")
		detail.set_shader_parameter("low_wall",component.name in ["Rail","GardenWalls","Fieldworks"])
		detail.set_shader_parameter("herb",component.name=="Verge")
		detail.set_shader_parameter("village",component.name in ["Masonry","GardenWalls","Rail","Debris","Trim"])
		detail.set_shader_parameter("leaves",1. if component.name in ["Bocage","Orchard","Meadow","Verge"] else 0.)
		component.material_override=detail
		detail.set_shader_parameter("on_ridge",open_field)
		detail.set_shader_parameter("concrete",component.name=="Breakwater")
		if component.name=="GardenWalls" and component.get_parent()!=coast:
			detail.set_shader_parameter("raised",true)
			if not surveys[scene]:surveys[scene]=Model.FIELDS[scene].survey.texture()
			detail.set_shader_parameter("relief_map",surveys[scene])
		# Follow cameras cut through the roof, never the trench floor,
		# sandbags or sill that the soldier is resting the weapon on.
		if component.get_parent()==coast:
			if component.name in ["Fieldworks","TrenchBoards"]:
				detail.set_shader_parameter("keep_below",Model.Coast.HEIGHT+1.62)
			elif component.name=="Breakwater":
				detail.set_shader_parameter("keep_below",Model.Coast.HEIGHT+.705)
		cutaways.append(detail)
		if component.name in ["Bocage","Orchard","Meadow","Verge"]:breezes.append(detail)
		component.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if open_field else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func refresh_damage():
	var scene=model.scenario
	var broken=model.support.broken if model.support else {}
	if damage_seen[scene]==broken.size():return
	damage_seen[scene]=broken.size()
	var nodes=damage_nodes[scene]
	var section=FieldMesh.new().build(model.site,broken,scene in [Model.COAST,Model.PINE])
	nodes.Fieldworks.mesh=section.mesh
	section.free()
	if scene==Model.COAST:
		var maker=preload("res://src/coast_mesh.gd").new()
		maker.tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		maker.barriers(broken)
		nodes.SeaObstacles.mesh=maker.tool.commit()
	else:
		var road=preload("res://src/roadside.gd").build(model.roadside,broken,model.site,scene==Model.VILLAGE)
		nodes.GardenWalls.mesh=road.mesh
		road.free()

func select_terrain(s):
	var field_battle=s.scenario==Model.RIDGE
	var on_coast=s.scenario==Model.COAST
	var in_pines=s.scenario==Model.PINE
	if in_pines and not pine_ground:
		var maker=preload("res://src/pine_mesh.gd").new()
		maker.plant(pine)
		pine_feet=maker.forest_feet
		pine.add_child(preload("res://src/roadside.gd").build(s.roadside,{},s.site))
		prepare_materials(pine.get_children(),true)
		pine_ground=FieldMesh.terrain(s.site)
		pine_ground.surface_set_material(0,soil_mat)
		pine_data=ImageTexture.create_from_image(maker.soil)
	if in_pines and s.opening:s.opening.index_trees(s,pine_feet)
	if on_coast and not coast_ground:
		var maker=preload("res://src/coast_mesh.gd").new()
		maker.populate(coast,s)
		prepare_materials(coast.get_children(),true)
		coast_ground=FieldMesh.terrain(s.site)
		coast_ground.surface_set_material(0,soil_mat)
		coast_data=ImageTexture.create_from_image(maker.soil)
	if field_battle and not ridge_ground:
		var maker=preload("res://src/ridge_mesh.gd").new()
		ridge.add_child(maker.build(s))
		forest_feet=maker.forest_feet
		ridge.add_child(preload("res://src/roadside.gd").build(s.roadside,{},s.site))
		ridge.add_child(FieldMesh.new().build(s.site))
		prepare_materials(ridge.get_children(),true)
		ridge_ground=FieldMesh.terrain(s.site)
		ridge_ground.surface_set_material(0,soil_mat)
		ridge_data=ImageTexture.create_from_image(maker.soil)
	if field_battle and s.opening:s.opening.index_trees(s,forest_feet)
	pine.visible=in_pines
	village.visible=s.scenario==Model.VILLAGE
	ridge.visible=field_battle
	coast.visible=on_coast
	border.position.y=-1.35 if on_coast else -3.5
	soil.mesh=[village_ground,ridge_ground,coast_ground,pine_ground][s.scenario]
	soil_mat.set_shader_parameter("ground_data",[preload("res://assets/ground_data.png"),ridge_data,coast_data,pine_data][s.scenario])
	soil_mat.set_shader_parameter("on_ridge",field_battle or on_coast or in_pines)
	soil_mat.set_shader_parameter("surf_limit",Model.Coast.SEA_LIMIT)
	soil_mat.set_shader_parameter("coast",on_coast)
	if not on_coast:
		if not edges[s.scenario]:
			edges[s.scenario]=preload("res://src/field_margins.gd").new().bake(s)
		soil_mat.set_shader_parameter("verge",edges[s.scenario])
	meadow.shader.set_shader_parameter("on_ridge",field_battle or in_pines)
	meadow.shader.set_shader_parameter("rolling",not on_coast)
	if not on_coast:meadow.shader.set_shader_parameter("relief_map",surveys[s.scenario])
	meadow.shader.set_shader_parameter("earth",pine_data if in_pines else (ridge_data if field_battle else preload("res://assets/earth.jpg")))
	for i in flag_cloth.size():
		flag_cloth[i].get_parent().position.y=2.65+s.elevation(Model.POSTS[i])
	for shader in [ranks.mat,ranks.distant]:
		shader.set_shader_parameter("ramp_limits",Vector3(s.site.FOOT,s.site.CREST,s.site.HEIGHT) if on_coast else Vector3.ZERO)
	tracks.site=s.site
	bursts.fire.site=s.site
	season.apply(self,village.visible)
	if on_coast:season.margin.albedo_color=Color("657f82")

func _ready():
	vfx_rng.seed=1944
	add_child(village)
	add_child(ridge)
	ridge.visible=false
	add_child(pine)
	pine.visible=false
	add_child(coast)
	coast.visible=false
	var scene=preload("res://assets/bocage.glb").instantiate()
	village.add_child(scene)
	var ornament=preload("res://assets/trim.glb").instantiate()
	village.add_child(ornament)
	ornament.add_child(preload("res://src/roadside.gd").build(Model.Works.terrain().roadside,{},Model.Works,true))
	ornament.add_child(FieldMesh.new().build())
	prepare_materials(scene.get_children()+ornament.get_children(),false)
	var plane=FieldMesh.terrain()
	soil_mat.shader=preload("res://src/loam.gdshader")
	soil_mat.set_shader_parameter("winter_data",preload("res://assets/winter_data.png"))
	soil_mat.set_shader_parameter("ground_data",preload("res://assets/ground_data.png"))
	soil_mat.set_shader_parameter("earth",preload("res://assets/earth.jpg"))
	plane.surface_set_material(0,soil_mat)
	soil_mat.set_shader_parameter("grit",preload("res://assets/mottle.png"))
	village_ground=plane
	soil.mesh=plane
	soil.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(soil)
	add_child(tracks)
	add_child(meadow)
	meadow.shader.set_shader_parameter("pressure",tracks.pressure)
	ranks.ground_trace=tracks
	var field=PlaneMesh.new()
	field.size=Vector2(1450,1450)
	field.material=paint("80804d")
	season.margin=field.material
	border.mesh=field
	# Keep the distant snow plane below the trenches and the deepest crater floor.
	border.position.y=-1.35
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
	add_child(moving)
	add_child(ranks)
	add_child(bursts)
	add_child(support_view)
	add_child(haze)
	add_child(blasts)
	add_child(skies)
	add_child(aftermath)
	add_child(season)
	season.prepare(self)
	cutaways.append(ranks.shadow)
	season.apply(self,true)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.near=1.
	camera.far=480
	add_child(camera)
	camera.current=true
	texture=smoke_texture()
	fx_mesh=quad_mat(true)
	earth_mesh=quad_mat(false)
	for i in Model.POSTS.size():
		var pole=make_box(self,point(Model.POSTS[i],2.65),Vector3(.1,5.3,.1),"4a3f34")
		var flag=cloth(pole,Vector3(.98,1.9,0),Vector2(1.95,1.22),Color("dfd6ba"))
		flag_cloth.append(flag)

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
	ranks.set_compact(pixel_view and zoom>=36. and height<budget and not menu)

func set_season(winter:bool):
	season.apply(self,winter)

func set_weather(i,immediate=false):
	skies.choose(i,immediate)
	if model:skies.apply(self,0.)

func point(p,h=0.):
	return Vector3(p.x,h,p.y)

func project(p,h=0.):
	return camera.unproject_position(point(p,h))

func surface_project(p,h=.0):
	return project(p,model.elevation(p)+h)

func plane(p):
	var origin=camera.project_ray_origin(p)
	var dir=camera.project_ray_normal(p)
	var loc=origin-dir*(origin.y/dir.y)
	return Vector2(loc.x,loc.z)

func ground(p):
	var low=plane(p)
	if not coast.visible:
		if not model or low.x>model.site.CREST+12.:return low
		var direction=camera.project_ray_normal(p)
		var slope=Vector2(direction.x,direction.z)/direction.y
		var at=low
		for j in 5:at=low+slope*model.elevation(at)
		return at
	# Intersect the first terrain face under the cursor, not a sea-level
	# plane several metres behind the soldier selected on the bluff.
	var ray=camera.project_ray_normal(p)
	var high=low+Vector2(ray.x,ray.z)*(Model.Coast.HEIGHT/ray.y)
	if high.x>=Model.Coast.CREST:return high
	if maxf(high.x,low.x)<=Model.Coast.FOOT:return low
	var previous=1.
	for j in range(1,17):
		var t=1.-float(j)/16.
		if model.elevation(low.lerp(high,t))>=t*Model.Coast.HEIGHT:
			for i in 6:
				var mid=(t+previous)*.5
				if model.elevation(low.lerp(high,mid))>=mid*Model.Coast.HEIGHT:t=mid
				else:previous=mid
			return low.lerp(high,t)
		previous=t
	return low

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

func change_side(team:int):
	# Remove transient visual evidence from the previous point of view.
	bursts.reset()
	blasts.reset()
	skies.glow=Vector4.ZERO
	skies.apply(self,.0)
	tracks.reset()
	for item in puffs:
		if is_instance_valid(item[0]):item[0].queue_free()
	puffs.clear()
	for mark in stains:mark.queue_free()
	stains.clear()
	for pulse in med_signs:pulse[0].queue_free()
	med_signs.clear()
	support_view.clear_tracks()
	vision.update(model,team)
	sync(saved_alpha)

func reset(s):
	vision.reset()
	ranks.vision=vision
	for c in moving.get_children():c.queue_free()
	stains.clear()
	med_signs.clear()
	ranks.subject=null
	ranks.companion=null
	tracks.reset()
	bursts.reset()
	blasts.reset()
	track_unit=null
	track_patient=null
	actor=null
	lens=0
	focus_height=.94
	effect_time=0.
	skies.reset()
	movie_time=0.
	aftermath.reset()
	dust_clock=0.
	puffs.clear()
	menu=false
	model=s
	select_terrain(s)
	support_view.deploy(self,s)
	target_zoom=64.
	target_yaw=.0
	zoom=target_zoom
	yaw=target_yaw
	focus=Vector2.ZERO
	tilt=.86
	set_view(0.)
	sync(1.)

# The three lenses follow the same live trooper and simulation clock.
func use_lens(index):
	lens=index if actor else 0
	if not actor:return
	wheel_direction=0
	lens_heading=actor.visible_heading(saved_alpha)
	var orbit=[.7,1.135,.24][lens]
	target_yaw=yaw+angle_difference(yaw,orbit-lens_heading)
	target_zoom=[4.65,.89,1.68][lens]

func scroll_zoom(direction:int,factor:float,fine:bool,now:int):
	# Fractional wheel deltas stay fractional. A zero means this device
	# reports just the button. Discard excess input instead of queuing it.
	if direction!=wheel_direction:
		wheel_credit=WHEEL_BURST
	else:
		wheel_credit=minf(WHEEL_BURST,wheel_credit+maxi(0,now-wheel_time)*.001*WHEEL_RATE)
	wheel_direction=direction
	wheel_time=now
	var amount=minf(wheel_credit,clampf(absf(factor),.0,1.) if factor!=.0 else 1.)
	if amount<=.0:return
	wheel_credit-=amount
	# The head and foot lenses start inside the normal near limit. Keep
	# their framing while nudging the wheel and blend back on the way out.
	var nearest=.78 if lens and actor else minf(target_zoom,2.75)
	var furthest=maxf(146. if model.scenario==Model.COAST else 116.,380./get_viewport().get_visible_rect().size.aspect())
	var ratio=1.015 if fine else 1.06
	target_zoom=clampf(target_zoom*pow(ratio,direction*amount),nearest,furthest)
	if lens and target_zoom>=3.8:lens=0

func fall_weight(member):
	var phase=Model.Response.visible_fall(member,lerpf(member.old_pose.w,member.down,saved_alpha))
	return smoothstep(.10,Model.Response.contact_phase(member)+.08,phase)

func portrait_height(pose,member):
	var walk=member.previous_walk.lerp(member.walking,saved_alpha)
	var leverage=member.was_impulse.lerp(member.impulse,saved_alpha)
	var lag=member.was_follow.lerp(member.follow,saved_alpha)
	var speed=walk.x
	var seated=smoothstep(.092,.91,pose.x)
	var low=pose.z*(1.-pose.y)
	# Follow the mean chest height rather than the individual foot strikes.
	var travel=speed*(1.-seated*.93)
	var running=walk.y*travel
	var rise=.909-(.018+.015*walk.y)*speed-.396*seated-.126*low*(1.-seated)*(1.-.58*running)
	rise-=.041*leverage.x+.016*lag.w+.034*sin(PI*seated)
	var bending=.052+(.129*walk.y+.065)*travel+.102*leverage.x+.048*maxf(.0,lag.x)+.161*seated
	bending+=.288*low*(1.-.86*seated)*(1.-.60*running)+.13*sin(PI*seated)
	bending+=member.brace*.26+.24*member.work_pose
	var shape=member.action.old_high.lerp(member.action.high,saved_alpha)
	var alt=member.action.old_low.lerp(member.action.low,saved_alpha)
	rise=lerpf(rise,.405,shape.z)
	rise=lerpf(rise,.735,shape.y)
	bending=lerpf(bending,.50,shape.z+shape.y)
	var prone=smoothstep(.19,.984,pose.y)
	# Keep the portrait and the leader's callout with the shoulders on
	# a stop. Aiming reduces forward pitch, but not the dip of the hips.
	var shift=member.previous_transfer.lerp(member.stance_transfer,saved_alpha)
	var dive=shift.y*(1.-shift.z)
	var carry=maxf(.0,-lag.x)
	var dip=sin(PI*smoothstep(.04,.94,seated))*(1.-pose.y)*(1.-shift.w)
	var support=(1.-alt.x)*(1.-lerpf(member.old_pose.w,member.down,saved_alpha))
	var load_scale=(1.-.81*seated)*support
	var aim=lerpf(member.old_lift,member.lift,saved_alpha)
	bending=lerpf(bending,1.322,smoothstep(.014,.73-.144*dive+.13*shift.z,pose.y))
	bending+=(.178*carry-.047*leverage.y+.052*absf(leverage.z)+.111*dip)*(1.-.56*aim)*support
	var gather=sin(PI*smoothstep(.055,.972,pose.y))
	var x=-.044*seated-.043*low+.052*leverage.x+sin(bending)*.62+.129*gather
	x+=(.106*carry-.068*leverage.y)*load_scale+(.041*gather*dive-.055*dip)*support
	var y=lerpf(rise,.192,prone)+.068*gather+cos(bending)*.605-.034
	y-=(.087*leverage.y+.034*carry+.055*absf(leverage.z))*load_scale+.027*dip*support
	y=lerpf(y,(lerpf(member.action.old_level,member.action.level,saved_alpha)+.101)/1.14,alt.x)
	if member.down>0. or member.old_pose.w>0.:
		var side=member.impact_pose.w
		var rest_x=(.73 if side>.75 else (-.53 if side>.25 else -.73))+.08*member.impact_pose.z
		y=lerpf(y,.29+.75*member.height,fall_weight(member))
		x=lerpf(x,rest_x,fall_weight(member))
	return Vector2(x,y)*1.14

# Same interpolation and posture as the close camera, including the
# shoulder sliding out from cover and the floor of a fighting bay.
func head_location(member)->Vector3:
	var at=member.visible_at(saved_alpha)
	var shape=member.action.pose(member,saved_alpha)
	var head=portrait_height(shape,member)
	var lean=lerpf(member.was_peek,member.peek,saved_alpha)
	var offset=Vector2(head.x,.29*lean).rotated(member.visible_heading(saved_alpha))
	var y=head.y+model.site.ground(at)+lerpf(member.was_arc.y,member.arc.y,saved_alpha)
	var dip=member.lookout.old.lerp(member.lookout.pose,saved_alpha).z
	return point(at+offset,y-.092*dip)

func helmet(member):
	var head=head_location(member)
	return project(Vector2(head.x,head.z),head.y+.335)

func set_view(dt,paused_view=false):
	if menu:
		# Use a close view of the initial roster, without running a second
		# simulation or advancing anyone before the start button.
		var subject=model.groups[model.defender][1].people[2]
		yaw=-.74+sin(movie_time*.134)*.052
		tilt=.37+sin(movie_time*.11)*.012
		zoom=3.75
		if model.scenario==Model.RIDGE:
			yaw=-1.03+sin(movie_time*.12)*.055
			tilt=.41+sin(movie_time*.11)*.012
			zoom=4.65
		elif model.scenario==Model.PINE:
			subject=model.groups[model.defender][1].people[4]
			yaw=.62+sin(movie_time*.12)*.045
			tilt=.52+sin(movie_time*.11)*.012
			zoom=4.9
		elif model.scenario==Model.COAST:
			subject=model.groups[model.defender][0].people[2]
			yaw=-1.23+sin(movie_time*.12)*.055
			tilt=.195+sin(movie_time*.11)*.009
			zoom=7.25
		focus=subject.at-Vector2.from_angle(-yaw)*(zoom*get_viewport().get_visible_rect().size.aspect()*.19)
		focus_height=.85
		if model.scenario==Model.PINE:focus_height=.36
		if model.scenario==Model.COAST:focus_height=1.36+Model.Coast.HEIGHT
		env.fog_depth_begin=172
		env.fog_depth_end=254.
	else:
		env.fog_depth_begin=195
		env.fog_depth_end=340.
		var speed=1.-exp(-dt*12.5)
		var follow_height=.94
		if actor:
			var at=actor.visible_at(saved_alpha)
			var pose=actor.action.pose(actor,saved_alpha)
			follow_height=lerpf(1.02-.17*pose.x,.54,pose.y)
			follow_height=lerpf(follow_height,.35+actor.height*.74,fall_weight(actor))
			if lens:
				var turn=actor.visible_heading(saved_alpha)
				target_yaw-=angle_difference(lens_heading,turn)
				lens_heading=turn
				var head=portrait_height(pose,actor)
				if lens==1:
					var lean=lerpf(actor.was_peek,actor.peek,saved_alpha)
					at+=Vector2(head.x,.29*lean).rotated(turn)
					follow_height=head.y+lerpf(.147,.061,pose.y)
				else:
					at+=Vector2.from_angle(turn)*lerpf(-.056,-.73,pose.y)
					follow_height=lerpf(.357,.209,pose.y)
				focus=focus.lerp(at,1.-exp(-dt*52.))
			else:
				focus=focus.lerp(at,1.-exp(-dt*17.))
			follow_height+=model.site.ground(actor.visible_at(saved_alpha))
			follow_height+=lerpf(actor.was_arc.y,actor.arc.y,saved_alpha)*.77
			if actor.body!=null:
				var physical=actor.body
				var blend=physical.weight(model.tick-1.+saved_alpha+model.aftermath,actor)
				var face=physical.at(Model.Ragdoll.HEAD,saved_alpha)
				var ribs=physical.at(Model.Ragdoll.CHEST,saved_alpha)
				var track=ribs.lerp(face,.81 if lens==1 else .21)
				follow_height=lerpf(follow_height,track.y+.105,blend)
				focus=focus.lerp(Vector2(track.x,track.z),blend*speed)
		elif track_patient!=null:
			focus=focus.lerp(track_patient.at,1.-exp(-dt*11.))
		elif track_unit!=null:
			focus=focus.lerp(track_unit.visible_center(saved_alpha),1.-exp(-dt*6.6))
		focus_height=lerpf(focus_height,follow_height,1.-exp(-dt*25.) if lens else speed)
		zoom=lerpf(zoom,target_zoom,speed)
		yaw=lerpf(yaw,target_yaw,speed)
		tilt=lerpf(.72,1.19,clampf((zoom-28.)/152.,0.,1.))
		# Keep all platoons above the command bar in beach overview.
		if model.scenario==Model.COAST:tilt=lerpf(tilt,.84,smoothstep(90.,142.,zoom))
		if zoom<23.:tilt=lerpf(.225,.72,smoothstep(3.,22.,zoom))
		if actor and not lens:
			# Look past nearby silhouettes while following a fallen actor.
			var down=lerpf(actor.old_pose.w,actor.down,saved_alpha)
			tilt=lerpf(tilt,.79,smoothstep(.38,1.,down)*(1.-smoothstep(5.,12.,zoom)))
		if lens and actor:
			var cinematic=1.-smoothstep(2.2,3.8,zoom)
			tilt=lerpf(tilt,(.134+.119*actor.motion.y) if lens==1 else .275,cinematic)
			env.fog_depth_begin=lerpf(195.,186.25,cinematic)
			env.fog_depth_end=lerpf(340.,204.,cinematic)
		focus+=direct.rotated(-yaw)*dt*zoom*.88
		var flank=82. if model.scenario==Model.COAST else 48.
		focus=focus.clamp(Vector2(Model.Bounds.LOW.x+2.,-flank),Vector2(100,flank))
	if zoom<21. or closeup:
		closeup=zoom<21. and not (menu and coast.visible)
		for mat in cutaways:
			mat.set_shader_parameter("subject",Vector4(focus.x,model.elevation(focus)+1.,focus.y,1.-smoothstep(11.,21.,zoom) if closeup else .0))
	meadow.update_patch(focus,zoom,effect_time,menu or coast.visible)
	soil_mat.set_shader_parameter("edge",1.-smoothstep(7.,23.,zoom))
	# Tighter depth span improves the parallel shadow map around the subject.
	var intimate=1.-smoothstep(6.,26.,zoom)
	camera.near=lerpf(1.,161.,intimate)
	if lens and actor:camera.near=lerpf(camera.near,177.05,1.-smoothstep(2.1,3.7,zoom))
	var was_subject=ranks.subject
	ranks.subject=actor if actor and ((lens and zoom<3.6) or (not lens and zoom<4.96)) else null
	var reframe=was_subject!=ranks.subject
	if ranks.subject:
		ranks.subject_at=actor.visible_at(saved_alpha)
		ranks.towards=Vector2(sin(yaw),cos(yaw))
		reframe=reframe or absf(angle_difference(pin_yaw,yaw))>.014
	camera.far=lerpf(480.,212.,intimate)
	sun.directional_shadow_max_distance=lerpf(348.,211.,intimate)
	sun.shadow_normal_bias=lerpf(.5,.32,intimate)
	sun.shadow_bias=lerpf(.036,.021,intimate)
	skies.apply(self,dt)
	aftermath.update_view(self)
	camera.size=zoom
	update_silhouettes()
	var n=Vector3(sin(yaw)*cos(tilt),sin(tilt),cos(yaw)*cos(tilt))
	var at_height=focus_height*(1.-smoothstep(7.,20.,zoom))
	if model and not menu:
		var base=model.elevation(focus)
		at_height+=base*(smoothstep(7.,20.,zoom) if actor else 1.)
	camera.position=point(focus,at_height)+n*185.
	camera.rotation=Vector3(-tilt,yaw,0.)
	# Camera motion is also available on pause. Keep the visible instance set
	# up to date even when the simulation clock is stopped.
	if not menu and (reframe or detailed!=(zoom<22.) or focus.distance_squared_to(last_draw)>36. or render_radius()>last_radius+4. or tracks.visible!=(zoom<17.815) or (zoom<18. and absf(zoom-camera_last_size)>.68)):
		sync_infantry(saved_alpha)
		if paused_view and (blasts.impulses or model.air.plumes or model.air.trails):
			bursts.fire.sync(self,battle_time)
			sync_blasts(saved_alpha)

# The framing point may be ahead of the feet, especially in the
# shoulder lens. Keep the listener with the helmet during that pan.
func listener()->Vector3:
	if not model:return point(focus,1.)
	if not actor or zoom>=16.:return point(focus,model.site.ground(focus)+1.)
	return head_location(actor)

func audible_pass(ear:Vector3,near:Vector3)->bool:
	return not model or model.sight.clear(Vector2(ear.x,ear.z),Vector2(near.x,near.z))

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
	var stamp=maxf(0.,(model.tick-1.+alpha)*model.STEP)
	battle_time=stamp+model.aftermath*model.STEP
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

func ground_contact(p,contact):
	if zoom>27. or p.distance_squared_to(focus)>88.:return
	var c=Color(.87,.899,.918,.29) if season.winter else Color(.663,.584,.469,.19)
	var size=(.34 if lite else .45)*contact.strength
	var forward=Vector2.from_angle(contact.angle)
	for i in 2:
		var along=forward*(.14+.45*contact.speed)+forward.orthogonal()*(.41-i*.82)
		var dir=Vector3(along.x,.217+i*.054,along.y)*contact.strength
		puff(point(p,.065)+dir*.38,dir,size,.41+i*.14,c)

func rebound(p:Vector2,y:float,surface:int,speed:float):
	if p.distance_to(focus)>zoom:return
	var tint=Color("caaf90a0") if surface else (Color("e1e9f1bf") if season.winter else Color("afa283aa"))
	puff(point(p,y),Vector3.UP*.72,.19+.012*speed,.34,tint)

func grenade_burst(p:Vector2,y:float,tick:int,material=-1):
	var ground=model.site.ground(p)
	if y-ground<.47 and material!=model.air.Surface.SURF:
		var mark=create_sprite(earth_mesh,point(p,ground+.041),Color(.15,.108,.073,.83))
		mark.rotation.x=-PI/2
		mark.scale=Vector3.ONE*vfx_rng.randf_range(1.9,2.8)
		stains.append(mark)
		if stains.size()>95:stains.pop_front().queue_free()
	blasts.erupt(self,p,y,tick,blasts.GRENADE,material)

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
	for i in range(puffs.size()-1,-1,-1):
		var f=puffs[i]
		f[6]+=dt
		var t=f[6]/f[4]
		if t>=1:
			f[0].queue_free()
			puffs.remove_at(i)
		else:
			f[0].position=f[1]+f[2]*f[6]*(1.-.49*t)+point(model.air.wind,.12)*.54*f[6]*f[6]
			f[0].scale=Vector3.ONE*(f[3]*(.81+t*2.7))
			f[0].material_override.albedo_color=Color(f[5],f[5].a*(1.-t))
	for i in flag_cloth.size():
		flag_cloth[i].rotation.y=.13*sin(movie_time*2+i)-.29

func healed(pos):
	if pos.distance_to(focus)>zoom or med_signs.size()>8:return
	var cross=Node3D.new()
	moving.add_child(cross)
	cross.position=point(pos,model.elevation(pos)+2.1)
	for sz in [Vector3(.25,1.14,.085),Vector3(1.14,.25,.085)]:
		var b=make_box(cross,Vector3.ZERO,sz,"96e1b4")
		b.mesh.material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		b.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	med_signs.append([cross,0.])

func sync_blasts(alpha):
	blasts.begin(self)
	if model.support:support_view.sync(self,model,alpha)
	haze.sync(self,model,alpha)
	blasts.sync(self)

func sync(alpha):
	sync_infantry(alpha)
	bursts.fire.breeze=model.air.wind
	bursts.sync(self,model,alpha)
	refresh_damage()
	sync_blasts(alpha)
	for i in flag_cloth.size():
		var o=model.owner[i]
		flag_cloth[i].material_override.set_shader_parameter("dye",TEAM[o] if o>=0 else Color("e2d4b6"))
