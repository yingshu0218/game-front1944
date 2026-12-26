extends SceneTree
var Patrol=load(get_script().resource_path.get_base_dir().path_join("encounter_fixture.gd"))
const Sim=preload("res://src/simulation.gd")
const Relay=Sim.Relay
const Link=Sim.Coordination

# Deliberately put the strongest gun, a burst and a reload on separate men.
# Choosing a group must not consume the spots used in the look-ahead.
func selection():
	var s=Sim.new()
	s.start()
	s.tick=80
	for side in 2:
		var u=s.groups[side][0]
		var row=u.people
		var gun=row[4 if side==0 else 2]
		var burst=row[0] # Both leaders carry the squad SMG.
		gun.mark=s.groups[1-side][0].people[0].identity
		gun.aim_at=u.dest
		gun.lift=1.
		gun.fired=s.tick-1
		burst.mark=gun.mark
		burst.sequence_left=1
		assert(Relay.in_burst(s,burst))
		row[3].refill_left=3
		var seats=s.behavior.taken.duplicate()
		var team=u.relay.select_movers(s,u,row,false)
		assert(team.size() in [2,3] and not team.has(gun) and not team.has(burst) and not team.has(row[3]))
		assert(seats==s.behavior.taken)
		for actor in row:actor.relay_role=Relay.SUPPORT if not team.has(actor) else Relay.SETTLE
		var next=u.relay.select_movers(s,u,row,true)
		assert(not next.is_empty() and not next.has(burst))
		for actor in next:assert(not team.has(actor))
		assert(u.relay.select_movers(s,u,[gun,burst],false).is_empty())
		burst.sequence_left=0
		assert(u.relay.select_movers(s,u,[gun,burst],false)==[burst])

# Loss of supporting fire cancels a pending departure. Treatment, point
# orders, guard orders and a cancelled mission cannot start a link-up.
func orders():
	var s=Sim.new()
	s.start()
	var u=s.groups[0][0]
	var guard=u.people[0]
	var runner=u.people[1]
	s.tick=80
	u.contact=true
	u.aiming=1
	guard.relay_role=Relay.SUPPORT
	runner.relay_role=Relay.TRAVEL
	runner.relay_point=u.pos
	runner.relay_depart=s.tick+3
	u.relay.active=true
	u.relay.started=true
	u.relay.linking=true
	u.relay.since=s.tick
	guard.refill_left=2
	u.relay.update(s,u,true)
	assert(not u.relay.active and runner.relay_role==Relay.FREE)
	guard.refill_left=0
	guard.mark=s.groups[1][0].people[0].identity
	guard.prev=guard.at
	guard.aim_at=u.dest
	guard.lift=1.
	guard.fired=s.tick
	assert(Link.provides_fire(s,u,guard))
	guard.job=1
	assert(not Link.provides_fire(s,u,guard))
	guard.job=0
	u.medwork=1
	u.relay.update(s,u,true)
	assert(not u.relay.active)
	u.medwork=0
	for defend in [false,true]:
		assert(s.set_objective([u],u.pos,0,not defend,defend)==1)
		u.mission.catch_up=true
		u.aiming=1
		u.contact=true
		u.relay.update(s,u,false)
		assert(not u.relay.linking and not Link.regroup(s,u))
	assert(s.stand_by(u,0))
	assert(not u.relay.active and u.link.covering<0 and not u.link.reported.is_finite())

func encounter():
	var s=Sim.new()
	Patrol.crossing(s)
	var shots=[0,0]
	var cover=[0,0]
	var reports=0
	var taken=0
	var following=0
	var receiving=0
	var timed=0
	for frame in 2400:
		s.step()
		for u in s.units:
			var c=u.link
			if u.kind!=Sim.Roster.INF:
				assert(not u.relay.active and c.covering<0)
				continue
			if c.covering>=0:
				var peer=s.units[c.covering]
				assert(peer!=u and peer.team==u.team and peer.mission and peer.mission.center==u.mission.center)
				var job=u.mission.support
				assert(c.hold)
				if job.receiver==peer.id:
					# Relief may start while both squads hold. Credit requires
					# covering fire in the requested sector on this tick.
					assert(job.until>s.tick and c.reported==job.focus and c.reported.is_finite())
					if peer.link.covered_by==u.id:
						assert(c.guns>0 and job.confirmed==s.tick and peer.mission.support.supported==s.tick)
				else:
					assert(not peer.link.hold and c.guns>0)
				cover[u.team]+=1
				if c.reported.is_finite():reports+=1
				if c.assigned>=0:
					assert(c.reported.is_finite() and s.contact_system.owners[c.assigned]==u)
					taken+=1
			var advancing=false
			var supporting=0
			var num=0
			for m in u.people:
				if m.relay_role==Relay.TRAVEL:
					num+=1
					if m.at.distance_squared_to(m.prev)>.075*.075:advancing=true
					if u.relay.linking:
						if u.relay.closing:
							assert(u.mission.contains(m.relay_point))
						elif m.seat>=0:
							assert(m.relay_point==s.behavior.spots[m.seat])
				if m.relay_role==Relay.SUPPORT and m.fired==s.tick and m.at.distance_squared_to(m.prev)<.003:supporting+=1
			if u.relay.linking:
				assert(num<=2)
				if u.relay.closing:receiving+=1
				else:following+=1
			if advancing:
				shots[u.team]+=supporting
				timed+=1
		s.events.clear()
		if s.winner>=0:break
	assert(cover.min()>0 and reports>0 and taken>0)
	assert(following>0 and shots.min()>0 and timed>0)
	print("Squad support ",cover," reports ",reports," acquisitions ",taken," rear/entry ",[following,receiving]," covering shots ",shots," PASS")

func _initialize():
	selection()
	orders()
	encounter()
	quit()
