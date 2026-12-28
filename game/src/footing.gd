extends RefCounted
## Gait is sampled from the simulation. Contact points are world coordinates,
## so camera changes, pause and slow motion cannot resample the planted foot.
const NONE=Vector4(0.,0.,0.,-8192.)
const WIDTH=1.14

# Match the support arc in motion.gdshader. Sideways travel is two short
# steps around a slightly staggered base, not a forward stride turned 90°.
static func gather(m) -> float:
	return smoothstep(.137,.956,m.lift)*(1.-m.motion.y)*(1.-m.down)*(1.-m.work_pose)

# Full distance between two landings of the same boot. A faster
# runner lengthens the flight, not the reach of the planted leg.
# Match gait_span / gait_support in locomotion.gdshaderinc.
static func stride_span(run:float,low:float)->float:
	return lerpf(1.29,3.,run)*(1.-(.12-.048*run)*low)

static func contact_fraction(run:float)->float:
	return .615/(1.+1.08*run)

static func flight(run:float)->float:
	return smoothstep(.16,.56,run)

static func lane(low:float,narrow:float)->float:
	# Physical contact width for the articulated fall. It sets the body's
	# collision pose and can affect the final position of a casualty.
	return .138+.052*low-(.046+.023*low)*narrow

static func walking_lane(low:float,narrow:float)->float:
	# Moving boots pass under the hips. A wide, stationary firing base is
	# handled separately by the stance and cover solvers.
	return .115+.014*low-(.036+.009*low)*narrow

# The interpolated position follows a quadratic through consecutive
# displacements. Its tangent, not the destination or the sight line, is
# the direction in which the unloaded leg must swing. Values are local
# forward / lateral travel and a visual turn of the running body.
static func course(m,alpha:float,yaw:float,walk:Vector3,forward:float,lift:float)->Vector3:
	var filtered=Vector2(forward,walk.z)
	var v=m.old_travel.lerp(m.travel_sample,alpha)
	var tangent=Vector2(v.x,v.y)
	var length=tangent.length()
	if length<.008 or length>.701 or m.hand!=0 or m.on_bed or m.lost or m.wounded>0.:
		return Vector3(forward,walk.z,.0)
	var actual=(tangent/length).rotated(-yaw)
	# At a hairpin the tangent passes through zero. Let the boot finish
	# its placement rather than mirroring the step on the spot.
	var route=filtered.lerp(actual,smoothstep(.008,.135,length))
	var running=smoothstep(.18,.50,length)*smoothstep(.11,.72,walk.y)
	var free=(1.-smoothstep(.19,.66,lift))*(1.-smoothstep(.02,.36,lerpf(m.previous_pose.y,m.motion.y,alpha)))
	free*=1.-smoothstep(.04,.45,lerpf(m.old_pose.z,m.work_pose,alpha))
	var turn=running*free*smoothstep(-.59,.21,actual.x)*(.49*walk.z+.28*actual.y)
	if m.vault!=null:turn=.0
	route=route.rotated(-turn)
	return Vector3(route.x,route.y,turn)

# Sample the physical ankle and its velocity for a fall. The render rig
# shares phase and support distance, but adds heel lift and boot flex to
# the swing. Don't feed those small offsets back into the collision body.
static func track(r:float,run:float,span:float,style:float)->Vector3:
	var support=contact_fraction(run)
	var air=flight(run)
	var s=clampf((r-support)/(1.-support),.0,1.)
	var v=1.-s
	var arc=s*v
	var lift=16.*arc*arc
	var reach=span*(support*(.5-.167*air)-r+s*s*(3.-2.*s))
	reach-=span*(1.-support)*arc*s*s*(1.-s*s)*(1.-air)
	var walk_up=(.057+.134*run)*(1.+.84*(1.-2.*s))*(.96+.07*style)
	var heel_up=(.114+.184*run)*(.90+.20*style)*2.85*v*v+.023
	var up=lift*lerpf(walk_up,heel_up,air)
	up+=air*(.041+.041*run)*smoothstep(.27,.64,s)*(1.-smoothstep(.76,1.,s))
	reach-=air*(.040+.060*run)*lift*smoothstep(.16,.76,s)
	var heel=1.-smoothstep(.0,.095,r)+smoothstep(.74,.93,s)
	var toe=smoothstep(support*lerpf(.70,.49,air),support,r)
	var roll_walk=.167*heel-.455*toe*(1.-smoothstep(.0,.38,s))-.24*lift*(1.-smoothstep(.18,.76,s))
	var push=(.72+.18*run)*toe*(1.-smoothstep(.10,.74,s))
	var roll_run=(.077-.044*run)*heel-push-.17*lift*(1.-smoothstep(.24,.68,s))
	return Vector3(reach,up,lerpf(roll_walk,roll_run,air))

