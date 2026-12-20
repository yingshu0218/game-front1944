extends SceneTree
const Match=preload("res://src/simulation.gd")

var transported=[false,false]
var recovered=[false,false]
var outcomes={}
var breached=false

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
			elif t==0:assert(u.mission.center==Vector2.ZERO and u.auto and not u.mission.defending)
			else:
				assert(u.auto and u.mission.center==Match.Works.SECTORS[i])
				assert(u.mission.defending and u.mission.entered and u.path.is_empty())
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
			if u.team==1:
				assert(u.mission.defending and u.mission.center==Match.Works.SECTORS[u.lane])
				if u.mission.entered:entries[u.id]=true
				continue
			if u.mission.entered:breached=true
			if u.link.hold:held[u.id]=true
			if u.pos.distance_to(u.last)>.035:participated[u.id]=true
			closest=minf(closest,u.link.gap)
		if i%50==0:history.append([s.troops.duplicate(),s.injuries.duplicate(),s.heads[0][0],s.heads[1][0],s.reflex.counts.duplicate()])
		if s.winner>=0:break
	for u in s.units:relays+=u.relay.handoffs
	assert(s.winner>=0 and s.tick<=2400)
	# Rescues depend on recoverable casualties and the medics surviving
	# the approach. Require both teams to complete them over the series.
	for side in 2:
		if s.rescued[side]>0 and care[side]:recovered[side]=true
		if s.relief.saves[side]>0:transported[side]=true
	outcomes[s.winner]=true
	if s.winner==0:assert(s.owner[0]==0 and s.heads[0][0]>0 and s.score[0]>=Match.HOLD_TIME-.0001)
	else:assert(s.age>=Match.FIGHT_TIME or s.groups[0].slice(0,3).all(func(u):return u.total()==0))
	print("Assault ",participated.size()," held ",held.size()," at ",closest," guards ",entries.size()," handoffs ",relays," medical ",care," transports ",s.relief.saves)
	assert(participated.size()==3 and held.size()==3 and closest>8.)
	assert(entries.size()==3 and s.score.max()>0. and relays>0 and s.reflex.counts[Match.Reflex.DROP]>0)
	print("Seed ",seed_value," ticks ",s.tick," guard sectors ",entries.size()," drags ",s.relief.secured," stretcher deliveries ",s.relief.deliveries," rescued ",s.rescued," handoffs ",relays," winner ",s.winner)
	var cutoff=s.tick
	s.step()
	assert(s.tick==cutoff)
	return history

# A separate command test exercises the actual occupation clock if the
# posted defenders hold in every autonomous opening. Use normal orders,
# without moving actors, granting points, or bypassing combat.
func redeploy():
	var s=Match.new()
	s.start()
	var guards={}
	var entered=false
	for i in 2400:
		s.step()
		for e in s.events:
			if e[0]=="shot" and e[3]==1:guards[s.contact_system.owners[e[9]].id]=true
		s.events.clear()
		if s.tick==60:
			assert(guards.size()==3)
			for lane in 3:
				var u=s.groups[1][lane]
				var rear=Vector2(75.,(lane-1)*23.)
				var assigned=s.set_objective([u],rear,1,false,true)
				assert(assigned==1 and u.mission.defending and not u.mission.entered)
				assert(u.mission.center.x>60.)
		for u in s.groups[0].slice(0,3):
			if u.mission.entered:entered=true
		if s.winner>=0:break
	assert(entered and s.winner==0 and s.owner[0]==0 and s.heads[0][0]>0)
	assert(s.score[0]>=Match.HOLD_TIME-.0001)
	print("Reassigned guard orders. Occupation ",s.score[0]," winner ",s.winner," tick ",s.tick)

func _initialize():
	var initial=run(194407)
	assert(initial==run(194407))
	assert(initial!=run(194408))
	run(194409)
	# Cover multiple approaches. Evacuations depend on the actual sight lines.
	run(194411)
	assert(transported==[true,true] and recovered==[true,true])
	assert(outcomes.has(1))
	if outcomes.has(0):assert(breached)
	else:print("Defenders held in all autonomous samples")
	redeploy()
	print("Village defence roster, independent decisions, repeatability and finish PASS")
	quit()
