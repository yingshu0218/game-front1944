extends SceneTree
const Sim=preload("res://src/simulation.gd")
const Relief=Sim.Relief
const Evac=Relief.Evac
const CORNER=preload("res://src/cover_corner.gd")
const START=Vector2(0,-96)
const FIRE=Vector2(22,-96)

# Work in an empty strip of the existing map. The wall is beside the
# casualty at first. Dragging around its end puts it across the incoming ray.
func incident(team:int,wall:bool=true):
	var s=Sim.new()
	s.tick=80
	var host=s.spawn(team,Sim.Roster.INF,START,0)
	var unit=s.spawn(team,Sim.Roster.AID,START+Vector2(-2,1),3)
	for u in [host,unit]:
		s.groups[team].append(u)
		for i in u.people.size():u.people[i].lost=i>0
	var p=host.people[0]
	p.at=START
	p.prev=p.at
	p.wounded=16.
	p.down=1.
	p.hp=0.
	p.hit_tick=s.tick
	p.notice_origin=FIRE
	p.notice_until=s.tick+12
	var m=unit.people[0]
	m.at=START+Vector2(-2,1)
	m.prev=m.at
	if wall:s.grenades.add(Rect2(1.,-94.,.55,9.),1.28,Sim.Grenades.STONE)
	s.refresh_numbers()
	s.contact_system.prepare(s)
	return [s,unit,host,p,m]

func advance(s,j):
	s.tick+=1
	var m=j.crew[0]
	var p=j.patient
	p.treated=false
	p.attended=false
	s.relief.update(s,j)
	s.follow(j.squad,m,m.number)
	s.follow(j.host,p,p.number)
	Sim.Pose.sample(s,j.squad,m,m.number)
	Sim.Pose.sample(s,j.host,p,p.number)
	s.recover(j.host)
	s.relief.finish(s)
	s.events.clear()

func exposed(team):
	var f=incident(team)
	var s=f[0]
	var p=f[3]
	var m=f[4]
	assert(Evac.protection(s,p.at,FIRE)==Evac.FREE)
	assert(s.relief.pick(s,f[1],f[2],p))
	var j=s.relief.jobs[0]
	assert(j.drag and j.drag.shield==Evac.SOLID and not j.bed)
	var dest=j.destination
	assert(not Evac.clear(s,dest,FIRE))
	var phases=[]
	var lifted=false
	for i in 145:
		var old=p.at
		var prev=m.at
		advance(s,j)
		if phases.is_empty() or j.phase!=phases[-1]:phases.append(j.phase)
		if p.dragged:
			assert(m.hand==3 and not p.attended and not p.treated)
			assert(p.hp==0. and not p.on_bed and p.at.distance_to(old)<=.187)
			assert(m.at.distance_to(prev)<.24 and Evac.clear(s,p.at,m.at))
			assert(absf(m.at.distance_to(p.at)-Evac.GAP)<.36)
			if p.carry_pose.z>.9 and m.carry_pose.x>.95:lifted=true
		if p.hp>0.:
			assert(lifted and j.phase==Relief.TEND and not p.dragged and p.at.is_equal_approx(dest))
		if p.wounded<=0.:break
	assert(phases==[Relief.MEET,Relief.GRIP,Relief.PULL,Relief.SET_DOWN,Relief.TEND])
	assert(s.relief.saves[team]==1 and s.relief.secured[team]==1 and not p.lost)
	assert(p.job==0 and m.job==0 and m.hand==0 and s.relief.jobs.is_empty())

