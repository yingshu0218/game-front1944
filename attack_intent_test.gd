extends SceneTree
## The same soldiers and cover on both sides of an arbitrary order.
const Sim=preload("res://src/simulation.gd")
const O=Vector2(-43.,-90.)

func line(team,front):
	var s=Sim.new()
	s.behavior=preload("res://src/behavior.gd").new()
	s.rng.seed=91
	var u=s.spawn(team,0,O,1)
	u.people.resize(3)
	for i in 3:
		var m=u.people[i]
		m.at=O+front.orthogonal()*4.*i
		m.prev=m.at
		m.heading=front.angle()
		Sim.Gear.equip(m,Sim.Roster.LONG if team else Sim.Roster.SEMI)
	s.groups[team].append(u)
	s.refresh_numbers()
	s.contact_system.prepare(s)
	assert(s.set_objective([u],O+front*45.,team)==1)
	s.tick=70
	u.link.center=O
	u.contact=true
	u.alert=180
	u.last_focus=O+front*38.
	u.aiming=2
	u.gather=0
	u.shift_after=0
	u.link.gap=38.
	u.link.other=u.last_focus
	for m in u.people:
		m.rival_pos=u.last_focus
		m.rival=99
		m.recheck=0
		m.mark=99
		m.aim_at=u.last_focus
		m.lift=1.
		m.fired=s.tick
		m.fired_at=u.last_focus
	s.spacing.prepare(s)
	return s

func wall(s,p,front):
	s.behavior.add(s,p,"石墙旁",{},-front,Rect2(p+front*1.2-Vector2(.4,1.8),Vector2(.8,3.6)))

func volunteer(team,front):
	var s=line(team,front)
	var u=s.units[0]
	var m=u.people[0]
	var guard=u.people[1]
	var b=s.behavior
	wall(s,O,front)
	wall(s,O+front*6.,front)
	wall(s,O+front*6.+front.orthogonal()*4.,front)
	b.corner.index_slots(b)
	assert(b.choose(s,u,m,O))
	m.settled=true
	m.movement.arrived=30
	m.recheck=0
	m.fired=s.tick-2
	u.link.permitted=true
	u.mission.plan_state.gained=s.tick
	assert(not m.movement.move_up(s,u,m) and m.seat==0)
	s.tick+=35
	m.fired=s.tick-2
	guard.refill_left=3
	u.people[2].refill_left=3
	assert(not m.movement.move_up(s,u,m) and m.seat==0)
	s.tick+=9
	guard.refill_left=0
	guard.fired=s.tick
	assert(m.movement.move_up(s,u,m))
	assert(m.seat==1 and not b.taken.has(0) and not m.settled)
	assert(u.shift_after>s.tick and not u.link.breach)
	assert(guard.mark==99 and guard.aim_at==u.last_focus)
	var step=m.at+front*.23
	assert(Sim.Coordination.limit_step(s,u,m,step).is_equal_approx(step))
	# Revoke the assignment before the first step. No stale reservation,
	# movement target or permission to cross the line survives.
	m.spread_goal=O+front*6.
	m.spread_until=s.tick+30
	m.field_offset=front*6.
	m.movement.stage(s,u,m,m.spread_goal,m.spread_goal,b.COVER_BOUND)
	m.detour.append(m.spread_goal)
	assert(s.stand_by(u,team))
	assert(m.seat<0 and not b.taken.has(1) and m.detour.is_empty())
	assert(not m.movement.landing.is_finite() and m.movement.screened_slot<0 and not m.field_offset.is_finite())
	assert(m.spread_until<s.tick and not u.relay.active and u.path.is_empty())
	assert(Sim.Coordination.limit_step(s,u,m,step).is_equal_approx(m.at))
	assert(not m.movement.move_up(s,u,m))
	print("Screened attack, missing support and mid-bound stop ",team," PASS")

func handoff(team,front):
	var s=line(team,front)
	var u=s.units[0]
	var m=u.people[0]
	var guard=u.people[1]
	var b=s.behavior
	for x in [0.,4.]:
		wall(s,O+front.orthogonal()*x,front)
		wall(s,O+front.orthogonal()*x+front*6.,front)
	b.corner.index_slots(b)
	assert(b.choose(s,u,m,m.at) and b.choose(s,u,guard,guard.at))
	m.settled=true
	guard.settled=true
	m.movement.arrived=25
	guard.movement.arrived=25
	var relay=u.relay
	relay.active=true
	relay.started=true
	relay.since=s.tick
	relay.remaining=3.
	relay.join(s,m,relay.moving_side)
	relay.join(s,guard,1-relay.moving_side)
	m.relay_role=Sim.Relay.TRAVEL
	m.relay_depart=s.tick+1
	guard.mark=99
	guard.aim_at=u.last_focus
	guard.lift=1.
	guard.fired=s.tick
	assert(relay.has_cover(s,u))
	var dest=O+front*6.
	m.movement.stage(s,u,m,dest,dest,b.COVER_BOUND)
	# The third man has a target but was not assigned to stay.
	guard.refill_left=5
	assert(not relay.has_cover(s,u))
	s.tick+=1
	relay.update(s,u,false)
	assert(not m.movement.proposal.is_finite() and m.settled and m.seat==0 and not b.taken.has(1))
	assert(not u.link.breach)
	# A lone scout or an empty reservation cannot move the squad marker.
	u.link.guns=2
	guard.refill_left=0
	for soldier in [m,guard]:
		assert(not Sim.Coordination.line_ahead(s,u))
		var aim=soldier.at+front*6.
		assert(b.choose(s,u,soldier,aim,true,Vector2.INF,false,b.COVER_BOUND))
		assert(not Sim.Coordination.line_ahead(s,u))
		soldier.at=b.spots[soldier.seat]
		soldier.settled=true
	assert(Sim.Coordination.line_ahead(s,u))
	assert(s.stand_by(u,team))
	assert(not Sim.Coordination.line_ahead(s,u) and m.settled and guard.settled)
	print("Reserved handoff, lost covering fire and front pair ",team," PASS")

func watch(team,front):
	var s=line(team,front)
	var u=s.units[0]
	var m=u.people[0]
	var b=s.behavior
	# The former rear guard has a different centre from the squad.
	m.at=O-front*21.
	m.prev=m.at
	m.rival_pos=m.at+front*31.
	m.aim_at=m.rival_pos
	var home=m.at
	var near=home+front*2.
	wall(s,home+front*7.,front)
	wall(s,near,front)
	b.corner.index_slots(b)
	assert(s.stand_by(u,team) and Sim.Default.local_watch(s,u))
	s.spacing.prepare(s)
	assert(b.adjust(s,u,m,u.pos,0)==near and m.seat==1)
	var step=home+front*.23
	assert(Sim.Coordination.limit_step(s,u,m,step).is_equal_approx(step))
	m.at=near
	m.prev=near
	s.tick+=6
	assert(b.adjust(s,u,m,u.pos,0)==near and m.settled)
	u.contact=false
	u.alert=-1
	for i in 40:
		s.tick+=1
		assert(b.adjust(s,u,m,u.pos,0)==near and m.settled)
		assert(not m.movement.move_up(s,u,m))
	assert(m.movement.watch_at==home)
	assert(s.set_objective([u],O+front*45.,team)==1)
	assert(not m.movement.watch_at.is_finite() and Sim.Default.attacking(u))
	print("Local cover from actual feet, quiet hold and re-order ",team," PASS")

func _initialize():
	for team in 2:
		var front=Vector2.RIGHT if team==0 else Vector2.LEFT
		volunteer(team,front)
		watch(team,front)
		handoff(team,front)
	quit()
