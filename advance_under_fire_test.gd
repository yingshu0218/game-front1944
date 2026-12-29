extends SceneTree
const Sim=preload("res://src/simulation.gd")
const Fire=preload("res://src/battle_support.gd")

# The same incoming cue hits four men with different commitments. The
# actor who is under sustained pressure should not follow the runner.
func ambush():
	var s=Sim.new()
	s.rng.seed=117
	var u=s.spawn(0,Sim.Roster.INF,Vector2(-56.,-87.),0)
	s.refresh_numbers()
	s.behavior.bins.clear()
	assert(s.set_objective([u],Vector2(33.,-87.))==1)
	s.tick=50
	for i in u.people.size():
		var m=u.people[i]
		m.at=u.pos+Vector2(-3.*(i/6),(i%6-2.5)*2.4)
		m.prev=m.at-Vector2(.25,0)
		m.walking.x=1.
		m.stride=.72
		m.near_peak=.92
		m.nerve=1.
		m.near_point=m.at+Vector2.UP*.7
		m.notice_origin=m.at+Vector2.RIGHT*80.
		m.notice_until=64
		m.near_from=m.notice_origin
	var runner=u.people[2]
	var pinned=u.people[3]
	var gun=u.people[4]
	var close=u.people[5]
	close.near_peak=1.
	pinned.pressure.add(48,44.)
	pinned.pressure.add(49,44.)
	s.spacing.prepare(s)
	assert(gun.decision.gun and pinned.pressure.pinned)
	var state=s.rng.state
	for m in [runner,pinned,gun,close]:s.reflex.respond(s,u,m,m.number)
	assert(runner.evade==Sim.Reflex.TUCK and runner.spread_until>s.tick)
	assert(runner.spread_goal.distance_to(runner.at)>3. and s.walls.clear_leg(s,runner.at,runner.spread_goal))
	assert(pinned.evade==Sim.Reflex.DROP and close.evade==Sim.Reflex.DROP)
	assert(gun.spread_until<0 and gun.evade==Sim.Reflex.DROP)
	assert(s.rng.state==state)
	var v=runner.movement.pace(s,u,runner,runner.spread_goal,true,4.1)
	assert(runner.movement.gait==runner.movement.RUSH and v>4.1)
	u.stance=Sim.Pose.GROUND
	assert(runner.movement.pace(s,u,runner,runner.spread_goal,true,4.1)==4.1)
	assert(runner.movement.gait!=runner.movement.RUSH)
	assert(s.stand_by(u,0))
	assert(runner.spread_until<0)
	print("Independent reactions, immediate danger, suppression, posture and cancellation PASS")

func battle(map_id:int):
	var s=Sim.new(map_id)
	# This fixture starts in contact to exercise the first response to live fire.
	s.start(194407,.0,true)
	var stations=s.support.posts
	for team in 2:
		var axis=Vector2.from_angle(s.groups[team][0].facing)
		var left=INF
		var right=-INF
		var rear=INF
		for u in s.groups[team]:
			if u.kind!=Sim.Roster.INF:continue
			var p=u.pos
			left=minf(left,p.dot(axis.orthogonal()))
			right=maxf(right,p.dot(axis.orthogonal()))
			rear=minf(rear,p.dot(axis))
		for c in stations+s.support.armor:
			if c.team!=team:continue
			var across=c.at.dot(axis.orthogonal())
			assert(across<=left-2. or across>=right+2.)
			assert(c.at.dot(axis)<rear-1.)
			assert(s.valid(c.at))
	var rush=0
	var split=0
	var anchored=0
	var post_shots=0
	var seen={}
	# Cover seeking, independent carries and flank support now overlap.
	for i in 85:
		s.step()
		assert(not s.opening)
		for m in s.groups[0][1].people:
			if Sim.Coordination.standing(m):seen[m.carry_choice]=true
		for u in s.groups[0].slice(0,s.squad_count(0)):
			var crossing=0
			var able=0
			var shooting=false
			var holding=0
			for m in u.people:
				if not Sim.Coordination.standing(m):continue
				able+=1
				if m.fired==s.tick and m.at.distance_squared_to(m.prev)<.04**2 and Sim.Default.covered(s,m):shooting=true
				if m.movement.gait==m.movement.RUSH and m.at.distance_squared_to(m.prev)>.34**2:
					crossing+=1
					assert(not m.pressure.pinned or m.fired!=s.tick)
				if m.fired==s.tick or m.motion.y>.74 or Sim.Default.covered(s,m):holding+=1
			if u.element.active and able>=4:assert(crossing*4<able*3)
			if crossing and shooting:anchored+=1
			rush+=crossing
			if crossing and holding:split+=1
		for e in s.events:
			if e[0]=="shot" and s.contact_system.owners[e[9]].station==Fire.HMG:post_shots+=1
		s.events.clear()
	assert(seen.size()>=2)
	if map_id==Sim.COAST:assert(anchored>0)
	assert(rush>0 and split>0 and post_shots>0)
	print("Field ",map_id," live approach, spread and flank support ",rush," runs, ",split," mixed samples, ",anchored," protected fire + run samples, ",post_shots," heavy MG shots PASS")

func _initialize():
	ambush()
	for field in [Sim.VILLAGE,Sim.RIDGE,Sim.COAST]:battle(field)
	quit()
