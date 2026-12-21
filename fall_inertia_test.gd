extends SceneTree
## Exercise the same hit, follow, posture and render channels used by a live round.
const Sim=preload("res://src/simulation.gd")
const Response=Sim.Response
const Ranks=preload("res://src/ranks.gd")
const Flight=Sim.Contact.Landing.Flight
const P=Vector2(-40.,-96.)
var s
var u

func fire(i:int,velocity:Vector2,zone:int,face:float=.0):
	var m=u.people[i]
	m.heading=face
	m.old_heading=face
	m.at=P
	m.prev=P-velocity*s.STEP
	m.last_pace=velocity.length()
	m.speed=m.last_pace
	m.walking=Vector3(1.,.8,.0)
	m.step_cycle=4.12
	m.wound_zone=zone
	m.travel_sample=Vector4(velocity.x*.1,velocity.y*.1,.97,.0)
	var shot=Flight.new()
	shot.duration=.21
	shot.lead=.05
	shot.end=Vector3(P.x,1.,P.y)
	shot.shoulder=shot.end
	s.apply_pressure(u,m,4.,false,.47,false,.0,false,shot)
	assert(shot.end==Vector3(P.x,1.,P.y))
	assert(shot.visible_at(.0)==shot.muzzle)
	if m.fall_travel!=Vector2.ZERO:
		assert(shot.visual_offset.length()>.0)
		assert(shot.visible_at(1.)==shot.end+shot.visual_offset)
	return m

func row(m,t):
	var buf=PackedByteArray()
	buf.resize(Ranks.ROW_BYTES)
	Sim.Reactions.write_pose(buf,0,m,m.at,m.heading,t,1.,m.identity,1.)
	Sim.Injury.write_pose(buf,0,m,t)
	Response.write(buf,0,m,1.)
	return buf

func land(m):
	var i=u.people.find(m)
	var rng_before=s.rng.state
	var drops=0
	var cycle=m.step_cycle
	var last=m.visible_at(1.)
	var length=m.fall_travel.length()
	var direction=m.fall_travel.normalized()
	var initial=s.tick
	var callback=-1
	var to_ground=Response.contact_phase(m)*m.fall_ticks-m.hit_delay
	if Response.limp(m):assert(to_ground>=4.2 and to_ground<=5.35)
	for j in range(m.fall_ticks+3):
		s.tick+=1
		s.events.clear()
		s.follow(u,m,i)
		s.Pose.sample(s,u,m,i)
		for a in [.0,.25,.5,.75,1.]:
			var pos=m.visible_at(a)
			assert((pos-last).dot(direction)>-.0001)
			assert(pos.distance_to(last)<.16)
			last=pos
		assert(m.step_cycle>=cycle and m.step_cycle<=cycle+PI)
		if s.tick-initial>=m.fall_ticks*.5:
			assert(is_equal_approx(m.step_cycle,cycle+m.fall_stride))
		for event in s.events:
			if event[0]=="drop":
				drops+=1
				callback=s.tick-initial
				assert(event[1].distance_to(m.at)<.43)
				assert(m.at.distance_to(P)>=length*.87)
	assert(callback==ceili(Response.contact_phase(m)*m.fall_ticks) and drops==1)
	assert(s.rng.state==rng_before and m.down==1.)
	assert(m.at.is_equal_approx(P+m.fall_travel))
	if not m.lost and m.blackout_end>0:
		var silent=row(m,m.blackout_end-1.)
		var awake=row(m,m.blackout_end+6.)
		assert(silent[55]==0 and awake[55]>0 and silent[56]==awake[56])
		assert(Sim.Reactions.label(m,m.blackout_end-1.)=="失去意识")
		assert(Sim.Reactions.label(m,m.blackout_end+6.)!="失去意识")
		m.dragged=true
		m.job_spot=P-Vector2(3.,.0)
		s.tick+=1
		s.follow(u,m,i)
		assert(m.at==m.job_spot)
	print("loss=",m.lost," step=",snappedf(m.fall_stride,.01)," travel=",snappedf(length,.01)," first contact=",snappedf(to_ground*.1,.001))

func _initialize():
	s=Sim.new()
	s.start()
	u=s.groups[0][0]
	s.tick=51
	var kinds={}
	for i in 8:
		var m=fire(i,Vector2(4.5,.0),Sim.Injury.SHOULDER,.29)
		assert(Response.limp(m) and (m.lost or m.blackout_end>0))
		assert(m.fall_travel.x>1.45 and m.fall_travel.x<=1.85 and absf(m.fall_travel.y)<.001)
		assert(m.collapse in [Response.Shape.TRIP,Response.Shape.REACH])
		kinds[m.lost]=true
		land(m)
		if kinds.size()==2:break
	assert(kinds.size()==2)
	var stopped=fire(8,Vector2.ZERO,Sim.Injury.TORSO)
	assert(stopped.fall_travel==Vector2.ZERO and stopped.fall_stride==.0)
	var sideways=fire(9,Vector2(.0,4.7),Sim.Injury.LEG)
	assert(sideways.collapse==Response.Shape.SHOULDER and sideways.fall_travel.y>1.)
	assert(sideways.blackout_end<0 and Response.limp(sideways)==sideways.lost)
	s.walls.add(P+Vector2(2.12,.0),Vector2(.46,5.),.23,[1.19])
	var blocked=fire(10,Vector2(5.5,.0),Sim.Injury.ARM)
	assert(blocked.fall_travel.x>0. and blocked.fall_travel.x<1.)
	assert(s.walls.clear_leg(s,P,P+blocked.fall_travel+Vector2(.82,.0)))
	var prone=u.people[11]
	prone.motion=Vector4(1.,1.,.0,.0)
	fire(11,Vector2(4.8,.0),Sim.Injury.SHOULDER)
	assert(prone.fall_travel==Vector2.ZERO and prone.collapse==Response.Shape.ELBOW)
	s.events.clear()
	s.winner=0
	var clock=s.tick
	var rng_before=s.rng.state
	while s.finish_falls(1./60.):pass
	assert(s.tick==clock and s.rng.state==rng_before)
	assert(blocked.at.is_equal_approx(P+blocked.fall_travel) and sideways.at.is_equal_approx(P+sideways.fall_travel))
	print("Directional carry, stagger, release, first contact, wake, drag, cover and end-of-match PASS")
	quit()
