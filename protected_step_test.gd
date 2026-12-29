extends SceneTree
## An ordinary short move behind a continuous wall, on either side.
const Sim=preload("res://src/simulation.gd")
const Behavior=preload("res://src/behavior.gd")
const Corner=Behavior.Corner
const Ranks=preload("res://src/ranks.gd")
const P=Vector2(-40.,-96.)

func prepare(team:int):
	var s=Sim.new()
	s.tick=105
	var u=s.spawn(team,Sim.Roster.INF,P,1)
	u.people.resize(1)
	u.auto=true
	u.contact=true
	var m=u.people[0]
	m.at=P
	m.prev=P
	m.heading=PI*team
	m.motion.x=1.
	m.wall_step=Vector4(1.,-1.,m.heading,m.heading)
	s.refresh_numbers()
	s.contact_system.prepare(s)
	s.spacing.prepare(s)
	s.behavior=Behavior.new()
	var front=Vector2.from_angle(m.heading)
	var size=Vector2(.7,9.)
	s.behavior.add_front(s,P,-front,"矮墙旁",Rect2(P+front*1.2-size*.5,size),{})
	s.behavior.corner.index_slots(s.behavior)
	s.behavior.occupy(m,s.behavior.windows.size()/2,P)
	m.settled=true
	m.barrier=1
	m.shelter_focus=P+front*35.
	m.shelter_until=s.tick+40
	m.decision.gun=false
	return s

func movement(team:int):
	var s=prepare(team)
	var u=s.units[0]
	var m=u.people[0]
	var w=m.parapet
	var target=m.shelter_focus
	for i in 14:
		s.tick+=1
		m.shelter_focus=target+Vector2.DOWN*(17. if i%8<4 else -17.)
		assert(Corner.rest_direction(s,u,m)==m.heading)
	m.expose_at=s.tick
	for i in 5:
		s.tick+=1
		Corner.rest_direction(s,u,m)
	assert(absf(angle_difference(m.rest_view,m.heading))>.2)
	m.expose_at=0
	m.shelter_focus=target
	m.pressure.rattle(s,m,target)
	s.tick+=3
	m.pressure.rattle(s,m,target)
	s.tick+=14
	m.pressure.value=.0
	m.hide_until=s.tick+4
	assert(not w.adjust(s,u,m,Vector2.INF))
	s.tick=m.hide_until
	assert(w.adjust(s,u,m,Vector2.INF))
	var dir=P.direction_to(target)
	assert(w.recently_hit(s.tick+66,P,dir,m.collision_radius()))
	assert(not w.recently_hit(s.tick+66,P,-dir,m.collision_radius()))
	assert(not w.recently_hit(s.tick+w.EXPOSED_TICKS,P,dir,m.collision_radius()))
	var dest=s.behavior.spots[m.seat]
	assert(not w.recently_hit(s.tick,dest,dir,m.collision_radius()))
	assert(w.sliding and m.hide_until<=s.tick)
	# Also exercise a move starting from an elevated pose, as when
	# yielding an overcrowded bay. Wait only at the original screen.
	m.rise=1.
	m.lift=.95
	m.notice_origin=target
	m.notice_until=s.tick+45
	var ammo=m.ammo
	var steps=0
	var slot=m.seat
	for i in 34:
		s.follow(u,m,0)
		Sim.Pose.sample(s,u,m,0)
		s.contact_system.advance(s,u)
		w.sample(s,u,m)
		assert(m.seat==slot and m.ammo==ammo and m.mark<0)
		assert(m.wall_step.y==-1.)
		if not w.sliding:break
		assert(not Corner.can_show(m))
		if i<2:assert(m.at==P)
		if m.at!=m.prev:
			steps+=1
			assert(m.rise<=.22 and m.lift>=.3 and w.step_weight==1.)
			assert(w.tucked(s,m,target) and not w.tucked(s,m,2.*P-target))
			assert(m.at.distance_to(dest)<m.prev.distance_to(dest))
			if steps==2:
				m.near_from=target
				m.near_peak=1.3
				m.near_point=m.at
				assert(Sim.Reflex.under_cover(s,u,m))
				assert(m.hide_until>s.tick and w.sliding and not m.avoiding())
				m.near_from=2.*P-target
				assert(not Sim.Reflex.under_cover(s,u,m))
				m.near_peak=.0
		s.tick+=1
	assert(steps>=5 and m.settled and m.at.distance_to(dest)<.051 and not w.sliding)
	assert(m.rise==.0)
	print("Protected step, restraint, arrival and local memory ",team," PASS")

func lose_screen(team:int):
	var s=prepare(team)
	var m=s.units[0].people[0]
	var w=m.parapet
	var threat=m.shelter_focus
	var b=s.behavior
	w.start_slide(s,m,P+Vector2.DOWN,b.normals[m.seat])
	m.settled=false
	assert(w.gathering(s,m) and w.tucked(s,m,threat))
	m.at=P+b.normals[m.seat]
	assert(not w.gathering(s,m) and not w.tucked(s,m,threat))
	m.at=P
	b.destroyed[m.seat]=true
	assert(not w.gathering(s,m) and not w.tucked(s,m,threat))
	Corner.low_pose(s,s.units[0],m,0)
	assert(not w.sliding and not m.barrier)
	print("Displacement and destruction cancel protected step ",team," PASS")

func sample_frame(team:int):
	var s=prepare(team)
	var u=s.units[0]
	var m=u.people[0]
	var w=m.parapet
	var data=PackedByteArray()
	data.resize(Ranks.ROW_BYTES)
	# Both directions, a very short shuffle and the longest allowed move.
	for distance in [-3.44,-.245,.53,1.74,2.5]:
		var delta=Vector2(0.,distance)
		w.start_slide(s,m,P+delta,-Vector2.from_angle(m.heading))
		m.settled=false
		w.sample(s,u,m)
		w.sample(s,u,m)
		w.write_step(data,136,.5,P,m.heading,1.14)
		assert(data[136]==191)
		w.sample(s,u,m)
		var sign0=signf(distance)*(1. if team==0 else -1.)
		for i in range(101):
			var p=P+delta*(i*.01)
			w.write_step(data,136,.5,p,m.heading+.17,1.14)
			assert(data[136]==255)
			var part=data[137]/255.
			var stride=.64*(data[138]-127.)/127.*1.14
			assert(absf(stride*w.pairs-sign0*absf(distance))<.018)
			assert(absf((data[139]-127.)/127.+.17)<.005)
			# The shader cancels travel during each boot's support half.
			var leg=1. if part>=.5 else .0
			var step_center=absf(distance)*i*.01+(leg-part)*absf(stride)
			assert(absf(step_center-roundf(step_center/absf(stride))*absf(stride))<.018)
		s.behavior.release(m)
		for i in 5:w.sample(s,u,m)
		w.write_step(data,136,1.,P,m.heading,1.14)
		assert(data[136]==0 and not w.gathering(s,m))
	print("Interpolated sole contacts, both travel signs and interruption ",team," PASS")

func _initialize():
	for team in 2:
		movement(team)
		lose_screen(team)
		sample_frame(team)
	quit()