func arriving_during_fall():
	var f=incident(0)
	var s=f[0]
	var p=f[3]
	var m=f[4]
	p.fall_start=s.tick-11
	p.fall_ticks=15
	p.down=11./15.
	assert(s.relief.pick(s,f[1],f[2],p))
	var j=s.relief.jobs[0]
	assert(j.drag)
	m.at=m.job_spot
	m.prev=m.at
	var face=p.heading
	for i in 4:
		advance(s,j)
		assert(j.phase==Relief.MEET and p.at==START and p.heading==face)
		assert(not p.dragged and not p.attended and not p.treated and p.hp==0.)
	assert(p.down==1. and j.prepared==2 and m.work_pose>.9)
	advance(s,j)
	assert(j.phase==Relief.GRIP and p.dragged and j.lift==0.)
	for i in 7:advance(s,j)
	assert(j.phase==Relief.PULL and p.at==START and p.hp==0.)

func protected_patient():
	var f=incident(0,false)
	var s=f[0]
	var p=f[3]
	var m=f[4]
	s.grenades.add(Rect2(1.,-100.,.55,8.),1.28,Sim.Grenades.STONE)
	assert(s.relief.pick(s,f[1],f[2],p))
	var j=s.relief.jobs[0]
	assert(not j.drag and not j.bed)
	for i in 15:advance(s,j)
	assert(p.treated and p.hp>0. and p.at==START and s.relief.pulls==[0,0])
	assert(CORNER.screened(s,m,FIRE) and not CORNER.screened(s,m,START+Vector2(0,8)))
	# Even when less than an arm's length away, a solid intervening
	# object breaks contact and pauses the treatment.
	var previous=p.hp
	var middle=m.at.lerp(p.at,.5)
	s.grenades.add(Rect2(middle-Vector2.ONE*.11,Vector2.ONE*.22),1.25,Sim.Grenades.STONE)
	advance(s,j)
	assert(not p.treated and p.hp==previous and j.phase==Relief.MEET)

func interrupted():
	# Keep a real screened destination for the interruption. An open
	# endpoint farther from the shooter is no longer a valid evacuation.
	var f=incident(1)
	var s=f[0]
	var p=f[3]
	var m=f[4]
	var unit=f[1]
	assert(s.relief.pick(s,unit,f[2],p))
	var j=s.relief.jobs[0]
	assert(j.drag and j.drag.shield==Evac.SOLID and j.destination.distance_to(FIRE)>START.distance_to(FIRE))
	assert(j.drag.behind(j.destination) and Evac.sheltered(s,j.destination,FIRE))
	for i in 50:
		advance(s,j)
		if p.at.distance_to(START)>.85:break
	var left=p.at
	assert(p.dragged and left.distance_to(START)>.85 and left!=j.destination)
	m.wounded=16.
	m.hp=0.
	s.relief.update(s,j)
	assert(s.relief.jobs.is_empty() and not p.dragged and not p.job and not m.job)
	assert(p.hp==0. and p.at==left and s.relief.secured==[0,0])
	unit.people[1].lost=false
	unit.people[1].at=left+Vector2(-2,1)
	s.refresh_numbers()
	assert(s.relief.pick(s,unit,f[2],p))
	assert(s.relief.jobs[0].center==left and s.relief.jobs[0].crew==[unit.people[1]])

func handover():
	var f=incident(0)
	var s=f[0]
	var host=f[2]
	var p=f[3]
	var friend=host.people[1]
	friend.lost=false
	friend.at=p.at+Vector2(-2,-1)
	s.refresh_numbers()
	assert(s.relief.pick(s,host,host,p))
	assert(friend.job==p.job and not p.assigned_medic)
	s.tick+=posmod(f[1].id-s.tick,4)
	s.relief.assign(s,f[1])
	assert(friend.job==0 and p.assigned_medic and p.job==f[4].job)
	assert(host.medwork==0 and s.relief.jobs.size()==1 and s.relief.jobs[0].drag)
	assert(s.relief.handovers==[1,0])

