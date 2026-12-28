extends SceneTree
## Decisions on unmarked terrain. The target is outside either scenario's post.
const S=preload("res://src/simulation.gd")
const Move=preload("res://src/individual_move.gd")
const O=Vector2(-46.,-54.)
class Ground:
	const TITLE="试验地"
	const TARGET="区域"
	const SECTIONS=[]
	const ATTACK=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
	func ground(_p):return .0
	func terrain():return {"buildings":[],"turns":{},"trees":[],"shelter":[]}

func field(team):
	var s=S.new(912,Ground.new())
	s.rng.seed=12
	var u=s.spawn(team,S.Roster.INF,O,0)
	u.people.resize(3)
	s.groups[team].append(u)
	for i in 3:
		var m=u.people[i]
		m.at=O+Vector2.DOWN*4.*i
		m.prev=m.at
		m.heading=.0
		m.next_scan=0
	var enemy=s.spawn(1-team,S.Roster.INF,O+Vector2(58.,0.),0)
	enemy.people.resize(1)
	enemy.people[0].at=enemy.pos
	s.groups[1-team].append(enemy)
	s.refresh_numbers()
	s.contact_system.prepare(s)
	assert(s.set_objective([u],O+Vector2(60.,0.),team)==1)
	u.link.center=u.pos
	u.contact=true
	u.alert=200
	u.last_focus=enemy.pos
	s.tick=50
	s.spacing.prepare(s)
	return s

func wall(s,p,front=Vector2.RIGHT):
	s.behavior.add(s,p,"石墙旁",{},-front,Rect2(p+front*1.2-Vector2(.4,2.),Vector2(.8,4.)))

func memory(team):
	var s=field(team)
	var u=s.groups[team][0]
	var m=u.people[0]
	var b=s.behavior
	var state=s.rng.state
	var hit=O+Vector2(4.,0.)
	var a=O+Vector2(6.,0.)
	var c=O+Vector2(6.,-3.5)
	wall(s,a)
	wall(s,c)
	b.corner.index_slots(b)
	assert(b.preview(s,u,m,a,true)==a)
	s.sight.add(Rect2(O+Vector2(1.,1.),Vector2(2.,3.)))
	Move.witness(s,u,u.people[2],hit)
	assert(m.movement.loss==hit and not u.people[1].movement.loss.is_finite())
	assert(b.preview(s,u,m,a,true)==c and b.taken.is_empty())
	assert(m.movement.risk(s.tick,O,a)>m.movement.risk(s.tick,O,a,PackedVector2Array([c])))
	assert(m.movement.risk(s.tick,O,O-Vector2.RIGHT)==.0)
	# Do not drop the only refuge, or blacklist that ground indefinitely.
	b.taken[1]=true
	assert(b.preview(s,u,m,a,true)==a)
	b.taken.erase(1)
	s.tick+=Move.LOSS_LIFE
	assert(b.preview(s,u,m,a,true)==a and s.rng.state==state)
	s.reflex.notice(s,O+Vector2(22.,0.),O+Vector2(1.3,0.),1-team,false)
	assert(m.movement.impact_tick==s.tick and u.people[1].movement.impact_tick<0)
	assert(m.movement.risk(s.tick,O,a)>0.)
	s.tick+=Move.IMPACT_LIFE
	assert(m.movement.risk(s.tick,O,a)==.0)
	print("Local sight, near miss, route cost, sole refuge and expiry ",team," PASS")

func staged(team):
	var s=field(team)
	var u=s.groups[team][0]
	var m=u.people[0]
	var peer=u.people[1]
	var foe=s.groups[1-team][0].people[0]
	var b=s.behavior
	var r=u.relay
	var a=O+Vector2(7.,0.)
	wall(s,O)
	wall(s,a)
	wall(s,peer.at)
	b.corner.index_slots(b)
	for p in [m,peer]:
		assert(b.choose(s,u,p,p.at))
		p.settled=true
	m.rival=foe.identity
	m.rival_pos=foe.at
	b.reconsider(s,u)
	r.active=true
	r.join(s,m,r.moving_side)
	r.join(s,peer,1-r.moving_side)
	r.start_step(s,u,false)
	assert(m.relay_role==S.Relay.TRAVEL and m.movement.landing==a)
	assert(m.settled and m.seat==0 and b.taken.has(0) and not b.taken.has(1))
	s.tick=m.relay_depart+8
	peer.mark=foe.identity
	peer.lift=1.
	peer.aim_at=foe.at
	peer.fired=s.tick
	peer.fired_at=foe.at+Vector2(0.,30.)
	m.movement.depart(s,u,m)
	assert(m.movement.checking and m.seat==0 and m.relay_depart>s.tick)
	peer.fired_at=foe.at
	peer.refill_left=6
	s.tick+=1
	m.movement.depart(s,u,m)
	assert(m.movement.checking and m.settled and b.taken.has(0))
	peer.refill_left=0
	s.tick+=1
	m.movement.depart(s,u,m)
	assert(not m.settled and m.seat==1 and m.relay_point==a and not b.taken.has(0))
	assert(not m.movement.proposal.is_finite())
	print("Real fire, late reload and protected departure ",team," PASS")
	return s

