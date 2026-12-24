extends SceneTree
## Use the same engagement and movement code in both directions. A real
## shot from a stationary teammate must back a closer covered advance.
const Sim=preload("res://src/simulation.gd")
const Behavior=preload("res://src/behavior.gd")

func held_pair(team:int):
	var s=Sim.new()
	s.behavior=Behavior.new()
	var front=Vector2.RIGHT if team==0 else Vector2.LEFT
	var origin=Vector2(-40.*front.x,-94.)
	var u=s.spawn(team,0,origin,1)
	u.people.resize(2)
	s.groups[team].append(u)
	var runner=u.people[0]
	var guard=u.people[1]
	runner.at=origin
	guard.at=origin+Vector2.DOWN*6.
	for m in u.people:m.prev=m.at
	s.refresh_numbers()
	s.contact_system.prepare(s)
	assert(s.set_objective([u],origin+front*47.,team)==1)
	s.tick=50
	u.contact=true
	u.aiming=1
	u.contact_hold=true
	u.line_dir=front
	u.link.hold=true
	u.link.blocked=true
	u.link.gap=47.
	u.link.other=origin+front*u.link.gap
	runner.rival_pos=u.link.other
	var b=s.behavior
	var landing=origin+front*12.
	b.add(s,landing,"石墙旁",{},-front,Rect2(landing+front*1.2-Vector2(.4,2.),Vector2(.8,4.)))
	b.corner.index_slots(b)
	s.spacing.prepare(s)
	# Too close for a free advance. A hold without a supporting shot
	# gives neither a reservation nor permission to close.
	assert(b.find_cover(s,u,runner,landing)<0)
	u.relay.update(s,u,true)
	assert(not u.relay.active and b.taken.is_empty())
	s.tick+=10
	guard.mark=99
	guard.aim_at=u.link.other
	guard.lift=1.
	guard.fired=s.tick
	assert(Sim.Coordination.provides_fire(s,u,guard))
	u.relay.update(s,u,true)
	assert(u.relay.linking and guard.relay_role==Sim.Relay.SUPPORT)
	assert(runner.relay_role==Sim.Relay.TRAVEL and runner.seat==0)
	assert(runner.relay_point==landing and b.faces(runner,u.link.other))
	assert(not u.link.breach and not Sim.Default.can_act(s,u,runner,.0))
	# The spacing rule must agree with the assigned destination.
	runner.at=origin+front*8.
	var step=runner.at+front*.2
	assert(Sim.Coordination.limit_step(s,u,runner,step).is_equal_approx(step))
	runner.at=origin
	guard.refill_left=2
	u.relay.update(s,u,true)
	assert(not u.relay.active and runner.seat==-1 and b.taken.is_empty())
	runner.at=origin+front*8.
	assert(Sim.Coordination.limit_step(s,u,runner,step).is_equal_approx(runner.at))
	print("Protected pair, open stop line and interrupted departure ",team," PASS")

func village():
	var s=Sim.new()
	s.start()
	var first=[{},{},{}]
	var changed=[{},{},{}]
	var displaced=[{},{},{}]
	var first_face={}
	var protected=[0,0,0]
	var total=[0,0,0]
	var support=[0,0,0]
	for t in 1000:
		s.step()
		var occupied={}
		for lane in 3:
			var u=s.groups[0][lane]
			var running=false
			var backing=false
			for m in u.people:
				if m.lost or m.wounded>0.:continue
				if m.seat>=0:
					assert(not occupied.has(m.seat))
					occupied[m.seat]=m.identity
				if m.relay_role==Sim.Relay.TRAVEL and m.seat>=0 and m.at.distance_squared_to(m.prev)>.006:
					running=true
				if m.relay_role==Sim.Relay.SUPPORT and m.fired==s.tick and m.at.distance_squared_to(m.prev)<.003:
					backing=true
				if not Sim.Default.covered(s,m):continue
				var p=s.behavior.spots[m.seat]
				if m.at.distance_to(p)>.75:continue
				var face=s.behavior.windows[m.seat].front if s.behavior.windows.has(m.seat) else m.seat
				if not first[lane].has(m.identity):
					first[lane][m.identity]=p
					first_face[m.identity]=face
				var start=first[lane][m.identity]
				if p.x>start.x+2.:changed[lane][m.identity]=true
				# Also track a flanking transfer to a different screen.
				# Sliding along one wall or falling back cannot qualify.
				if not is_same(first_face[m.identity],face) and p.x>start.x and p.distance_squared_to(start)>4.:
					displaced[lane][m.identity]=true
			if running and backing:support[lane]+=1
		for e in s.events:
			if e[0]!="shot" or e[3]!=0:continue
			var u=s.contact_system.owners[e[9]]
			if u.kind!=Sim.Roster.INF:continue
			var m=s.contact_system.actors[e[9]]
			total[u.lane]+=1
			if Sim.Default.covered(s,m):
				assert(m.aim_at.is_finite() and s.behavior.faces(m,m.aim_at))
				protected[u.lane]+=1
		s.events.clear()
		if t==479:
			var early=changed.map(func(row):return row.size())
			print("48s forward transfers ",early," supporting volleys ",support)
			assert(first.all(func(row):return row.size()>=5) and support.min()>0)
			assert(early.min()>=1 and early.reduce(func(a,b):return a+b)>=6)
			assert(protected.min()>0 and protected.reduce(func(a,b):return a+b)*2>total.reduce(func(a,b):return a+b))
		if t>=479 and displaced.all(func(row):return row.size()>=2):break
	var reached=first.map(func(row):return row.size())
	var advanced=changed.map(func(row):return row.size())
	print(s.tick," ticks, arrivals ",reached," further cover ",advanced," distinct screens ",displaced.map(func(row):return row.size())," protected shots ",protected," of ",total)
	assert(displaced.all(func(row):return row.size()>=2))
	for lane in 3:
		if s.groups[0][lane].alive>=2:assert(advanced[lane]>=2)
	assert(protected.min()>0 and protected.reduce(func(a,b):return a+b)*2>total.reduce(func(a,b):return a+b))
	print("Autonomous village approach PASS")

func _initialize():
	held_pair(0)
	held_pair(1)
	village()
	quit()
