extends RefCounted
## Pure animation state in the 10 Hz actor clock. It never writes positions,
## timing, gameplay RNG or orders. Each channel has an attack and a release.
## Impulse = drive, braking load, bank, vertical follow-through.
## Follow  = pitch lag, turn lag, stance change, recovery from impact.

# At the start of a drop the last two samples can both be at rest. Retain
# the approach over the final steps. The first loaded boot owns the stop
# until the body has taken the weight or the next stride takes over.
static func approach(m,pace:float,active:bool):
	m.previous_brake_side=m.brake_side
	if not active or m.at.distance_squared_to(m.prev)>.49:
		m.entry_speed=.0
		m.brake_side=.0
		return
	m.entry_speed=maxf(maxf(pace,m.last_pace),m.entry_speed-.52)
	if m.entry_speed<.45 or pace>m.last_pace+.48:
		m.brake_side=.0
	if m.brake_side!=.0 or m.last_pace<2.1 or m.last_pace-pace<.42:return
	if m.load_pose.w<.46 or m.motion.y>.15 or m.motion.x>.48:return
	# Look partway to the next footfall. A backpedal or a pivot does not
	# project a new lead foot out in front of the actor.
	var next_phase=m.step_cycle+.5*minf(1.4,m.step_cycle-m.previous_step)
	m.brake_side=1. if cos(next_phase)>=.0 else -1.

static func bend(previous:Vector4,current:Vector4)->float:
	# Signed lateral change of the path in metres per second. Looking
	# around on a straight run is not a turn, nor is rotating at rest.
	var a=Vector2(previous.x,previous.y)
	var b=Vector2(current.x,current.y)
	var fast=maxf(a.length(),b.length())
	if fast<.08:return .0
	var lateral=10.*a.cross(b)/fast
	return clampf(lateral/1.26,-1.,1.)*smoothstep(.085,.315,fast)

## Signed lead boot, entry speed, press up from the floor, travelling low.
## Keep the lead through interrupted drops and changes of facing. Choosing
## from the current step every frame would swap knees under a planted body.
static func transfer(m,pace:float,disabled:bool):
	m.previous_transfer=m.stance_transfer
	if disabled:
		m.stance_transfer=Vector4.ZERO
		return
	var state:Vector4=m.previous_transfer
	var flat:float=m.motion.y
	var entering:bool=m.motion.x>.17 or flat>.01
	if not entering and m.motion.x<=.14:
		state.x=0.
		state.y=0.
	elif entering and state.x==0.:
		var incoming=maxf(m.entry_speed,maxf(m.last_pace,pace))
		var front=cos(m.visible_stride(0.)-.48) if incoming>.36 else sin(float(m.identity)*2.4+.66)
		state.x=m.brake_side if m.brake_side!=.0 else (1. if front>=0. else -1.)
		state.y=smoothstep(1.35,5.6,incoming)
	elif flat<.01:
		# A pause on one knee dissipates running momentum.
		var pressing=m.motion.x>m.previous_pose.x+.02
		state.y=move_toward(state.y,smoothstep(1.35,5.6,pace),.04 if pressing else .27)
	if flat<m.previous_pose.y-.001:
		state.z=move_toward(state.z,1.,.64)
	elif flat>m.previous_pose.y+.001 or flat<.01:
		state.z=move_toward(state.z,0.,.56)
	# Actual translation matters here. A pivot also animates the feet but
	# must not lift a kneeling soldier off the ground.
	var moving=smoothstep(.14,1.52,pace)*(1.-smoothstep(.02,.47,flat))
	state.w=move_toward(state.w,moving,.46 if moving>state.w else .34)
	m.stance_transfer=state

static func sample(s,u,m,pace:float,turn:float,dead:bool):
	var delta:Vector2=m.at-m.prev
	m.old_travel=m.travel_sample
	if dead and m.body!=null:
		# The physical pose has its own substeps. Finish only the last
		# pre-impact movement sample, never delay the root a second time.
		m.travel_sample=Vector4.ZERO
	elif dead and m.fall_travel!=Vector2.ZERO and m.old_pose.w<1. and not m.on_bed and not m.dragged:
		# Keep the same interpolation on both sides of the impact.
		m.travel_sample=Vector4(delta.x,delta.y,m.step_cycle-m.previous_step,turn)
	elif dead and m.down>0. and m.old_pose.w<.001 and not m.on_bed:
		# Finish interpolating the last planted stride through the first fall
		# sample. Erasing both samples here jumps forward half a step.
		m.travel_sample=Vector4.ZERO
	elif dead or m.hand>0 or m.on_bed or delta.length_squared()>.49:
		m.old_travel=Vector4.ZERO
		m.travel_sample=Vector4.ZERO
	else:
		m.travel_sample=Vector4(delta.x,delta.y,m.step_cycle-m.previous_step,turn)
	m.was_impulse=m.impulse
	m.was_follow=m.follow
	transfer(m,pace,dead or m.hand==2)
	if dead or m.hand==2:
		m.impulse=Vector4.ZERO
		m.follow=Vector4.ZERO
		return
	var seated=m.motion.x
	var flat=m.motion.y
	var active=1.-maxf(flat,seated*.78)
	var accel=pace-m.last_pace
	var drive=clampf((accel-.24)*.87,0.,1.)
	# Take the load over the supporting boot just before a delayed start.
	if not u.path.is_empty() and m.start_at>s.tick and m.start_at<=s.tick+2 and pace<.18:
		drive=maxf(drive,.68)
	if m.relay_depart>s.tick and m.relay_depart<=s.tick+3 and not dead:
		drive=maxf(drive,.58*smoothstep(.0,3.,4.-(m.relay_depart-s.tick)))
	if m.last_pace<.36 and pace<1.38 and m.walking.x>.02:drive*=.72
	var slowing=smoothstep(.22,1.66,-accel)*smoothstep(.85,3.35,maxf(m.last_pace,m.entry_speed))
	var push=maxf(m.impulse.x*.60,drive*active)
	var check=maxf(m.impulse.y*.56,slowing*active)
	if check>.48:push*=.4
	var bank=bend(m.old_travel,m.travel_sample)*active
	var change=(seated-m.previous_pose.x)*2.65+(flat-m.previous_pose.y)*4.2
	var vertical=clampf(change+.65*maxf(0.,check-m.impulse.y),-1.,1.)
	var pitch=lerpf(m.follow.x,m.impulse.x-m.impulse.y,.61)
	var yaw=lerpf(m.follow.y,clampf(turn*2.35,-1.,1.),.47)
	var settling=lerpf(m.impulse.w,vertical,.61)
	var recovery=maxf(m.follow.w*.53,(m.impulse.y-check)*1.8)
	m.impulse=Vector4(push,check,lerpf(m.impulse.z,bank,.58),settling)
	m.follow=Vector4(pitch,yaw,lerpf(m.follow.z,change,.64),clampf(recovery,0.,1.))
	m.follow.z=clampf(m.follow.z,-1.,1.)