func blocked(team):
	var s=field(team)
	var u=s.groups[team][0]
	var m=u.people[0]
	var b=s.behavior
	var a=O+Vector2(7.,0.)
	wall(s,O)
	wall(s,a)
	b.corner.index_slots(b)
	assert(b.choose(s,u,m,m.at))
	m.settled=true
	m.relay_role=S.Relay.TRAVEL
	m.relay_depart=s.tick
	m.movement.stage(s,u,m,a,a,b.NORMAL)
	b.taken[1]=true
	m.movement.depart(s,u,m)
	assert(m.relay_role==S.Relay.SUPPORT and m.settled and m.seat==0 and b.taken.size()==2)
	b.taken.erase(1)
	m.rival=5
	m.rival_pos=u.last_focus
	assert(m.movement.wait_for_gap(s,u,m,a,false))
	s.tick+=25
	assert(not m.movement.wait_for_gap(s,u,m,a,false))
	m.movement.stage(s,u,m,a,a,b.NORMAL)
	assert(s.set_objective([u],a,team,true)==1)
	assert(m.seat<0 and not m.movement.proposal.is_finite() and not m.movement.wait_for_gap(s,u,m,a,false))
	print("Occupied landing, bounded wait and direct override ",team," PASS")

func relief(team):
	var s=field(team)
	var u=s.groups[team][0]
	var peer=u.people[0]
	var m=u.people[1]
	var other=u.people[2]
	var foe=s.groups[1-team][0].people[0]
	var system=s.contact_system
	wall(s,peer.at)
	s.behavior.corner.index_slots(s.behavior)
	assert(s.behavior.choose(s,u,peer,peer.at))
	peer.settled=true
	peer.fired_at=foe.at
	peer.fired=s.tick-1
	peer.movement.last_target=foe.identity
	peer.refill_left=15
	peer.ammo=0
	m.motion.y=1.
	other.motion.y=1.
	var reach=S.Gear.effective_reach(m)
	# The previous shooter's stored actor number grants no knowledge.
	assert(system.relieve(s,u,m,m.at,reach)==-1)
	assert(S.Mind.in_view(m,m.at,foe.at) and s.sight.clear(m.at,foe.at))
	m.sense.remember(foe.at,s.tick,foe.identity)
	assert(system.relieve(s,u,m,m.at,reach)==foe.identity)
	other.mark=foe.identity
	assert(system.relieve(s,u,m,m.at,reach)==-1)
	other.mark=-1
	m.pressure.pinned=true
	assert(system.relieve(s,u,m,m.at,reach)==-1)
	m.pressure.clear()
	system.advance(s,u)
	assert(m.movement.assisting==foe.identity and m.mark==foe.identity)
	assert(other.movement.assisting==-1 and m.fired<s.tick and m.ready>s.tick)
	system.release(m,s.tick+1)
	system.release(other,s.tick+1)
	s.sight.add(Rect2(O+Vector2(20.,-8.),Vector2(2.,20.)))
	assert(system.relieve(s,u,m,m.at,reach)==-1)
	print("One voluntary relief, normal aim time and blocked line ",team," PASS")

