extends Node3D
## Two mesh densities per uniform share a single procedural pose layout.
const Gear=preload("res://src/gear.gd")
const Carry=preload("res://src/weapon_carry.gd")
const Landing=preload("res://src/shot_landing.gd")
const ROW_BYTES=144
const Body=preload("res://src/ragdoll.gd")
const BODY_STRIDE=Body.COUNT*4
var bones=PackedFloat32Array()
var bodies=Image.new()
var body_palette=ImageTexture.new()
const ThrowMesh=preload("res://src/grenade_mesh.gd")
const Response=preload("res://src/reaction_motion.gd")
const Reactions=preload("res://src/companions.gd")
var companion=null
var distant=ShaderMaterial.new()
var compact=false
var far_batches=[]
const Footing=preload("res://src/footing.gd")
const Balance=preload("res://src/balance.gd")
var vision=null
var subject=null
var towards=Vector2.ZERO
var subject_at=Vector2.ZERO
var vapour=MultiMesh.new()
var vapour_mat=ShaderMaterial.new()
var vapour_node=MultiMeshInstance3D.new()
var mist_on=false
var ground_trace
var shadow=ShaderMaterial.new()
var contacts=MultiMesh.new()
var pads=PackedFloat32Array()
# Compatibility rendering stores per-instance custom data in half precision.
# Use an unfiltered RGBA8 palette for independent high-resolution joint weights.
var pixels=PackedByteArray()
var palette=ImageTexture.new()
var poses=Image.new()
var ranks=[]
var staging=[]
var props=[]
var mounts=[]
var mat
var st
var channel=0
var litters=MultiMesh.new()
func set_compact(enabled):
	if enabled==compact:return
	compact=enabled
	for node in far_batches:
		node.material_override=distant if compact else mat

func _ready():
	mat=ShaderMaterial.new()
	mat.shader=preload("res://src/motion.gdshader")
	mat.set_shader_parameter("flecks",preload("res://assets/mottle.png"))
	pixels.resize(ROW_BYTES*580)
	poses.set_data(ROW_BYTES/4,580,false,Image.FORMAT_RGBA8,pixels)
	palette.set_image(poses)
	mat.set_shader_parameter("pose_palette",palette)
	distant.shader=preload("res://src/distant_motion.gdshader")
	distant.set_shader_parameter("pose_palette",palette)
	bones.resize(580*BODY_STRIDE)
	bodies.set_data(Body.COUNT,580,false,Image.FORMAT_RGBAF,bones.to_byte_array())
	body_palette.set_image(bodies)
	for material in [mat,distant]:
		material.set_shader_parameter("body_palette",body_palette)
		material.set_shader_parameter("carry_by_kit",PackedInt32Array(Carry.BY_KIT))
	for i in 12:
		var inst=MultiMeshInstance3D.new()
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=true
		mm.use_colors=true
		mm.mesh=load("res://assets/company/field_%d.res"%i)
		mm.instance_count=320
		var buffer=PackedFloat32Array()
		buffer.resize(320*20)
		for each in 320:
			for channel in 4:buffer[each*20+12+channel]=1.
		staging.append(buffer)
		mm.custom_aabb=AABB(Vector3(-386,-2,-114),Vector3(536,8,228))
		mm.visible_instance_count=0
		inst.multimesh=mm
		inst.material_override=mat
		add_child(inst)
		ranks.append(mm)
		if i<6:far_batches.append(inst)
	for i in 18:
		# Independent prop instances copy the pose index and transform of their
		# owner, so no extra skeletons, per-frame node allocation or pose clocks.
		var prop=MultiMesh.new()
		prop.transform_format=MultiMesh.TRANSFORM_3D
		prop.use_colors=true
		prop.use_custom_data=true
		prop.mesh=load("res://assets/company/prop_%d.res"%i) if i<16 else ThrowMesh.build(i-16)
		prop.instance_count=320
		prop.visible_instance_count=0
		prop.custom_aabb=ranks[0].custom_aabb
		var holder=MultiMeshInstance3D.new()
		holder.multimesh=prop
		holder.material_override=mat
		add_child(holder)
		props.append(prop)
		if i<8:far_batches.append(holder)
		mounts.append(staging[0].duplicate())
	setup_litters()
	setup_contacts()
	vapour.mesh=QuadMesh.new()
	vapour.transform_format=MultiMesh.TRANSFORM_3D
	vapour.use_custom_data=true
	vapour.instance_count=48
	vapour.custom_aabb=contacts.custom_aabb
	vapour.visible_instance_count=0
	vapour_mat.shader=preload("res://src/vapour.gdshader")
	vapour_mat.set_shader_parameter("pose_palette",palette)
	vapour_mat.set_shader_parameter("flecks",preload("res://assets/mottle.png"))
	vapour_node.multimesh=vapour
	vapour_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vapour_node.material_override=vapour_mat
	add_child(vapour_node)