static func sole_roll(pitch:float,r:float,support:float)->Vector2:
	var radius=.204 if pitch<.0 else -.092
	var planted=1.-smoothstep(support,support+.19,r)+smoothstep(.88,1.,r)
	var sn=sin(pitch)
	var cs=cos(pitch)
	return Vector2((radius*(1.-cs)-.102*sn)*planted,.006+.102*cs-radius*sn)

static func compact_span(m,span:float) -> float:
	var cross_weight=absf(m.walking.z)
	var rear=maxf(.0,-m.load_pose.w)
	return span*(1.-gather(m)*(.167+.265*cross_weight+.096*rear))

static func landing(m,side:int,span:float,support:float,heading:float,travel:Vector2):
	var offset=0. if side==1 else .5
	var cycle=m.step_cycle/TAU+offset
	var key=floori(cycle)
	var old=m.right_plant if side==1 else m.left_plant
	if old.w==key:return old
	var fraction=cycle-key
	var part=(fraction*TAU)/maxf(.001,m.step_cycle-m.previous_step)
	if part>1.001:return NONE
	var center=m.at.lerp(m.prev,part)
	var yaw=lerp_angle(heading,m.old_heading,part)
	var spread=gather(m)*absf(m.walking.z)
	var air=flight(m.walking.y)
	var narrow=air*maxf(.0,travel.dot(Vector2.from_angle(heading)))*(1.-gather(m))
	var width=walking_lane(m.motion.z,narrow)+.074*spread
	var step=travel*(span*support*(.5-.167*air))
	var turn=clampf(angle_difference(yaw,travel.angle()),-1.,1.)
	var hip_turn=.68*turn*narrow
	var reach=Vector2(-.069*side*spread,side*width).rotated(yaw+hip_turn)
	var place=center+(step+reach)*WIDTH
	var angle=yaw+hip_turn+(.096-.052*narrow)*side+clampf(turn-hip_turn,-.25,.25)*.46
	return Vector4(place.x,place.y,angle,float(key))

static func update(m,pace:float,turn:float,movement:Vector2,span:float,active:bool,alert:bool):
	m.was_load=m.load_pose
	var surge=clampf((pace-m.last_pace)*.49,-1.,1.)
	m.last_pace=pace
	var exertion=clampf((pace-1.08)*.33,.0,1.) if active else .0
	if active and (m.work_pose>.6 or m.motion.y>.1 and pace>.25):exertion=maxf(exertion,.5)
	var tired=move_toward(m.load_pose.y,exertion,.049 if exertion>m.load_pose.y else .014)
	var tension=clampf(m.strain*.72+.69*m.brace+(.33 if alert else 0.),0.,1.)
	var effort=move_toward(m.load_pose.z,tension,.34 if tension>m.load_pose.z else .068)
	var forward=1.
	if active and pace>.10:
		var travel=movement.normalized()
		forward=travel.dot(Vector2.from_angle(m.heading))
		var support=contact_fraction(m.walking.y)
		m.right_plant=landing(m,1,span,support,m.heading,travel)
		m.left_plant=landing(m,-1,span,support,m.heading,travel)
	elif not active or m.walking.x<.05:
		m.right_plant=NONE
		m.left_plant=NONE
	m.load_pose=Vector4(lerpf(m.load_pose.x,surge,.54 if absf(surge)>.25 else .33),tired,effort,lerpf(m.load_pose.w,forward,.83))