func volunteer(team,mode):
	var f=incident(team,mode!="open")
	var s=f[0]
	var med=f[1]
	var u=f[2]
	var p=f[3]
	var helper=u.people[1]
	s.attacker=team
	p.wounded=14.
	helper.lost=false
	helper.at=START+Vector2(-2,-1)
	helper.prev=helper.at
	helper.heading=.0
	u.path=PackedVector2Array([START+Vector2.RIGHT*26.])
	u.contact=true
	u.dest=u.path[-1]
	u.auto=true
	s.refresh_numbers()
	s.contact_system.prepare(s)
	match mode:
		"smoke":
			helper.at=START+Vector2(-6,-1)
			helper.prev=helper.at
			s.sight.smoke.append({"at":p.at.lerp(helper.at,.5),"radius":1.8})
		"wall":s.grenades.add(Rect2(-1.3,-97.5,.45,2.),2.,Sim.Grenades.STONE)
		"under fire":helper.notice_until=s.tick+3
		"guard":helper.mind.exchange.taking_over=42
		"moving":u.element.movers[helper.identity]=s.tick+3
		"no order":u.auto=false
		"far":helper.at-=Vector2.RIGHT*13.
		"burst":helper.fired=s.tick-1
	s.relief.assign(s,u)
	if mode not in ["drag","injury","pin"]:
		assert(not p.job and not helper.job and not u.medwork and not u.buddy_job,mode)
		print("Decline unsafe rescue ",mode," PASS ",team)
		return
	assert(s.relief.jobs.size()==1 and u.buddy_job and not u.medwork)
	var j=s.relief.jobs[0]
	assert(j.buddy and j.drag and j.drag.length<=Relief.Buddy.MAX_HAUL and j.crew==[helper])
	assert(j.phase==Relief.MEET and p.job==helper.job and not p.assigned_medic)
	var phases=[]
	var checked=false
	for i in 160:
		if mode=="pin":helper.pressure.pinned=true
		if j.phase==Relief.PULL and j.drag.walked>.3:
			if mode=="injury":helper.wounded=12.
			if not checked and mode=="drag" and s.tick%4==med.id%4:
				s.relief.assign(s,med)
				assert(s.relief.jobs.size()==1 and p.job==j.id and p.dragged)
				checked=true
		var at=p.at
		if phases.is_empty() or phases[-1]!=j.phase:phases.append(j.phase)
		advance(s,j)
		if not helper.job:
			assert(mode in ["pin","injury"] and not p.dragged and not p.job and not u.buddy_job and not p.treated)
			print("Rescuer interrupted ",mode," PASS ",team)
			return
		assert(u.path.size()==1 and not u.medwork and u.buddy_job==j.id)
		assert(p.at.distance_to(at)<=.187 and not p.treated and not p.assigned_medic)
		if p.attended:break
	assert(checked and j.delivered and j.phase==Relief.TEND and not p.dragged and p.attended)
	assert(phases==[Relief.MEET,Relief.GRIP,Relief.PULL,Relief.SET_DOWN,Relief.TEND])
	assert(p.at.x<START.x and Evac.sheltered(s,p.at,FIRE) and Evac.screened(s,helper.at,FIRE,.82))
	s.tick+=posmod(med.id-s.tick,4)
	f[4].at=p.at+Vector2(0,1.8)
	s.relief.assign(s,med)
	assert(not helper.job and not helper.hand and not u.buddy_job and not u.medwork)
	assert(p.assigned_medic and p.job==f[4].job and s.relief.handovers[team]==1)
	assert(u.path.size()==1 and s.relief.jobs.size()==1 and not s.relief.jobs[0].drag)
	print("Buddy pull, screened pair and medic handoff on an active advance PASS ",team)

func _initialize():
	for team in 2:
		for mode in ["drag","open","wall","smoke","no order","guard","under fire","moving","far","burst","pin","injury"]:volunteer(team,mode)
	for team in 2:exposed(team)
	arriving_during_fall()
	protected_patient()
	interrupted()
	handover()
	print("Rescue route, coupled motion, treatment order, cover, interruption and handover PASS")
	quit()