func setup_litters():
	var node=MultiMeshInstance3D.new()
	litters.transform_format=MultiMesh.TRANSFORM_3D
	channel=0
	st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	kit(Vector3(0.,-.012,0.),Vector3(2.56,.092,.777),"b2a57a")
	kit(Vector3(-.052,.05,0.),Vector3(2.41,.054,.694),"ded4ad")
	kit(Vector3(-.968,.1,0.),Vector3(.51,.119,.62),"ede3c3")
	for side in [-1,1]:
		kit(Vector3(0.,-.01,side*.403),Vector3(3.64,.077,.083),"77543a")
		for x in [-1,1]:
			kit(Vector3(x*1.6,-.01,side*.403),Vector3(.344,.086,.092),"443930")
			kit(Vector3(x*1.116,-.036,side*.404),Vector3(.073,.123,.093),"514f41")
			kit(Vector3(x*.86,-.049,0.),Vector3(.081,.072,.85),"675947")
		kit(Vector3(.29,-.024,side*.414),Vector3(.59,.343,.038),"eee5ca")
		kit(Vector3(.29,-.024,side*.441),Vector3(.254,.083,.023),"307761")
		kit(Vector3(.29,-.024,side*.442),Vector3(.083,.254,.024),"307761")
	st.index()
	litters.mesh=st.commit()
	litters.instance_count=128
	litters.visible_instance_count=0
	litters.custom_aabb=AABB(Vector3(-386,-2,-114),Vector3(536,8,228))
	node.multimesh=litters
	var fabric=StandardMaterial3D.new()
	fabric.vertex_color_use_as_albedo=true
	fabric.vertex_color_is_srgb=true
	fabric.cull_mode=BaseMaterial3D.CULL_DISABLED
	fabric.roughness=1.
	node.material_override=fabric
	add_child(node)

func sync_litters(sim,alpha):
	var count=0
	for j in sim.relief.jobs:
		if not j.bed or not j.patient.on_bed or count>=128:continue
		var m=j.patient
		if vision and not vision.sees(j.squad.team,m):continue
		var center=m.prev.lerp(m.at,alpha)
		var height=sim.site.ground(center)+.194+.752*lerpf(m.old_height,m.height,alpha)
		var tr=Transform3D(Basis(Vector3.UP,-j.axis.angle()),Vector3(center.x,height,center.y))
		litters.set_instance_transform(count,tr)
		count+=1
	litters.visible_instance_count=count

func kit(c,size,tint,part=0,side=0,pitch=0.,roll=0.):
	var orient=Basis(Vector3.FORWARD,pitch)*Basis(Vector3.RIGHT,roll)
	var half=size*.5
	st.set_uv(Vector2(channel+part,side))
	for face in 6:
		var axis=face%3
		var sign0=1. if face<3 else -1.
		var normal=Vector3.ZERO
		normal[axis]=sign0
		st.set_normal(orient*normal)
		st.set_color(Color(tint)*Color(.95 if axis!=1 else 1.,.95 if axis!=1 else 1.,.95 if axis!=1 else 1.,1.))
		for pair in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,1),Vector2(-1,-1),Vector2(1,1),Vector2(1,-1)]:
			var corner=normal
			corner[(axis+1)%3]=pair.x*sign0
			corner[(axis+2)%3]=pair.y
			st.add_vertex(c+orient*(corner*half))

