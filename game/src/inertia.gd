extends RefCounted
## Pure animation state in the 10 Hz actor clock. It never writes positions,
## timing, gameplay RNG or orders. Each channel has an attack and a release.
## Impulse = drive, braking load, bank, vertical follow-through.
## Follow  = pitch lag, turn lag, stance change, recovery from impact.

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
	var slowing=clampf((-accel-.27)*.62,0.,1.)*smoothstep(.76,3.05,m.last_pace)
	if u.path.is_empty() and pace>1.8 and m.last_pace>2.7:slowing=maxf(.33,slowing)
	var push=maxf(m.impulse.x*.60,drive*active)
	var check=maxf(m.impulse.y*.62,slowing*active)
	if check>.48:push*=.4
	var bank=clampf(turn*1.95,-1.,1.)*smoothstep(.29,3.45,maxf(pace,m.last_pace))*active
	var change=(seated-m.previous_pose.x)*2.65+(flat-m.previous_pose.y)*4.2
	var vertical=clampf(change+.65*maxf(0.,check-m.impulse.y),-1.,1.)
	var pitch=lerpf(m.follow.x,m.impulse.x-m.impulse.y,.55)
	var yaw=lerpf(m.follow.y,clampf(turn*2.35,-1.,1.),.36)
	var settling=lerpf(m.impulse.w,vertical,.61)
	var recovery=maxf(m.follow.w*.53,(m.impulse.y-check)*1.8)
	m.impulse=Vector4(push,check,lerpf(m.impulse.z,bank,.58),settling)
	m.follow=Vector4(pitch,yaw,lerpf(m.follow.z,change,.64),clampf(recovery,0.,1.))
	m.follow.z=clampf(m.follow.z,-1.,1.)
