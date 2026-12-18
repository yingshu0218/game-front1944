extends SceneTree
const Sim=preload("res://src/simulation.gd")
const Wall=Sim.Walls
const P=Vector2(-40.,-96.)
const GOAL=P+Vector2(4.,0.)

func scene(span=4.15):
	var s=Sim.new()
	s.rng.seed=13
	s.tick=100
	var u=s.spawn(0,0,P-Vector2(1.38,.82),1)
	u.people.resize(1)
	s.refresh_numbers()
	var m=u.people[0]
	m.at=u.pos
	m.prev=m.at
	m.slot=Vector2.ZERO
	u.mission=Sim.AreaOrder.new()
	u.mission.set_point(s,u,GOAL)
	s.walls.add(P,Vector2(1.06,span),.53,[1.19])
	s.grenades.add(Rect2(P-Vector2(.53,span*.5),Vector2(1.06,span)),1.19,Sim.Grenades.STONE)
	return s

func walk():
	var s=scene()
	var u=s.units[0]
	var m=u.people[0]
	# Walk the actual approach even while the squad has a contact.
	u.alert=s.tick+90
	u.last_focus=GOAL+Vector2.RIGHT*50.
	u.pos=GOAL
	u.last=GOAL
	var start=m.at
	var crossed=0
	var side=.0
	for step in 75:
		s.tick+=1
		s.follow(u,m,0)
		s.walls.constrain(s,m)
		assert(not m.vault and s.walls.began==0)
		if m.bypass:
			if side==.0:side=signf(m.bypass.first.y-P.y)
			assert(side==-1. and (m.bypass.first.y-P.y)*side>2.075)
		if (m.at.x-P.x)*(m.prev.x-P.x)<.0:
			assert(absf(m.at.y-P.y)>2.075+Wall.END_MARGIN)
			crossed+=1
		if u.mission.contains(m.at):break
	assert(start.x<P.x and u.mission.contains(m.at))
	assert(crossed==1 and s.walls.walked==1 and s.walls.passed==1)
	print("Short wall passed on foot, one stable side, destination reached PASS")

func options():
	var s=scene()
	var u=s.units[0]
	var m=u.people[0]
	# A closed near end should redirect to the other one.
	s.sight.add(Rect2(P+Vector2(-2.,-5.),Vector2(4.,2.8)))
	assert(not s.walls.try_cross(s,u,m,GOAL) and m.bypass and m.bypass.first.y>P.y)
	assert(not s.walls.try_cross(s,u,m,m.at-Vector2.RIGHT*6.) and not m.bypass)
	s=scene(13.)
	u=s.units[0]
	m=u.people[0]
	assert(s.walls.try_cross(s,u,m,GOAL))
	assert(m.vault.reason==Wall.LONG_WAY)
	s.walls.cancel(m)
	m.vault_next=-1
	m.at.y=P.y-5.6
	assert(not s.walls.try_cross(s,u,m,GOAL-Vector2.DOWN*5.) and m.bypass)
	s=scene()
	u=s.units[0]
	m=u.people[0]
	m.notice_origin=P+Vector2(0.,-20.)
	m.notice_until=s.tick
	assert(not s.walls.try_cross(s,u,m,GOAL) and m.bypass)
	m.bypass=null
	m.notice_until=s.tick+10
	assert(s.walls.try_cross(s,u,m,GOAL))
	assert(m.vault.reason==Wall.UNDER_FIRE)
	s.walls.cancel(m)
	m.vault_next=-1
	var peer=s.spawn(0,0,P+Vector2(1.34,-.82),1)
	peer.people.resize(1)
	peer.people[0].at=peer.pos
	assert(not s.walls.try_cross(s,u,m,GOAL) and not m.vault)
	print("Obstructed end, distance, near end of a long wall, incoming fire, expiry and occupied landing PASS")

func at_rest():
	var s=scene()
	var b=s.behavior
	# Never offer a corner or a rest position inside another wall.
	for i in b.spots.size():assert(s.walls.room_for_feet(b.spots[i]))
	for p in b.corner.exits.values():assert(s.walls.room_for_feet(p))
	var u=s.units[0]
	var m=u.people[0]
	u.pos=m.at
	u.alert=s.tick+150
	b=preload("res://src/behavior.gd").new()
	s.behavior=b
	b.add(s,m.at,"石墙旁",{},Vector2.LEFT,Rect2(P-Vector2(.53,2.),Vector2(1.06,4.)))
	b.corner.index_slots(b)
	u.mission.guard(s,m.at)
	u.last_focus=GOAL
	b.choose(s,u,m,m.at)
	assert(m.seat>=0)
	m.settled=true
	var feet=m.at
	var last=.0
	for i in 65:
		s.tick+=1
		# Alternating notices still update threat assessment. Body rotation
		# requires an actual change of focus that lasts several ticks.
		var angle=.0 if i<5 else (.31 if i>48 or i%2 else -.31)
		m.notice_until=s.tick+3
		m.notice_origin=m.at+Vector2.from_angle(angle)*30.
		s.follow(u,m,0)
		s.walls.constrain(s,m)
		assert(m.seat==0 and m.at==feet and m.fired<0)
		assert(b.cover_focus(s,u,m)==m.notice_origin)
		assert(absf(angle_difference(last,m.heading))<.12)
		if i<49:assert(absf(m.heading)<.01)
		last=m.heading
	assert(absf(angle_difference(m.heading,.31))<.01)
	print("Idle bearing holds against rapid changes and follows a persistent threat PASS")

func _initialize():
	at_rest()
	walk()
	options()
	quit()