func setup_contacts():
	var base=PlaneMesh.new()
	base.size=Vector2(1.,1.)
	var inst=MultiMeshInstance3D.new()
	contacts.transform_format=MultiMesh.TRANSFORM_3D
	contacts.mesh=base
	contacts.use_custom_data=true
	contacts.instance_count=580
	contacts.visible_instance_count=0
	contacts.custom_aabb=AABB(Vector3(-386,-2,-114),Vector3(536,8,228))
	inst.multimesh=contacts
	inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.shader=preload("res://src/penumbra.gdshader")
	shadow.set_shader_parameter("pose_palette",palette)
	inst.material_override=shadow
	pads.resize(580*16)
	for k in 580:
		pads[k*16]=1.
		pads[k*16+5]=1.
		pads[k*16+10]=1.
	add_child(inst)

func write_ankle(w:int,v:Vector4):
	pixels[w]=roundi(v.x*169.)+127
	pixels[w+1]=roundi(v.y*169.)+127
	pixels[w+2]=roundi(v.z*127.)+127
	pixels[w+3]=roundi(v.w*255.)

# Encode the age of the last real event in the existing animation texture.
# The joints evaluate their individual curves per rendered frame, including
# slow motion. No second clock, frame counting or simulation side effects.
static func response_phase(m,tick,alpha):
	var age=tick-m.fired+alpha-Gear.delay(m.kit,m.series_step)*10.
	# On a paired MG tick the last shot is the second one. Show recoil
	# for both, with a short return between them.
	if age<0. and m.kit==Gear.Roster.SUPPORT and m.series_step>1 and m.series_step%2==1:age+=.5
	if age<0. or age>=4.:return .0
	var duration=[3.25,3.85,2.32,1.15,1.48,.5,1.,1.32,1.][m.kit]
	return maxf(.0,1.-age/duration)

# A rifle can reach the wall a stride before the boots do. Project
# against the near face of this finite segment, without granting support.
static func write_lip(data:PackedByteArray,w:int,sim,m,p:Vector2,yaw:float,contact:int=-1):
	data[w]=0
	# Reused rows can move from a planted soldier to someone in the open.
	if contact>=0:
		for i in 4:data[contact+i]=0
	var lip=sim.walls.by_slot.get(m.seat)
	if lip==null:return
	var delta=p-lip.at
	var gap=delta.dot(lip.normal)
	if absf(gap)>lip.width+2. or absf(delta.dot(lip.along))>lip.half+.3:return
	var inward=lip.normal*(-1. if gap>.0 else 1.)
	var offset=angle_difference(yaw,inward.angle())
	var weight=(1.-smoothstep(.75,1.90,absf(gap)-lip.width))*(1.-smoothstep(.89,1.42,absf(offset)))
	weight*=1.-smoothstep(lip.half,lip.half+.3,absf(delta.dot(lip.along)))
	data[w]=roundi(255.*weight)
	data[w+1]=127+roundi(127.*clampf(offset,-1.,1.))
	var ground=sim.site.ground(p)
	data[w+2]=clampi(roundi(127.*(lip.base+lip.height(p)-ground)),0,255)
	if contact<0 or weight<=0.:return
	# Two distinct contacts. A left palm can miss the end or touch a
	# different step from the barrel. Neither is a cover/gameplay bonus.
	var distance=absf(gap)-lip.width
	if distance<=.0:return
	var palm=p+inward*distance+inward.orthogonal()*.22
	var margin=lip.half-absf((palm-lip.at).dot(lip.along))
	var facing=cos(offset)
	var across=p+Vector2.from_angle(yaw)*((distance+.09)/maxf(.1,facing))
	var span=lip.half-absf((across-lip.at).dot(lip.along))
	var palm_weight=smoothstep(.04,.135,margin)*(1.-smoothstep(.51,.87,absf(offset)))
	palm_weight*=smoothstep(.26,.43,distance)*(1.-smoothstep(.91,1.09,distance))
	var near_face=distance+lip.cap_inset-signf(gap)*lip.cap_shift
	data[contact]=clampi(roundi(near_face*127.),0,255)
	data[contact+1]=roundi(255.*palm_weight)
	data[contact+2]=clampi(roundi(127.*(lip.base+lip.height(palm)-ground)),0,255)
	data[contact+3]=roundi(255.*smoothstep(.01,.14,span)*smoothstep(.42,.62,facing))

