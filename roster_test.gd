extends SceneTree
# Check the actual roster data and simulations used by all three modes.
const Match=preload("res://src/simulation.gd")
const Org=Match.Roster
const Contact=Match.Contact

func check_match(s,total):
	var heads=[0,0]
	var medics=[0,0]

	var kits={}
	var tags={}
	s.contact_system.prepare(s)
	for u in s.units:
		var n=u.people.size()
		assert(n==u.total() and n<Contact.BLOCK)
		if u.kind==Org.INF:assert(n==(12 if u.team==0 else 9))
		if u.kind==Org.AID:
			medics[u.team]+=n
			assert(n==2)
		if u.kind==Org.ENG:assert(n>=6 and n<=11)
		heads[u.team]+=n
		for i in n:
			var m=u.people[i]
			var key=u.id*Contact.BLOCK+i
			assert(not tags.has(key) and m.duty!="" and s.valid(m.at))
			assert(s.contact_system.point(s,1-u.team,key)==m.at)
			assert(s.contact_system.point(s,u.team,key)==Vector2.INF)
			tags[key]=m
			if u.kind==Org.AID:
				assert(m.kit==Org.BAG and not s.contact_system.eligible(u,m))
			else:
				assert(m.kit!=Org.BAG)
				kits[m.kit]=true
		assert(s.contact_system.point(s,1-u.team,u.id*Contact.BLOCK+n)==Vector2.INF)
	assert(medics==[6,6] and kits.size()==7 and heads==[total,total] and heads==s.troops)

func relative_strength():
	var results=[]
	for team in 2:
		var s=Match.new()
		s.start(Match.FIELD,400,0,7711)
		var u=s.units.filter(func(q):return q.team==team and q.kind==0)[0]
		for m in u.people:
			m.nerve=1.
			m.cover=false
			s.apply_pressure(u,m,.10,false)
		results.append(u.morale)
		u.decision=s.tick+100
		u.morale=39.
		for i in 3:u.people[i].wounded=12.
		s.refresh_numbers()
		s.march(u)
		if team==0:
			assert(u.retreat==0.)
			u.people[3].wounded=12.
			s.refresh_numbers()
			s.march(u)
		assert(u.retreat>0.)
	assert(is_equal_approx(results[0],results[1]))
	print("Proportional morale, squad-dependent regroup check PASS")

func _initialize():
	relative_strength()
	for players in [300,400,500]:
		for mode in 3:
			var s=Match.new()
			s.start(mode,players,0,441)
			check_match(s,players/2-(20 if mode==Match.BASE else 0))
			for team in 2:
				assert(s.aid_count(team)==6)
				if mode==Match.BASE:
					assert(s.build(team,0,Match.HOMES[team]+Vector2(0,28))=="")
					s.structures[-1].timer=0.
					assert(s.recruit(team,2)!="" and s.reserve(team)==20)
					assert(s.recruit(team,0)=="")
					assert(s.reserve(team)==20-Org.size_of(team,0))
					assert(s.recruit(team,1)=="")
					assert(s.reserve(team)==12-Org.size_of(team,0))
					assert(s.recruit(team,0)!="")
				if mode==Match.LAB:
					var v=s.units.filter(func(u):return u.team==team and u.kind==0)[0]
					s.units.erase(v)
					s.refresh_numbers()
					assert(s.recruit(team,0)=="" and s.units[-1].total()==v.total())
					assert(s.reserve(team)==0 and s.recruit(team,2)!="")
	print("All 9 deployments, slot IDs, medical teams, queues, sandbox limits PASS")
	var s=Match.new()
	s.start(Match.FIELD,300,0,441)
	var u=s.units[1]
	Match.Pose.signal_stop(u,12)
	assert(u.speaker==0)
	u.people[0].wounded=16.
	Match.Pose.signal_stop(u,32)
	assert(u.speaker==1)
	u.people[0].wounded=.0
	var used=[]
	for k in Org.BAG:
		var impact=Contact.effect(k,.81,.5)
		assert(impact>0. and impact>Contact.effect(k,.28,.5))
		u.people[k].cover=false
		s.apply_pressure(u,u.people[k],impact,false)
		assert(is_equal_approx(u.people[k].hp,maxf(.0,1.-impact)))
		if u.people[k].hp>0.:assert(u.people[k].hesitate>s.tick)
		else:assert(u.people[k].wounded>0. or u.people[k].lost)
		used.append(impact)
	assert(Contact.effect(Org.BAG,1.,1.)==0. and used.min()<used.max())
	u.people[8].cover=true
	s.apply_pressure(u,u.people[8],used[0],false)
	assert(u.people[8].hp>u.people[0].hp)
	print("Individual effects, shelter and leadership fallback PASS")
	s=Match.new()
	s.start(Match.FIELD,400,1,194407)
	var groups={}
	for i in 560:
		s.step()
		for event in s.events:
			if event[0]=="shot":
				assert(event[7]!=Org.BAG)
				groups[event[7]]=true
		s.events.clear()
		for team in 2:
			assert(s.troops[team]+s.injuries[team]+s.fallen[team]==200)
			assert(s.contact_system.actions[team][Org.BAG]==0)
			var truck=s.fleet.car(team,0)
			if truck.loaded():assert(truck.unit.alive<=Org.size_of(team,0) and truck.unit.alive>0)
	assert(groups.size()==7 and s.contact_system.endured.min()>0.)
	print("Seven standard kits observed in play, noncombatants and head counts PASS")
	quit()