func guard(team):
	var s=field(team)
	var u=s.groups[team][0]
	var mover=u.people[0]
	var gun=u.people[1]
	var buddy=u.people[2]
	var foe=s.groups[1-team][0].people[0]
	var b=s.behavior
	var goal=O+Vector2(7.,0.)
	var r=u.relay
	wall(s,O)
	wall(s,goal)
	b.corner.index_slots(b)
	assert(b.choose(s,u,mover,O))
	mover.settled=true
	mover.movement.arrived=s.tick-30
	mover.rival=foe.identity
	mover.rival_pos=foe.at
	u.link.hold=true
	u.link.gap=58.
	u.link.other=foe.at
	u.mission.command.base=true
	u.aiming=2
	S.Gear.equip(gun,S.Roster.SUPPORT if team else S.Roster.US_SUPPORT)
	for g in [gun,buddy]:
		g.mark=foe.identity
		g.aim_at=foe.at
		g.motion.y=1.
		g.lift=1.
		g.fired=s.tick
		g.fired_at=foe.at
	buddy.refill_left=1
	r.update(s,u,true)
	assert(not r.active and mover.seat==0)
	s.tick+=6
	buddy.refill_left=0
	r.update(s,u,true)
	assert(r.linking and r.active and mover.movement.landing==goal and mover.settled)
	assert(gun.relay_role==S.Relay.SUPPORT and buddy.relay_role==S.Relay.SUPPORT)
	s.tick=mover.relay_depart
	r.update(s,u,true)
	assert(mover.seat==1 and not mover.settled and mover.relay_point==goal)
	assert(u.pos==O and u.link.hold and u.mission.command.anchor(s,u))
	print("One idle rifleman moves under cover, both shooters remain ",team," PASS")

func search_exchange(team):
	var s=field(team)
	var u=s.groups[team][0]
	var guard=u.people[0]
	var mover=u.people[1]
	var relay=u.relay
	var b=s.behavior
	var far=O+Vector2.RIGHT*52.
	for soldier in [guard,mover]:
		wall(s,soldier.at)
		wall(s,soldier.at+Vector2.RIGHT*6.)
	b.corner.index_slots(b)
	for soldier in [guard,mover]:
		assert(b.choose(s,u,soldier,soldier.at))
		soldier.settled=true
		soldier.sense.remember(far,s.tick-6)
		soldier.decision.heard=0
		soldier.next_scan=s.tick+12
	s.spacing.prepare(s)
	u.contact=false
	u.aiming=0
	assert(relay.search_guard(s,u,guard) and relay.search_guard(s,u,mover))
	var start=mover.at
	# No message, no advance to the buddy's target. A personal sighting
	# ages into a search, but can never authorise fire by itself.
	mover.sense.forget()
	assert(not relay.search_bound(s,u,guard,mover,false))
	mover.sense.remember(far,s.tick-5)
	assert(relay.search_bound(s,u,guard,mover,false))
	assert(guard.relay_role==S.Relay.SUPPORT and mover.relay_role==S.Relay.TRAVEL)
	assert(guard.mark==-1 and guard.ammo>0 and mover.seat>=0 and not mover.settled)
	assert(mover.relay_point.x>start.x+.8 and b.taken.has(guard.seat))
	s.tick=mover.relay_depart+3
	# The message expires during the step, just as another squad takes
	# its turn. The runner must reach cover before anyone else can leave.
	mover.sense.forget()
	guard.sense.forget()
	u.link.hold=true
	relay.continue_search(s,u,false)
	assert(relay.probing and not mover.sense.focus(s.tick).is_finite())
	assert(not mover.settled and relay.probe_swaps==0)
	mover.at=mover.relay_point
	mover.prev=mover.at
	for i in 7:
		s.tick+=1
		s.spacing.prepare(s)
		if i==6:u.link.hold=false
		relay.continue_search(s,u,not u.link.hold)
		if i<6:assert(relay.probe_swaps==0 and guard.settled)
	assert(relay.probe_swaps==1 and mover.relay_role==S.Relay.SUPPORT and mover.settled)
	assert(guard.relay_role==S.Relay.TRAVEL and guard.seat>=0 and guard.relay_point.x>guard.at.x+.8)
	var assigned=guard.seat
	mover.pressure.pinned=true
	relay.continue_search(s,u)
	assert(not relay.active and not relay.probing and guard.seat==assigned and b.taken.has(assigned))
	u.mission.defending=true
	s.tick+=10
	relay.update(s,u,false)
	assert(not relay.probing and relay.probe_swaps==1)
	print("Lost contact, covered search, verified arrival, exchange, interrupted guard and defence ",team," PASS")

func _initialize():
	for side in 2:
		search_exchange(side)
		memory(side)
		staged(side)
		blocked(side)
		relief(side)
		guard(side)
	quit()
