extends SceneTree
const S=preload("res://src/simulation.gd")

func section(team:int):
	var s=S.new()
	var origin=Vector2(-48,-85)
	var u=s.spawn(team,S.Roster.INF,origin,0)
	s.groups[team].append(u)
	var enemy=s.spawn(1-team,S.Roster.INF,origin+Vector2(51,0),0)
	s.groups[1-team].append(enemy)
	s.refresh_numbers()
	s.contact_system.prepare(s)
	assert(s.set_objective([u],enemy.pos,team)==1)
	u.contact=true
	s.tick=100
	var target=enemy.people[0]
	for m in u.people:
		m.at=origin+Vector2.DOWN*1.5*m.number
		m.prev=m.at
		m.rival=target.identity
		m.rival_pos=target.at
		m.heading=m.at.angle_to_point(target.at)
	s.spacing.prepare(s)
	var fire=u.element
	var gun=u.people[4 if team==0 else 2]
	s.behavior.add(s,gun.at,"石墙旁",{},Vector2.LEFT,Rect2(gun.at+Vector2(.8,-1.),Vector2(.8,2.)))
	assert(s.behavior.choose(s,u,gun,gun.at))
	gun.settled=true
	gun.mark=target.identity
	gun.aim_at=target.at
	gun.fired_at=target.at
	gun.lift=1.
	gun.fired=s.tick-18
	var scout=u.people[6]
	fire.prepare(s,u)
	assert(fire.active and fire.posted(s,u,gun))
	assert(not fire.depart(s,u,scout,false))
	assert(fire.depart(s,u,scout,true))
	gun.fired=s.tick
	gun.refill_left=8
	s.tick+=1
	fire.prepare(s,u)
	assert(not fire.depart(s,u,scout,false))
	gun.refill_left=0
	gun.fired_at=target.at+Vector2(0,35)
	s.tick+=1
	fire.prepare(s,u)
	assert(not fire.depart(s,u,scout,false))
	gun.fired_at=target.at
	s.tick+=1
	fire.prepare(s,u)
	var accepted=0
	for m in u.people:
		if fire.depart(s,u,m,false):accepted+=1
	assert(accepted==u.alive/3 and accepted==fire.backed_runs)
	assert(not fire.movers.has(gun.identity) and gun.settled)
	# Do not count the same actor twice when a second decision also
	# dispatches him, or allow a delayed departure to be filled again.
	var first=s.contact_system.actors[fire.movers.keys()[0]]
	first.spread_at=s.tick+4
	first.spread_until=s.tick+15
	assert(fire.depart(s,u,first,false) and fire.movers.size()==accepted)
	s.tick+=1
	fire.prepare(s,u)
	assert(fire.movers.has(first.identity))
	assert(s.stand_by(u,team) and not fire.active and fire.movers.is_empty())
	print("Team ",team," keeps a posted weapon, rejects reload, wrong sector and stale fire, releases ",accepted," PASS")

func roster():
	var s=S.new(S.COAST)
	s.start(194407,S.Opening.DISTANCE,true)
	assert(s.squad_count(0)==9 and s.squad_count(1)==3 and s.initial==[116,35])
	assert(s.medics(0).kind==S.Roster.AID and s.medics(0).people.size()==2)
	assert(s.medics(1).kind==S.Roster.AID and s.medics(1).people.size()==2)
	var ids={}
	var units=s.groups[0].slice(0,9)
	var platoons=S.Coordination.platoons(units)
	assert(platoons.size()==3)
	for group in platoons:
		assert(group.size()==3)
		var weapons=[0,0]
		for unit in group:
			assert(unit.kind==S.Roster.INF and unit.people.size()==12)
			for m in unit.people:
				assert(not ids.has(m.identity) and m.home==unit.lane and s.valid(m.at))
				if m.kit==S.Roster.US_SUPPORT:weapons[0]+=1
				if m.kit==S.Roster.AUTO:weapons[1]+=1
				ids[m.identity]=true
		assert(weapons==[1,2])
	assert(ids.size()==108)
	var ninth=units[8]
	var soldier=ninth.people[2]
	var party=S.Formation.apply(s,0,[soldier.identity],S.Formation.SEPARATE)
	assert(party.size()==1 and party[0].platoon==2 and soldier.home==8)
	assert(S.Formation.apply(s,0,[soldier.identity],S.Formation.RETURN)==[ninth])
	assert(ninth.people.size()==12 and ninth.people[2]==soldier and s.medics(0).people.size()==2)
	print("Nine independent squads, three platoons, distinct soldiers, detach and return PASS")

func _initialize():
	for team in 2:section(team)
	roster()
	quit()
