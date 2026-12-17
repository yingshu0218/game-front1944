extends SceneTree
const Match=preload("res://src/simulation.gd")

var transported=[false,false]

# A full match, including the default opener, with no manual interventions.
func run(seed_value:int):
	var s=Match.new()
	s.start(seed_value)
	assert(s.units.size()==8 and s.initial==[38,29] and s.POSTS.size()==1)
	var members={}
	for t in 2:
		assert(s.groups[t].size()==4)
		for i in 4:
			var u=s.groups[t][i]
			assert(u.team==t and u.lane==i)
			assert(u.people.size()==(2 if i==3 else (12 if t==0 else 9)))
			assert(u.kind==(Match.Roster.AID if i==3 else Match.Roster.INF))
			if i==3:assert(u.mission==null)
			else:assert(u.mission.center==Vector2.ZERO and u.auto)
			for m in u.people:
				assert(not members.has(m))
				members[m]=true
	var entries={}
	var participated={}
	var held={}
	var closest=INF
	var care=[false,false]
	var relays=0
	var history=[]
	for i in 2401:
		s.step()
		s.events.clear()
		assert(s.units.size()==8)
		for t in 2:
			assert(s.troops[t]+s.injuries[t]+s.fallen[t]==s.initial[t])
			assert(s.groups[t][3].mission==null)
		for job in s.relief.jobs:
			assert(job.host.team==job.squad.team)
			if job.squad.kind==Match.Roster.AID:care[job.squad.team]=true
			if job.phase in [Match.Relief.GRIP,Match.Relief.PULL,Match.Relief.SET_DOWN]:
				assert(job.patient.dragged and not job.patient.treated and not job.patient.attended)
				assert(job.crew.size()==1 and job.crew[0].hand==3 and job.patient.at==job.center)
		for u in s.units:
			if not u.mission:continue
			if u.mission.entered:entries[u.id]=true
			if u.link.hold:held[u.id]=true
			if u.pos.distance_to(u.last)>.035:participated[u.id]=true
			closest=minf(closest,u.link.gap)
		if i%50==0:history.append([s.troops.duplicate(),s.injuries.duplicate(),s.heads[0][0],s.heads[1][0],s.reflex.counts.duplicate()])
		if s.winner>=0:break
	for u in s.units:relays+=u.relay.handoffs
	assert(s.winner>=0 and s.tick<=2400)
	# A nearby patient may be treated on the spot. Require actual
	# recoveries on both sides every time, plus successful transport
	# by each side across the different initial conditions.
	assert(care==[true,true] and s.rescued.min()>0)
	for side in 2:
		if s.relief.saves[side]>0:transported[side]=true
	# Supporting groups may finish the entire match outside the area.
	# Check every squad's participation and the actual control result.
	assert(participated.size()==6 and held.size()==6 and closest>8.)
	assert(entries.size()>=2 and s.score.max()>0. and relays>0 and s.reflex.counts[Match.Reflex.DROP]>0)
	print("Seed ",seed_value," ticks ",s.tick," squads entered ",entries.size()," drags ",s.relief.secured," stretcher deliveries ",s.relief.deliveries," rescued ",s.rescued," handoffs ",relays," winner ",s.winner)
	var cutoff=s.tick
	s.step()
	assert(s.tick==cutoff)
	return history

func _initialize():
	var initial=run(194407)
	assert(initial==run(194407))
	assert(initial!=run(194408))
	run(194409)
	assert(transported==[true,true])
	print("Encounter roster, independent decisions, repeatability and finish PASS")
	quit()
