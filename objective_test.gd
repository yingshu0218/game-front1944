extends SceneTree
const Sim=preload("res://src/simulation.gd")

# Issue a single order during a standard match. Every member still uses
# the normal visibility, movement, cover, action and recovery systems.
func match_run(mode:int,n:int,side:int,seed0:int,point:int):
	var s=Sim.new()
	s.start(mode,n,side,seed0)
	var batch=[]
	for u in s.units:
		if u.team==side and u.kind==Sim.Roster.INF and u.lane==point and batch.size()<3:batch.append(u)
	assert(s.set_objective(batch,Sim.POSTS[point])==3)
	var task=batch[0].mission
	assert(s.set_objective(batch,Sim.POSTS[point])==3 and batch[0].mission==task)
	s.editing=false
	var arrived={}
	var defended={}
	var engaged={}
	var used_cover={}
	var phases={}
	var interrupted={}
	var resumed={}
	var transfers=0
	for frame in 900:
		s.step()
		s.events.clear()
		for u in batch:
			var order=u.mission
			assert(order!=null and order.post==point and u.auto and not u.waiting)
			assert(order.center==Sim.POSTS[point] and u.assigned==point)
			if u.alive<=0:continue
			phases[order.stage]=true
			if u.retreat>0.:interrupted[u]=true
			elif interrupted.has(u) and u.order.begins_with("攻占"):resumed[u]=true
			if order.entered:arrived[u]=true
			if order.secured:
				assert(s.owner[point]==side and order.present>0)
				defended[u]=true
			for m in u.people:
				if m.fired==s.tick:engaged[m]=true
				if m.settled:used_cover[m]=true
		if defended.size()>=2 and frame>665 and used_cover.size()>0:break
	for u in batch:transfers+=u.relay.handoffs
	print("Mode ",mode," post ",point," arrived ",arrived.size()," defended ",defended.size()," actions by ",engaged.size()," cover ",used_cover.size()," handoffs ",transfers," resumed ",resumed.size()," ",phases.keys())
	assert(arrived.size()>=2 and not defended.is_empty())
	assert(engaged.size()>3 and transfers>1 and not used_cover.is_empty())

func local_area():
	var s=Sim.new()
	s.start(Sim.LAB,300,0,172)
	var u=s.units[0]
	var other=s.units.filter(func(b):return b.team==1 and b.kind==0)[0]
	var aid=s.units.filter(func(b):return b.team==0 and b.kind==Sim.Roster.AID)[0]
	var location=Vector2(-97.,-87.)
	assert(s.set_objective([u,aid,other],location)==1)
	assert(not other.mission and not aid.mission)
	var task=u.mission
	assert(not s.set_objective([u],Vector2.INF) and task==u.mission)
	assert(task.post==-1 and u.path.is_empty() and not task.secured)
	s.editing=false
	var first=-1
	for t in 370:
		s.step()
		s.events.clear()
		if first<0 and task.entered:first=s.tick
		if task.secured:
			assert(first>0 and s.tick-first>=Sim.AreaOrder.LOCAL_STEPS-1)
			break
	assert(task.secured and task.present>=2)
	# A returning opponent contests local control, with no extra score.
	var score=s.score.duplicate()
	other.pos=location
	other.people[0].at=location
	task.observe(s,u)
	assert(task.opposed and not task.secured and task.local_steps==0)
	other.people[0].at=Vector2(60.,0.)
	for j in Sim.AreaOrder.LOCAL_STEPS:task.observe(s,u)
	assert(task.secured and score==s.score)
	for m in u.people:m.at=Vector2(-63.,-87.)
	task.observe(s,u)
	assert(not task.entered and not task.secured and task.present==0)
	s.set_objective([u],Sim.POSTS[0])
	assert(u.mission!=task and u.mission.post==0)
	s.coordinate()
	assert(u.assigned==0 and s.planned[0][0]>0)
	u.retreat=.2
	u.order="重整"
	u.path.clear()
	for i in 14:s.step()
	assert(u.mission.post==0 and not u.path.is_empty() and u.order.begins_with("攻占"))
	for key in ["hold","auto","dig","back"]:
		s.set_objective([u],Sim.POSTS[1])
		s.command([u],key)
		assert(not u.mission and not u.relay.active)
	s.set_objective([u],Sim.POSTS[2])
	s.move([u],location)
	assert(not u.mission and not u.auto and u.order=="前往")
	print("Orders persist across interruptions. Local presence, contest, recovery, cancellation PASS")

func _initialize():
	local_area()
	match_run(Sim.FIELD,500,0,194407,1)
	match_run(Sim.BASE,300,1,432,2)
	match_run(Sim.LAB,400,0,442,0)
	print("Autonomous objectives PASS")
	quit()
