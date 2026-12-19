extends SceneTree
const Sim=preload("res://src/simulation.gd")

func _initialize():
	var s=Sim.new()
	s.start(194407)
	for side in 2:
		var line=s.groups[side]
		var point=Vector2(33. if side==0 else -33.,-25.)
		var prior=line[1].mission
		assert(s.set_objective([line[3]],point,side)==0)
		assert(s.set_objective([line[0]],point,1-side)==0)
		assert(s.set_objective([line[0]],Vector2.INF,side)==0)
		assert(s.set_objective([line[0]],point,side)==1)
		assert(line[0].mission.center==point and line[0].mission.post==-1)
		assert(s.set_objective([line[0]],Vector2.ZERO,side)==1)
		assert(line[0].mission.post==0 and line[1].mission==prior)
		assert(line[3].mission==null)
	# Only healthy infantry in the square count. A team left with
	# its care group and no recoverable infantry cannot hold the flag.
	assert(s.heads==[[0],[9]] and s.owner==[1])
	for m in s.groups[1][1].people:m.at=Vector2(32,-90)
	for t in 2:
		for m in s.groups[t][3].people:m.at=Vector2.ZERO
	s.contact_system.prepare(s)
	s.capture()
	assert(s.heads==[[0],[0]] and s.owner[0]==1)
	var one=s.groups[0][0].people[0]
	one.at=Vector2.ZERO
	s.contact_system.prepare(s)
	s.capture()
	assert(s.heads==[[1],[0]])
	one.wounded=8.
	s.capture()
	assert(s.heads[0][0]==0)
	for i in 3:
		for m in s.groups[0][i].people:m.lost=m!=one
	s.refresh_numbers()
	s.finish_if_ready()
	assert(s.winner==-1)
	one.lost=true
	s.refresh_numbers()
	s.finish_if_ready()
	assert(s.winner==1 and s.troops[0]==2)
	var timed=Sim.new()
	timed.start(194407)
	timed.age=timed.FIGHT_TIME
	timed.finish_if_ready()
	assert(timed.winner==1 and timed.score[0]==0.)
	var attack=Sim.new()
	attack.start()
	for u in attack.groups[1]:
		if u.kind==Sim.Roster.INF:
			for m in u.people:m.lost=true
	attack.refresh_numbers()
	attack.finish_if_ready()
	assert(attack.winner==-1)
	var team=attack.groups[0][1]
	team.pos=Vector2.ZERO
	for m in team.people:m.at=m.slot
	attack.contact_system.prepare(attack)
	for i in 175:attack.capture()
	attack.finish_if_ready()
	assert(attack.owner==[0] and attack.score[0]>0. and attack.winner==-1)
	for m in team.people:m.at=Vector2(50,-64)
	attack.capture()
	assert(attack.score[0]==0.)
	for m in team.people:m.at=m.slot
	for i in 200:attack.capture()
	attack.finish_if_ready()
	assert(attack.winner==0 and attack.score[0]>=19.99)
	print("One objective, independent reassignment, aid and win conditions PASS")
	quit()
