extends SceneTree
var Patrol=load(get_script().resource_path.get_base_dir().path_join("encounter_fixture.gd"))
const Sim=preload("res://src/simulation.gd")
const Form=Sim.Formation

func owners(s):
	var seen={}
	var keys={}
	for u in s.units:
		assert(u in s.groups[u.team])
		assert(not keys.has(u.id))
		keys[u.id]=true
		if u.detachment:assert(u.people.size()>0 and u.mission)
		for m in u.people:
			assert(not seen.has(m.identity) and s.contact_system.owners[m.identity]==u)
			assert(s.contact_system.actors[m.identity]==m)
			seen[m.identity]=true
			if m.cue_role:assert(m.cue_peer>=0 and m.cue_peer<u.people.size())
	assert(seen.size()==67 and s.units.size()==s.groups[0].size()+s.groups[1].size())
	for j in s.relief.jobs:
		assert(j.patient in j.host.people)
		for m in j.crew:assert(m in j.squad.people)
	for t in 2:assert(s.troops[t]+s.injuries[t]+s.fallen[t]==s.initial[t])

func split(s,side):
	var home=s.groups[side][1]
	var lead=home.people[0]
	var second=home.people[1]
	var third=home.people[2]
	var other=s.groups[side][0].people[1]
	var original=home.mission
	var state=s.rng.state
	var old=lead.at
	var goal=old+Vector2(-8. if side==0 else 8.,2.)
	var key=lead.identity
	var peer=other.identity
	var one=Form.apply(s,side,[key],Form.GROUP,goal)[0]
	assert(lead in one.people and lead not in home.people)
	assert(one.lead==0 and home.people[home.lead]==second)
	assert(lead.slot==Vector2.ZERO and old==lead.at and one.mission.direct and one.mission.center==s.nearest(goal))
	assert(home.mission==original and state==s.rng.state)
	assert(Form.apply(s,1-side,[key],Form.GROUP).is_empty())
	assert(Form.apply(s,side,[key,key],Form.GROUP).is_empty())
	assert(Form.apply(s,side,[key,s.groups[side][3].people[0].identity],Form.GROUP).is_empty())
	var group=Form.apply(s,side,[peer,key,third.identity],Form.GROUP)[0]
	assert(group.people[group.lead]==lead and group.mission.center==one.mission.center and not s.units.has(one))
	assert(group.people.size()==3 and group.alive==3 and group.relay!=home.relay)
	var groups=Form.apply(s,side,[peer,key],Form.SEPARATE)
	assert(groups.size()==2 and group.people==[third] and third.slot==Vector2.ZERO)
	assert(groups[0].mission!=groups[1].mission and s.groups[side].size()==7)
	assert(Form.apply(s,side,[peer,third.identity],Form.RETURN).size()==2)
	assert(s.groups[side].size()==5 and other in s.groups[side][0].people and third in home.people)
	assert(s.contact_system.owners[key]==groups[1] and s.contact_system.owners[peer].detachment==0)
	assert(s.contact_system.actors[third.identity]==third)
	owners(s)
	return lead

func _initialize():
	var s=Sim.new()
	Patrol.crossing(s)
	var a=split(s,0)
	var b=split(s,1)
	var start=[a.at,b.at]
	var dest=[s.contact_system.owners[a.identity].mission.center,s.contact_system.owners[b.identity].mission.center]
	var closest=[INF,INF]
	var combined=0
	var counted=false
	for t in 2400:
		s.step()
		s.events.clear()
		if combined==0 and t<80:
			for side in 2:closest[side]=minf(closest[side],[a,b][side].at.distance_to(dest[side]))
		# Return both leaders as soon as they reach their respective
		# orders. Waiting in the open until tick 80 can turn a soldier
		# who arrived on time into a casualty unavailable for regrouping.
		if combined==0 and t<80 and a.at.distance_to(dest[0])<2. and b.at.distance_to(dest[1])<2.:
			for m in [a,b]:
				var u=s.contact_system.owners[m.identity]
				var snapshot=[m.at,m.kit,m.hp,m.ammo,m.refill_left,m.exchanges]
				assert(Form.available(m))
				var h=Form.apply(s,u.team,[m.identity],Form.RETURN)[0]
				assert(h.people[0]==m and m.slot==m.home_slot and h.people[h.lead]==m)
				assert(snapshot==[m.at,m.kit,m.hp,m.ammo,m.refill_left,m.exchanges])
				combined+=1
		if not counted and t>110:
			for u in s.groups[0]:
				if u.kind!=Sim.Roster.INF or u.detachment:continue
				var can=u.people.filter(func(m):return Form.available(m) and m.exchanges>0)
				if can.size()<3:continue
				var ids=[can[0].identity,can[1].identity,can[2].identity]
				var active=Form.apply(s,0,ids,Form.GROUP)[0]
				assert(active.people.size()==3 and active.mission!=u.mission)
				counted=true
				break
		owners(s)
		if s.winner>=0:break
	print("Solo distance to goals ",closest," from ",start,". Returns ",combined," result ",s.winner)
	assert(combined==2 and counted and s.winner>=0 and closest.max()<2.)
	# Empty the permanent home without removing its control slot.
	var z=Sim.new()
	z.start()
	var home=z.groups[0][0]
	var ids=home.people.map(func(m):return m.identity)
	assert(Form.apply(z,0,ids,Form.SEPARATE).size()==12)
	for i in 12:
		z.step()
		z.events.clear()
		owners(z)
	assert(home.people.is_empty() and z.groups[0][0]==home)
	assert(Form.apply(z,0,ids,Form.RETURN)==[home] and z.units.size()==8 and home.alive==12)
	owners(z)
	print("Persistent identities, leadership, individual orders, mixed squads and restoration PASS")
	quit()
