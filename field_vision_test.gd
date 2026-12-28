extends SceneTree
const S=preload("res://src/simulation.gd")
const V=preload("res://src/field_vision.gd")
const P=Vector2(-40.,-90.)
const E=P+Vector2(35.,0.)

func actor(s,t,p:Vector2):
	var u=s.spawn(t,S.Roster.INF,p,0)
	u.people.resize(1)
	u.alive=1
	s.groups[t].append(u)
	var m=u.people[0]
	m.at=p
	m.prev=p
	m.heading=PI*t
	return m

func read(pic,p:Vector2)->float:
	var q=Vector2i(p+V.OFFSET)
	return pic.get_pixel(q.x,q.y).r

func test_range():
	var s=S.new()
	var m=actor(s,0,P)
	var r=S.Mind.radius(m)
	assert(S.Mind.in_view(m,P,P+Vector2.RIGHT*(r-.1)))
	assert(not S.Mind.in_view(m,P,P+Vector2.RIGHT*(r+.1)))
	assert(S.Mind.in_view(m,P,P+Vector2.LEFT*5.))
	assert(not S.Mind.in_view(m,P,P+Vector2.LEFT*15.))
	m.stride=1.
	assert(S.Mind.radius(m)<r)
	m.stride=.0
	m.refill_left=4
	assert(S.Mind.radius(m)<r)
	m.refill_left=0
	m.pressure.pinned=true
	assert(S.Mind.radius(m)<=42.)
	m.pressure.clear()
	m.lift=1.
	assert(S.Mind.radius(m)>r)
	print("Directional cones, actual radius, running, aiming, loading and pressure PASS")

func team_memory():
	var s=S.new()
	var v=V.new()
	var m=actor(s,0,P)
	var b=actor(s,1,E)
	b.heading=.0
	s.sight.add(Rect2(P+Vector2(11.,-2.),Vector2(2.,4.)),.24)
	s.contact_system.prepare(s)
	var state=s.rng.state
	v.update(s,0)
	assert(v.sees(0,m) and not v.sees(1,b) and v.count==0)
	assert(read(v.mask(),P)>.98 and read(v.mask(),E)<.01)
	m.mind.hear(s,m,[E])
	m.sense.heard=E
	m.sense.heard_until=10
	s.tick+=1
	v.update(s,0,true)
	assert(not v.sees(1,b) and read(v.mask(),E)<.01)
	assert(s.rng.state==state)
	var friend=actor(s,0,P+Vector2(1.,16.))
	state=s.rng.state
	friend.heading=friend.at.angle_to_point(E)
	s.tick+=1
	v.update(s,0)
	assert(v.sees(1,b) and v.count==1 and read(v.mask(),E)>.98)
	assert(not v.visible_at(s,P+Vector2.LEFT*32.))
	assert(read(v.selection([m.identity]),E)<.01)
	assert(read(v.selection([friend.identity]),E)>.98)
	# Switching the lens while paused must replace the body list and
	# the terrain mask together. A teammate's sight is not a discovery.
	var actor_unit=s.groups[0][0]
	s.contact_system.prepare(s)
	var shot=["shot",friend.at,E,0,1.,true,s.tick,0,1,friend.identity,b.identity]
	assert(v.show_shot(s,shot))
	assert(v.limit_to(m.identity,-1))
	v.update(s,0)
	assert(v.count==0 and not v.sees(1,b) and read(v.mask(),E)<.01)
	assert(not v.show_shot(s,shot))
	assert(not v.visible_at(s,E) and not m.aim_at.is_finite())
	assert(v.limit_to(friend.identity,-1))
	v.update(s,0)
	assert(v.count==1 and read(v.mask(),E)>.98 and v.sees(1,b))
	assert(v.show_shot(s,shot))
	assert(v.limit_to(-1,actor_unit.id))
	v.update(s,0)
	assert(v.count==0 and not v.sees(1,b) and read(v.mask(),E)<.5)
	assert(v.limit_to(-1,-1))
	v.update(s,0)
	assert(v.count==1 and read(v.mask(),E)>.98 and v.sees(1,b))
	assert(not v.limit_to(-1,-1) and s.rng.state==state)
	print("Individual, squad and side contacts and terrain on pause PASS")
	friend.wounded=12.
	s.tick+=1
	v.update(s,0)
	assert(not v.sees(1,b) and v.count==0)
	assert(read(v.mask(),E)>.35 and read(v.mask(),E)<.5)
	assert(read(v.selection([friend.identity]),E)<.01)
	v.update(s,1)
	assert(v.sees(1,b) and not v.sees(0,m) and read(v.mask(),P)<.01)
	v.update(s,0)
	assert(read(v.mask(),E)<.5 and read(v.mask(),E)>.35)
	assert(s.rng.state==state and m.mark<0 and b.mark<0)
	v.reset()
	v.update(s,0)
	assert(read(v.mask(),E)<.01)
	print("Angled wall, report without sight, team union, personal mask, casualty, memory, side switch, restart PASS")

func profile():
	for map in [S.VILLAGE,S.RIDGE]:
		var s=S.new(map)
		s.start(194407,S.Opening.DISTANCE)
		var v=V.new()
		var elapsed=0
		var budget=0
		v.update(s,0)
		assert(v.eyes.size()==38 and v.sides[1].views.size()==29)
		for i in 28:
			s.step()
			var state=s.rng.state
			var start=Time.get_ticks_usec()
			v.update(s,0)
			v.mask()
			if i>1:
				elapsed+=Time.get_ticks_usec()-start
				budget+=1
			assert(state==s.rng.state)
			# A hit may remove an observer on any tick. Check the actual
			# roster and confirm the fog uses full sight, even after firing.
			var expected=[0,0]
			for u in s.units:
				for m in u.people:
					var active=S.Coordination.standing(m) and not u.aboard and not m.dragged
					assert(v.sides[u.team].views.has(m.identity)==active)
					if active:expected[u.team]+=1
			assert(v.eyes.size()==expected[0] and v.sides[1].views.size()==expected[1])
			for eye in v.eyes:
				assert(eye[2]==S.Mind.radius(eye[0]) and eye[2]>S.Gear.effective_reach(eye[0]))
			for u in s.groups[1]:
				for m in u.people:
					if v.sees(1,m):assert(v.visible_at(s,m.at,m))
		print("Map ",map," 67 initial observers, live sight verified, no RNG use, mean update ",snappedf(float(elapsed)/budget/1000.,.01)," ms PASS")

func _initialize():
	test_range()
	team_memory()
	profile()
	print("War fog and shared observation PASS")
	quit()