# The outgoing and incoming clicks are four ticks from either end. Only
# stretch the middle of the reach. Never rewind a paused reload between frames.
static func reload_phase(m,alpha:float)->float:
	if m.refill_left<=0:return .0
	var duration=Gear.REFILL[m.kit]
	var time=duration-m.refill_left-(1.-alpha if m.refilling else .0)
	if time<4.:return maxf(.0,time*.045)
	if time>duration-4.:return 1.-(duration-time)*.045
	return .18+.64*(time-4.)/(duration-8.)

# Animate the isolated wrist accent using the same clock as the sound markers.
# The sub-integer part of the role code is reserved for this transition.
static func wrist_phase(m,tick,alpha):
	if m.bolt<0 or m.wounded>0 or m.lost:return 0.
	# If paused hold the end of the last interpolated tick. The shader
	# blends the wrist back with the gun as the arms lower and return.
	var age=m.bolt+(alpha if tick==m.bolt_tick else 1.)
	if age<1.6 or age>=12.6:return 0.
	return (age-1.6)/11.

# Only physical casualties need a palette row. No readback, bone nodes
# or simulation step on the GPU. The rifle copies the same instance row.
func write_body(index:int,m,at:Vector2,angle:float,base:float,width:float,height:float,alpha:float,t:float,pull:Vector3):
	var body:Body=m.body
	var w=index*BODY_STRIDE
	var weight=body.weight(t,m)*(1.-clampf(pull.x+pull.y,.0,1.))
	bones[w+3]=weight
	bones[w+4*Body.STOCK+3]=body.weapon_roll(alpha)
	if weight<=.0:return
	var scale0=Vector3(1./width,1./height,1./width)
	var inverse=Basis(Vector3.UP,angle)
	var origin=Vector3(at.x,base,at.y)
	for j in Body.COUNT:
		var local=(inverse*(body.at(j,alpha)-origin))*scale0
		bones[w]=local.x
		bones[w+1]=local.y
		bones[w+2]=local.z
		w+=4

# A shot is emitted at a sub-tick instant. Express the frozen world
# socket in the interpolated actor frame, even during a sidestep or peek.
static func write_bore(pixels:PackedByteArray,w:int,sim,m,p:Vector2,angle:float,base:float,width:float,height:float,lift:float,alpha:float):
	pixels[w+125]=0
	if m.kit>=Gear.BARREL.size() or m.down>.0 or m.lost or m.wounded>.0:return
	var age=sim.tick-m.fired+alpha-Gear.delay(m.kit,m.series_step)*10.
	var fresh=m.fired_from.is_finite() and age<.87
	if not fresh and (lift<.68 or not m.aim_at.is_finite() or m.refilling):return
	var tip:Vector3
	var target:Vector2
	var pitch:float
	var weight=smoothstep(.68,.94,lift)
	if fresh:
		tip=m.fired_from
		target=m.fired_at
		pitch=m.bore_pitch
		weight=1.
	else:
		var origin=sim.behavior.Corner.origin(sim,m)
		target=m.aim_at
		var dist=origin.distance_to(target)
		var pose=m.action.depth(m,alpha)
		tip=Landing.muzzle(sim,m,origin,dist,pose)
		pitch=Landing.incline(sim,m,dist)
	var local=(Vector2(tip.x,tip.z)-p).rotated(-angle)/width
	var yaw=angle_difference(angle,p.angle_to_point(target))
	if not fresh:weight*=1.-smoothstep(.16,.38,absf(yaw))
	# Release the wrists into recoil after the flash and recover before
	# the next round. An automatic pair on one tick uses the same socket.
	weight*=1.-.48*smoothstep(.18,.54,age)*(1.-smoothstep(.54,1.64,age))
	pixels[w+125]=roundi(255.*weight)
	pixels[w+126]=clampi(roundi(127.+yaw*110.),0,255)
	pixels[w+127]=clampi(roundi(127.+pitch*300.),0,255)
	pixels[w+128]=clampi(roundi(local.x*100.),0,255)
	pixels[w+129]=clampi(roundi((tip.y-base)*100./height),0,255)
	pixels[w+130]=clampi(roundi(127.+local.y*100.),0,255)
	pixels[w+131]=roundi(Gear.BARREL[m.kit]*200.)

