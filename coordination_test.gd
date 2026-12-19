extends SceneTree
var Patrol=load(get_script().resource_path.get_base_dir().path_join("encounter_fixture.gd"))
const Sim=preload("res://src/simulation.gd")
const Link=Sim.Coordination

# Use the production controller. With a visible contact and a shared order,
# time alone must never overwrite a hold or create an extra entry permit.
func permissions():
	var s=Sim.new()
	s.start()
	var line=s.groups[0].slice(0,3)
	for i in 3:
		var u=line[i]
		u.pos=Vector2(-21.,(i-1)*5.)
		u.link.center=u.pos
		u.link.gap=31.
		u.link.other=u.pos+Vector2.RIGHT*31.
		for m in u.people:m.at=u.pos+m.slot
		u.people[0].wounded=8.
		u.people[1].wounded=8.
	for t in 220:
		s.tick+=1
		s.coordination[0].decide(s,0)
		for u in line:assert(u.link.hold and not u.link.breach)
	for u in line:u.people[1].wounded=.0
	s.coordination[0].decide(s,0)
	var active=line.filter(func(u):return u.link.breach)
	assert(active.size()==1 and active[0].link.leader==1)
	var v=active[0]
	var member=v.people[2]
	member.rival_pos=member.at+Vector2.RIGHT*20.
	var forward=member.at+Vector2.RIGHT*.25
	assert(Link.limit_step(s,v,member,forward).is_equal_approx(forward))
	v.people[1].lost=true
	s.tick+=1
	s.coordination[0].decide(s,0)
	assert(v.link.hold and not v.link.breach)
	assert(Link.limit_step(s,v,member,forward).is_equal_approx(member.at))
	member.rival_pos=member.at+Vector2.RIGHT*5.
	assert(Link.limit_step(s,v,member,forward).x<member.at.x)
	var before=line[1].mission
	assert(s.set_objective([line[0]],Vector2(-53.,-25.),0)==1)
	s.coordination[0].decide(s,0)
	assert(not line[0].link.hold and line[1].mission==before)
	print("Persistent spacing, deputy authorisation, revocation and independent orders PASS")

# No orders, injected events or camera dependencies during this match.
func encounter():
	var s=Sim.new()
	Patrol.crossing(s)
	var held={}
	var advanced={}
	var entered={}
	var followed=[0,0]
	var closest=INF
	var aid=[0,0]
	for t in 2400:
		s.step()
		s.events.clear()
		for side in 2:
			var moving=0
			var passes=0
			for u in s.groups[side]:
				var c=u.link
				if u.kind==Sim.Roster.AID:
					if u.medwork>0:aid[side]+=1
					elif not u.care and c.aid_gap>6. and c.aid_gap<21.:followed[side]+=1
					continue
				if u.retreat<=0. and u.order!="重整" and u.pos.distance_to(u.last)>.035:
					advanced[u.id]=true
					moving+=1
				if c.hold:
					held[u.id]=true
					assert(not c.breach and u.pos==u.last)
				if c.breach:
					passes+=1
					entered[u.id]=true
					assert(c.leader in [0,1] and c.blocked and s.tick-c.committed<Link.ENTRY_TIME)
				closest=minf(closest,c.gap)
			assert(moving<=2 and passes<=1)
			if t==0:assert(moving==1)
		if s.winner>=0:break
	assert(s.winner>=0 and advanced.size()==6 and held.size()==6)
	assert(closest>8. and not entered.is_empty())
	assert(followed.min()>20 and aid.min()>10 and s.rescued.min()>0)
	print("Full encounter. Closest visible infantry ",snappedf(closest,.01)," authorisations ",entered.size()," aid ticks ",aid," PASS")

