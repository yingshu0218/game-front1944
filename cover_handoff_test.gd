extends SceneTree
const S=preload("res://src/simulation.gd")
const P=Vector2(-54.,-88.)

func place(m,p):
	m.at=p
	m.prev=p

func section(side:int):
	var s=S.new()
	var u=s.spawn(side,S.Roster.INF,P,0)
	s.groups[side].append(u)
	var threat=s.spawn(1-side,S.Roster.INF,P+Vector2(42.,0.),0)
	s.groups[1-side].append(threat)
	s.refresh_numbers()
	s.contact_system.prepare(s)
	assert(s.set_objective([u],threat.pos,side)==1)
	s.tick=100
	u.contact=true
	u.alert=300
	var gun=u.people[4 if side==0 else 2]
	for m in u.people:
		place(m,P+Vector2(0.,4.+1.5*m.number))
		m.decision.squad=u.id
		m.decision.order=S.Orders.COVER
		m.decision.heard=90
		m.heading=.0
	place(gun,P-Vector2(20.,0.))
	gun.motion.y=1.
	assert(gun.decision.gun and not u.path.is_empty())
	s.spacing.prepare(s)
	u.element.prepare(s,u)
	return [s,u,gun,threat]

func firing(side:int):
	var setup=section(side)
	var s=setup[0]
	var u=setup[1]
	var m=setup[2]
	var target=setup[3]
	var e=u.element
	assert(e.firing_position(s,u,m))
	m.motion.y=.2
	assert(not e.firing_position(s,u,m))
	m.motion.y=1.
	m.prev=m.at-Vector2(.25,.0)
	assert(not e.firing_position(s,u,m))
	m.prev=m.at
	m.spread_until=s.tick+4
	assert(not e.firing_position(s,u,m))
	m.spread_until=-1
	var ammo=m.ammo
	for i in target.people.size():
		place(target.people[i],P+Vector2(295.,i))
	s.contact_system.prepare(s)
	s.contact_system.advance(s,u)
	assert(m.mark<0 and m.ammo==ammo)
	place(target.people[0],target.pos)
	s.contact_system.prepare(s)
	for i in 32:
		s.tick+=1
		e.prepare(s,u)
		s.contact_system.advance(s,u)
		if m.fired==s.tick:break
	assert(m.ammo<ammo and m.fired==s.tick)
	assert(e.guards.has(m.identity) and not e.movers.has(m.identity))
	print("Team ",side," separated gun acquires its own visible target and fires PASS")

func rejoin(side:int):
	var setup=section(side)
	var s=setup[0]
	var u=setup[1]
	var m=setup[2]
	var e=u.element
	# Isolate an open interval without altering map generation.
	s.behavior=preload("res://src/behavior.gd").new()
	var start=m.at
	var second=u.people[7]
	place(second,start+Vector2(0.,5.))
	second.motion.y=1.
	s.spacing.prepare(s)
	for i in 12:
		s.tick+=1
		e.prepare(s,u)
		e.reconnect(s,u)
	assert(e.returns==0)
	m.pressure.pinned=true
	second.refill_left=7
	for i in 24:
		s.tick+=1
		e.prepare(s,u)
		e.reconnect(s,u)
	assert(e.returns==0)
	m.pressure.pinned=false
	second.refill_left=0
	for i in 23:
		s.tick+=1
		e.prepare(s,u)
		e.reconnect(s,u)
	assert(e.returns==1 and e.movers.size()==1 and e.backed_runs==0)
	var runner=s.contact_system.actors[e.returning]
	var end=runner.spread_goal
	assert(runner.spread_until>s.tick and runner.at.distance_to(end)<=7. and end.x<P.x-3.)
	assert(runner.at.distance_to(P)>end.distance_to(P) and s.walls.clear_leg(s,runner.at,end))
	assert(not e.firing_position(s,u,runner))
	runner.pressure.pinned=true
	assert(not u.spread.moving(s,u,runner))
	assert(s.stand_by(u,side) and not e.active and e.returning==-1 and e.waiting_since.is_empty())
	print("Team ",side," one rear bound, spacing, interruption, order cancellation PASS")

func blocked(side:int,by_friend:bool,crossing=false):
	var setup=section(side)
	var s=setup[0]
	var u=setup[1]
	var m=setup[2]
	var e=u.element
	var at=P-Vector2(4.,0.)
	var aim=at+Vector2(60.,0.)
	place(m,at)
	s.behavior=preload("res://src/behavior.gd").new()
	s.grenades.tiles.clear()
	var friend=u.people[6]
	if by_friend:
		place(friend,at+Vector2(4.,0.))
	else:
		s.grenades.add(Rect2(at+Vector2(2.,-.6),Vector2(.65,1.2)),2.,0)
	s.spacing.prepare(s)
	var ammo=m.ammo
	var draw=s.rng.state
	assert(not e.clear_shot(s,u,m,at,aim))
	m.aim_at=aim
	m.sense.remember_lane(s.tick,m)
	m.aim_at=Vector2.INF
	for i in 10:
		s.tick+=1
		e.prepare(s,u)
		e.reconnect(s,u)
	assert(e.returns==0)
	if crossing:
		# Another scan can use the original lane when the walker clears it.
		place(friend,at+Vector2(4.,6.))
		s.spacing.prepare(s)
		assert(e.clear_shot(s,u,m,at,aim))
	for i in 15:
		s.tick+=1
		e.prepare(s,u)
		e.reconnect(s,u)
	assert(m.ammo==ammo and s.rng.state==draw and m.at==at and m.mark<0)
	if crossing:
		assert(e.returns==0)
	else:
		assert(e.returns==1 and e.returning==m.identity and m.spread_until>s.tick)
		assert(absf(m.spread_goal.x-at.x)<.01 and at.distance_to(m.spread_goal)<=3.71)
		assert(e.clear_shot(s,u,m,m.spread_goal,aim))
		assert(s.spacing.goals[side][m.identity]==m.spread_goal)
	print("Team ",side," friend ",by_friend," moving away ",crossing," muzzle clearance and movement reservations PASS")

func _initialize():
	for side in 2:
		firing(side)
		rejoin(side)
		blocked(side,true,true)
		blocked(side,true)
		blocked(side,false)
	quit()