func occludes_subject(origin:Vector2):
	var rel=origin-subject_at
	return rel.dot(towards)>-1.37 and absf(rel.cross(towards))<2.83

func sync(sim,alpha,preview_time=-1.,focus=Vector2.ZERO,radius=INF,detail=0.):
	mat.set_shader_parameter("elapsed",preview_time if preview_time>=0 else maxf(0.,sim.age-(1.-alpha)*.1))
	sync_litters(sim,alpha)
	var counts=[0,0,0,0,0,0,0,0,0,0,0,0]
	var equipped=[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]
	var shade=0
	var body_changed=false
	var vapours=0
	if mist_on:vapour_mat.set_shader_parameter("elapsed",maxf(0.,sim.age-(1.-alpha)*.1))
	var visible_groups=sim.units if sim.resting.is_empty() else sim.units+sim.resting
	var now=sim.tick-1.+alpha
	for u in visible_groups:
		var still=u is Reactions.Resting
		if not still and u.aboard:continue
		for index in u.people.size():
			var m=u.people[index]
			if vision and not vision.sees(u.team,m):continue
			if still:
				if sim.tick<m.fall or m.down<.999:continue
			elif (m.lost and m.fall<=sim.tick):continue
			if shade>=580:continue
			var d=focus.distance_squared_to(m.at)
			if d>radius*radius:continue
			# Whole foreground silhouettes are culled, never slices through
			# a face or arm. Movement, jobs and the selected unit stay intact.
			# Keep the actual rescuers and patient together in the close
			# shot, even when the medic kneels between them and the lens.
			if subject!=null and subject!=m and companion!=m and (subject.job==0 or subject.job!=m.job):
				if occludes_subject(m.visible_at(alpha)):continue
			var idx=u.team*3+(0 if u.station else u.kind)+(6 if d<detail*detail else 0)
			if counts[idx]>=320:continue
			var data=staging[idx]
			var lag_sample=m.path_correction(alpha) if preview_time<0. else Vector4.ZERO
			var p=m.prev.lerp(m.at,alpha)-Vector2(lag_sample.x,lag_sample.y)
			var angle=lerp_angle(m.old_heading,m.heading,alpha)-lag_sample.w
			var move=m.previous_walk.lerp(m.walking,alpha)
			var effort=m.was_load.lerp(m.load_pose,alpha)
			var lift=lerpf(m.old_lift,m.lift,alpha)
			if preview_time<0. and move.x>.001 and not still:
				var course=Footing.course(m,alpha,angle,move,effort.w,lift)
				angle+=course.z
				effort.w=clampf(course.x,-1.,1.)
				move.z=clampf(course.y,-1.,1.)
			var id=Gear.build_id(m)
			var j=counts[idx]*20
			var width=Gear.width(id)
			var c=cos(angle)
			var sn=sin(angle)
			data[j]=width*c
			data[j+2]=-width*sn
			data[j+3]=p.x
			data[j+5]=Gear.height(id)
			var ground_height=sim.site.ground(p)
			data[j+7]=ground_height+lerpf(m.was_arc.y,m.arc.y,alpha)+(.205 if m.on_bed else 0.)+.752*lerpf(m.old_height,m.height,alpha)
			data[j+8]=width*sn
			data[j+10]=width*c
			data[j+11]=p.y
			var work=lerpf(m.old_pose.z,m.work_pose,alpha)
			var type=1 if m.work_kind==2 else 0
			if m.hand==2:type=2
			var brace=lerpf(m.old_brace,m.brace,alpha)
			var flinch=lerpf(m.old_flinch,m.flinch,alpha)
			if m.hand==0 and m.down<=0. and work<.01:
				if flinch>.01 and flinch>brace:
					type=4 if m.evade_side<0. else 5
					work=flinch
				elif brace>.01:
					type=3
					work=brace
			data[j+15]=1.
			var stride=lerpf(m.previous_step,m.step_cycle,alpha)-lag_sample.z
			var phase=fposmod(stride,TAU)
			var pose=m.action.pose(m,alpha)
			data[j+16]=phase
			data[j+17]=id
			data[j+18]=type+8*m.kit+.5*wrist_phase(m,sim.tick,alpha)
			data[j+19]=shade
			if m.kit<sim.Roster.BAG and not (u.station and not u.packing and (m.work_pose>.29 or (u.station==2 and m.duty in ["炮手","接替射手"]))) and not m.on_bed and equipped[m.kit+(8 if idx>=6 else 0)]<320:
				var slot=m.kit+(8 if idx>=6 else 0)
				var offset=equipped[slot]*20
				var dest=mounts[slot]
				for k in 20:dest[offset+k]=data[j+k]
				equipped[slot]+=1
			var w=shade*ROW_BYTES
			pixels[w+124]=127+roundi(390.*lerpf(m.old_sight_pitch,m.sight_pitch,alpha))
			m.action.write(pixels,w,m,alpha)
			m.parapet.write(pixels,w,alpha)
			m.parapet.write_step(pixels,w+136,alpha,p,angle,width)
			write_lip(pixels,w+108,sim,m,p,angle,w+116)
			var shift=m.previous_transfer.lerp(m.stance_transfer,alpha)
			# During the last running step the stance clock has not started
			# yet. Carry its lead boot through the blend into the knee bend.
			if m.brake_side!=.0 or m.previous_brake_side!=.0:
				var before=m.previous_transfer.x if m.previous_transfer.x!=.0 else m.previous_brake_side
				var after=m.stance_transfer.x if m.stance_transfer.x!=.0 else m.brake_side
				shift.x=lerpf(before,after,alpha)
			if m.action.high.y>.0 or m.action.old_high.y>.0:
				shift.x=m.action.stride_side*maxf(.01,absf(shift.x))
			pixels[w+112]=127+roundi(127.*shift.x)
			pixels[w+113]=roundi(255.*shift.y)
			pixels[w+114]=roundi(255.*shift.z)
			pixels[w+115]=roundi(255.*shift.w)
			var hold=m.previous_hold.lerp(m.weapon_hold,alpha)
			pixels[w+120]=roundi(255.*hold.x)
			pixels[w+121]=roundi(255.*hold.y)
			pixels[w+122]=roundi(255.*hold.z)
			pixels[w+123]=roundi(255.*hold.w)
			var time=now-(m.cast.start if m.cast else m.threw-sim.Grenades.WINDUP)
			var windup=sim.Grenades.WINDUP
			var recover=sim.Grenades.RECOVER
			pixels[w+88]=0
			pixels[w+89]=0
			pixels[w+90]=0
			pixels[w+91]=0
			pixels[w+92]=roundi(255.*lerpf(m.old_guard,m.guard,alpha))
			var pull=m.was_carry.lerp(m.carry_pose,alpha)
			pixels[w+93]=roundi(255.*pull.x)
			pixels[w+94]=roundi(255.*pull.y)
			pixels[w+95]=roundi(255.*pull.z)
			if not m.lost and m.wounded<=0. and time>=0. and time<windup+recover:
				if time>=1.8 and time<windup:
					var held_item=16+u.team
					var row_at=equipped[held_item]*20
					var item_buffer=mounts[held_item]
					for k in 20:item_buffer[row_at+k]=data[j+k]
					equipped[held_item]+=1
				# Gather, draw the arm back, release, and follow through.
				var weight=smoothstep(.0,2.4,time)*(1.-smoothstep(windup+.65,windup+recover,time))
				pixels[w+88]=roundi(255.*weight)
				pixels[w+89]=roundi(255.*smoothstep(2.2,5.6,time))
				pixels[w+90]=roundi(255.*smoothstep(5.6,windup+.4,time))
				pixels[w+91]=roundi(255.*smoothstep(windup,windup+3.1,time))
			pixels[w+80]=roundi(255.*reload_phase(m,alpha))
			pixels[w+81]=roundi(255.*lerpf(m.old_change,m.change,alpha))
			pixels[w+60]=127+roundi(127.*lerpf(m.was_peek,m.peek,alpha))
			pixels[w+61]=roundi(255.*lerpf(m.was_rise,m.rise,alpha))
			var shelter=m.was_shelter.lerp(m.shelter_pose,alpha)
			pixels[w+111]=Footing.write_brake(pixels,w+104,m,angle,alpha)
			pixels[w+62]=roundi(255.*shelter.x)
			pixels[w+63]=127+roundi(127.*shelter.y)
			var cue=m.previous_cue.lerp(m.cue,alpha)
			pixels[w+64]=127+roundi(127.*cue.x)
			pixels[w+65]=roundi(255.*cue.y)
			pixels[w+66]=roundi(255.*cue.z)
			pixels[w+67]=roundi(255.*cue.w)
			pixels[w]=roundi(move.x*255.)
			pixels[w+1]=roundi(move.y*255.)
			pixels[w+2]=roundi(pose.w*127.)+127
			pixels[w+3]=roundi(move.z*127.)+127
			pixels[w+4]=roundi(pose.x*255.)
			# The first instant of a sprint stop loads the leg. Let the
			# hands leave the weapon only if the drop actually continues.
			var landing=lerpf(m.was_impulse.y,m.impulse.y,alpha)*shift.y
			var descent=pose.y*(1.-.82*smoothstep(.04,.44,landing)*(1.-smoothstep(.19,.51,pose.y)))
			pixels[w+5]=roundi(descent*255.)
			pixels[w+6]=roundi(pose.z*255.)
			pixels[w+7]=roundi(work*255.)
			var down=Response.visible_fall(m,lerpf(m.old_pose.w,m.down,alpha))
			if m.fall_start>=0 and (m.lost or m.wounded>0.):
				lift=lerpf(m.old_lift,m.impact_lift,alpha) if sim.tick==m.fall_start else m.impact_lift
				lift*=1.-smoothstep(.06,.48,down)
			pixels[w+8]=roundi(lift*255.)
			write_bore(pixels,w,sim,m,p,angle,data[j+7],width,data[j+5],lift,alpha)
			pixels[w+9]=roundi(response_phase(m,sim.tick,alpha)*255.)
			pixels[w+10]=roundi(down*255.)
			pixels[w+11]=roundi(lerpf(m.previous_gesture,m.gesture,alpha)*127.)+127
			pixels[w+12]=roundi(effort.x*127.)+127
			pixels[w+13]=roundi(effort.y*255.)
			pixels[w+14]=roundi(effort.z*255.)
			pixels[w+15]=roundi(effort.w*127.)+127
			var rest=lerpf(m.was_settle,m.settle,alpha)
			var face=m.was_accents.lerp(m.accents,alpha)
			pixels[w+24]=roundi(face.x*116.)+127
			pixels[w+25]=roundi(face.y*255.)
			pixels[w+26]=roundi(face.z*255.)
			pixels[w+27]=roundi(face.w*255.)
			pixels[w+28]=0
			pixels[w+29]=0
			pixels[w+30]=0
			pixels[w+31]=roundi(lerpf(m.was_lean,m.lean,alpha)*127.)+127
			var drive=m.was_impulse.lerp(m.impulse,alpha)
			var lag=m.was_follow.lerp(m.follow,alpha)
			pixels[w+32]=roundi(255.*drive.x)
			pixels[w+33]=roundi(255.*drive.y)
			pixels[w+34]=127+roundi(127.*drive.z)
			pixels[w+35]=127+roundi(127.*drive.w)
			pixels[w+36]=127+roundi(127.*lag.x)
			pixels[w+37]=127+roundi(127.*lag.y)
			pixels[w+38]=127+roundi(127.*lag.z)
			pixels[w+39]=roundi(255.*lag.w)
			var start=m.impact_pose
			pixels[w+40]=roundi(255.*start.x)
			pixels[w+41]=roundi(255.*start.y)
			pixels[w+42]=roundi(255.*start.z)
			pixels[w+43]=roundi(255.*start.w)
			var pose_time=now+sim.aftermath if m.fall_start>=0 else now
			Reactions.write_pose(pixels,w,m,p,angle,pose_time,down,id,width)
			sim.Injury.write_pose(pixels,w,m,pose_time)
			sim.Injury.write_strike(pixels,w,m,pose_time,down)
			sim.Injury.write_wound(pixels,w,m,pose_time)
			Response.write(pixels,w,m,alpha)
			m.lookout.write(pixels,w+140,alpha)
			if m.body!=null:
				write_body(shade,m,p,angle,data[j+7],width,data[j+5],alpha,pose_time,pull)
				body_changed=true
			elif bones[shade*BODY_STRIDE+3]!=.0:
				bones[shade*BODY_STRIDE+3]=.0
				body_changed=true
			if (move.x>.02 or rest>.0) and pose.y<.34:
				var right=Footing.anchor(m.right_plant,stride,1,move.y,p,angle,width)
				var left=Footing.anchor(m.left_plant,stride,-1,move.y,p,angle,width)
				if rest>.0:
					var held_r=Balance.local_pad(m.old_r,m.rest_r,p,angle,width,alpha)
					var held_l=Balance.local_pad(m.old_l,m.rest_l,p,angle,width,alpha)
					right=right.lerp(held_r,rest) if right.w>.0 else Vector4(held_r.x,held_r.y,held_r.z,rest)
					left=left.lerp(held_l,rest) if left.w>.0 else Vector4(held_l.x,held_l.y,held_l.z,rest)
					pixels[w+28]=roundi(rest*255.)
					pixels[w+29]=roundi(maxf(0.,lerpf(m.old_r.w,m.rest_r.w,alpha))*255.)
					pixels[w+30]=roundi(maxf(0.,lerpf(m.old_l.w,m.rest_l.w,alpha))*255.)
				write_ankle(w+16,right)
				write_ankle(w+20,left)
			else:
				pixels[w+19]=0
				pixels[w+23]=0
			if ground_trace and ground_trace.visible and d<225.:
				ground_trace.person(m,p,angle,width,pose,move,stride,m.identity,down)
			if mist_on and idx>=6 and d<97. and vapours<48 and not m.lost and m.wounded<=0. and down<.1:
				var basis=Basis(Vector3.UP,-angle).scaled_local(Vector3(width,data[j+5],width))
				vapour.set_instance_transform(vapours,Transform3D(basis,Vector3(p.x,data[j+7],p.y)))
				vapour.set_instance_custom_data(vapours,Color(phase,id,type,shade))
				vapours+=1
			counts[idx]+=1
			if shade<580:
				var k=shade*16
				pads[k+3]=p.x
				pads[k+7]=ground_height+.022
				pads[k+11]=p.y
				pads[k+12]=c
				pads[k+13]=sn
				pads[k+14]=lerpf(lerpf(-.084,.376,pose.x),cos(stride+.42)*(.37+.17*move.y),move.x)*(1.-pose.y)
				pads[k+15]=lerpf(1.98-.43*pose.x-.19*pose.z-.227*move.y,.424,maxf(down,pose.y))
				if down>0. and not m.on_bed:
					var ground=Response.ground_pose(m,down)*(1.-pull.y)
					pads[k+3]+=width*(c*ground.x-sn*ground.y)
					pads[k+11]+=width*(sn*ground.x+c*ground.y)
					pads[k+12]=cos(angle+ground.z)
					pads[k+13]=sin(angle+ground.z)
					pads[k+14]*=1.-down
				shade+=1
	for i in 12:
		if counts[i]>0:ranks[i].buffer=staging[i]
		ranks[i].visible_instance_count=counts[i]
	for i in props.size():
		if equipped[i]>0:props[i].buffer=mounts[i]
		props[i].visible_instance_count=equipped[i]
	if shade>0:
		contacts.buffer=pads
		poses.set_data(ROW_BYTES/4,580,false,Image.FORMAT_RGBA8,pixels)
		palette.update(poses)
	if body_changed:
		bodies.set_data(Body.COUNT,580,false,Image.FORMAT_RGBAF,bones.to_byte_array())
		body_palette.update(bodies)
	contacts.visible_instance_count=shade
	vapour.visible_instance_count=vapours