# An isolated, stationary pair in the previously invalid band. Leave the real
# focus, animation, landing, reaction and injury calculations intact.
func close_contacts():
	var ticks=[]
	var misses=0
	var hits=0
	for n in 16:
		var s=Sim.new()
		s.rng.seed=101+n
		s.spawn(0,0,Vector2(-2.,-96.),0)
		s.spawn(1,0,Vector2(2.,-96.),0)
		for u in s.units:
			u.auto=false
			for i in u.people.size():
				var m=u.people[i]
				m.lost=i>0
				m.slot=Vector2.ZERO
				m.at=u.pos
				m.prev=m.at
		s.refresh_numbers()
		for t in 120:
			var hp=[s.units[0].people[0].hp,s.units[1].people[0].hp]
			s.step()
			for e in s.events:
				if e[0]!="shot":continue
				var peer=1-e[3]
				assert(e[1].distance_to(e[2])<10.)
				if e[5]:
					hits+=1
					assert(s.units[peer].people[0].hp<hp[peer])
				else:
					misses+=1
					assert(s.units[peer].people[0].hp==hp[peer])
			s.events.clear()
			if s.fallen.max()+s.injuries.max()>0:break
		ticks.append(s.tick)
	ticks.sort()
	var median=(ticks[7]+ticks[8])*.5*Sim.STEP
	assert(median<3. and ticks[-1]<120 and misses>0 and hits>=16)
	var w=Sim.new()
	w.sight.add(Rect2(-.1,-97.,.2,2.))
	assert(not w.contact_system.legal(w,Vector2(-2.,-96.),Vector2(2.,-96.),96.))
	print("16 close pairs. Median first casualty ",median," s, hits ",hits," misses ",misses,", obstruction PASS")

# Keep autonomy enabled when the two groups unexpectedly meet. Every
# actor retains navigation, animation and the usual reactions to events.
func unexpected_contact(seed_value):
	var s=Sim.new()
	s.start(seed_value)
	for u in s.units:
		if u.lane!=1:
			for m in u.people:m.lost=true
			continue
		u.pos=Vector2(-6. if u.team==0 else 6.,-96.)
		u.last=u.pos
		for m in u.people:
			m.at=u.pos+m.slot
			m.prev=m.at
		s.set_objective([u],Vector2(-u.pos.x*5.,-96.),u.team)
	s.refresh_numbers()
	s.contact_system.prepare(s)
	var first=0
	for t in 37:
		s.step()
		s.events.clear()
		for side in 2:
			var c=s.groups[side][1].link
			assert(not c.breach)
			if t==0:assert(c.gap<8.)
			if t==36:assert(c.gap>13.)
		if first==0 and s.fallen.max()+s.injuries.max()>0:first=s.tick
	assert(first>0 and first<37)
	return first

func aid_returns(side,transport):
	var s=Sim.new()
	Patrol.crossing(s)
	var squad=s.groups[side][1]
	var med=s.groups[side][3]
	var m=squad.people[0]
	for u in s.units:
		if u.team!=side:u.waiting=true
		elif u.kind==Sim.Roster.INF:
			s.clear_objective(u)
			u.path.clear()
			u.waiting=true
	if transport:
		# Keep all three groups together on clear ground to exercise
		# stretcher transport separately from the village opening.
		var flip=1. if side else -1.
		for unit in s.groups[side]:
			unit.pos=Vector2((42. if unit==med else 32.)*flip,-92.+(unit.lane-1)*9. if unit!=med else -92.)
			unit.last=unit.pos
			for person in unit.people:
				person.at=unit.pos+person.slot
				person.prev=person.at
		m.at=squad.pos
		m.prev=m.at
	m.wounded=16.
	m.hp=0.
	s.refresh_numbers()
	var helped=false
	var returned=false
	for t in 220:
		s.step()
		s.events.clear()
		if med.medwork>0:
			helped=true
			assert(med.care)
		if helped and s.rescued[side]>0 and not med.care and med.link.aid_gap>6. and med.order=="随队待命":
			returned=true
			break
	assert(returned and med.medwork==0 and m.job==0 and med.mission==null)
	if transport:assert(s.relief.deliveries[side]>0 and s.relief.saves[side]>0)
	print("Crew ",side," completed care and returned to standby, transport ",transport," PASS")

func _initialize():
	for side in 2:
		aid_returns(side,false)
		aid_returns(side,true)
	var times=[]
	for i in range(101,109):times.append(unexpected_contact(i))
	print("Autonomous close contacts. First casualties in ticks ",times," PASS")
	permissions()
	close_contacts()
	encounter()
	quit()