# Convert visible contacts back into the interpolated local frame for both rigs.
# Keep the world anchor through push-off then ease it out during the swing.
static func anchor(plant:Vector4,phase:float,side:int,run:float,at:Vector2,yaw:float,width:float):
	if plant.w<0.:return Vector4.ZERO
	var r=phase/TAU+(.5 if side<0 else 0.)-plant.w
	var support=contact_fraction(run)
	if r<-.10 or r>support+.14:return Vector4.ZERO
	var toe=(Vector2(plant.x,plant.y)-at).rotated(-yaw)/width
	var twist=angle_difference(yaw,plant.z)
	# Don't pull the incoming shin straight before the boot has descended.
	var w=smoothstep(-.088+.054*flight(run),.0,r)*(1.-smoothstep(support,support+.128-.045*run,r))
	# A sharp side step can take the hips past the contact. Unload the
	# inside boot before the knee would be pulled across the other shin.
	w*=smoothstep(.012,.076,side*toe.y)
	w*=1.-smoothstep(.48,.65,toe.length())
	w*=1.-smoothstep(.39,.94,absf(twist))
	return Vector4(clampf(toe.x,-.74,.74),clampf(toe.y,-.74,.74),clampf(twist,-1.,1.),w)

# Catch the last stride with the boot already coming forward. Keep its
# heading through sight adjustments. On a large turn, the unloaded foot
# catches up first. Leave both anchors alone on a dip or a shot.
static func leading_side(phase:float) -> float:
	return 1. if cos(phase-.52)>=0. else -1.

static func brake(m,at_wall:bool):
	m.was_wall_step=m.wall_step
	var base:Vector4=m.wall_step
	if not at_wall:
		m.wall_step.x=move_toward(base.x,.0,.32)
		return
	if base.x<=.0:
		base.y=leading_side(m.step_cycle)
		base.z=m.heading
		base.w=m.heading
	base.x=move_toward(base.x,1.,.185)
	if base.x<.56:
		base.w=m.heading
	else:
		var leading=angle_difference(base.z,m.heading)
		var trailing=angle_difference(base.w,m.heading)
		# Keep one contact while the other boot clears the ground. Don't
		# keep selecting the rear boot once it has followed a wide turn.
		if absf(trailing)>.51 or (absf(leading)>.76 and absf(trailing)>.12):
			base.w=rotate_toward(base.w,m.heading,.26)
		elif absf(leading)>.66 and absf(trailing)<.50:
			base.z=rotate_toward(base.z,m.heading,.215)
	m.wall_step=base

# The unused alpha of the lip texel carries a signed swing. Positive is
# the front foot. Old/new yaws are absolute, unaffected by camera angle.
static func write_brake(data:PackedByteArray,w:int,m,yaw:float,alpha:float)->int:
	var old:Vector4=m.was_wall_step
	var base:Vector4=m.wall_step
	data[w]=roundi(255.*lerpf(old.x,base.x,alpha))
	data[w+1]=255 if base.y>=.0 else 0
	if old.x<=.0:old=base
	var swing=0.
	for i in [2,3]:
		var phase=alpha
		if minf(base.x,old.x)>.55 and base[i]!=old[i]:
			var size=smoothstep(.018,.22,absf(angle_difference(old[i],base[i])))
			phase=lerpf(alpha,smoothstep(.095,.905,alpha),size)
			swing=(1. if i==2 else -1.)*size*16.*alpha*alpha*(1.-alpha)*(1.-alpha)
		var angle=lerp_angle(old[i],base[i],phase)
		data[w+i]=127+roundi(127.*clampf(angle_difference(yaw,angle),-1.,1.))
	return 127+roundi(127.*swing)
