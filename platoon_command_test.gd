extends SceneTree
const S=preload("res://src/simulation.gd")
const Command=preload("res://src/platoon_command.gd")

func place(s,m,p:Vector2):
	var b=s.behavior
	for i in b.pits:
		var r=b.pits[i]
		if Vector2(r.x,r.y)!=p or b.taken.has(i) or b.corner.reserved.has(i):continue
		m.at=b.spots[i]
		m.prev=m.at
		b.occupy(m,i,m.at)
		m.settled=true
		return
	assert(false,"No usable crater at "+str(p))

func assignment():
	for map in [S.VILLAGE,S.RIDGE]:
		var s=S.new(map)
		s.start()
		for i in 3:
			var u=s.groups[0][i]
			var mg=i==(1 if map==S.RIDGE else 2)
			var m=u.people[4]
			assert(m.kit==(S.Roster.US_SUPPORT if mg else S.Roster.AUTO))
			assert(m.ammo==(100 if mg else 20))
			assert(m.duty==("机枪手" if mg else "自动步枪手"))
			assert(Command.valid(s,u))
			assert(u.mission.command.guard==mg)
			assert(not Command.valid(s,s.groups[1][i]))
	print("Both maps assign support from active weapons PASS")

func covering():
	var s=S.new(S.RIDGE)
	s.start()
	var peers=s.groups[0].slice(0,3)
	var u=peers[1]
	var cmd=u.mission.command
	var m=u.people[4]
	place(s,m,Vector2(-76,-11))
	m.aim_at=m.at+Vector2(55,-13)
	m.fired=40
	m.observed_at=40
	s.tick=42
	S.Coordination.survey(s)
	Command.coordinate(s,peers)
	assert(cmd.anchor(s,u) and cmd.can_suppress(s,u,m,m.at,123))
	var buddy=peers[2].people[1]
	var at=buddy.at
	buddy.at=m.at.lerp(m.aim_at,.6)
	assert(not cmd.can_suppress(s,u,m,m.at,123))
	m.mark=123
	m.sequence_left=2
	assert(cmd.can_suppress(s,u,m,m.at,123) and not Command.clear_lane(s,u,m,m.at))
	# The muzzle ray is clear over a low profile, blocked at chest level.
	assert(not Command.clear_lane(s,u,m,m.at,.65))
	assert(Command.clear_lane(s,u,m,m.at,5.))
	m.mark=-1
	m.sequence_left=0
	buddy.at=at
	assert(Command.clear_lane(s,u,m,m.at))
	m.refill_left=21
	assert(not cmd.can_suppress(s,u,m,m.at,123))
	s.tick=74
	Command.coordinate(s,peers)
	assert(cmd.anchor(s,u))
	m.refill_left=0
	assert(not cmd.can_suppress(s,u,m,m.at,123))
	m.observed_at=s.tick
	assert(cmd.can_suppress(s,u,m,m.at,123))
	m.ammo=0
	assert(not cmd.can_suppress(s,u,m,m.at,123))
	s.tick=112
	Command.coordinate(s,peers)
	assert(not cmd.anchor(s,u))
	print("Real sightings, reload, lost support and crossing friendly PASS")

func reports(wing:int):
	var s=S.new(S.RIDGE)
	s.start()
	var peers=s.groups[0].slice(0,3)
	var u=peers[1]
	var v=peers[1+wing]
	var other=peers[1-wing]
	var cmd=u.mission.command
	s.tick=37
	v.pos=v.mission.center
	S.Coordination.survey(s)
	Command.coordinate(s,peers)
	assert(cmd.signal_at==-1 and not cmd.follow)
	var a=v.people[2]
	var b=v.people[3]
	place(s,a,Vector2(16,-26) if wing<0 else Vector2(17,26))
	b.at=a.at+Vector2(1.5,1.)
	b.wounded=1.
	assert(not Command.foothold(s,v))
	b.wounded=0.
	assert(Command.foothold(s,v)==wing)
	S.Coordination.survey(s)
	Command.coordinate(s,peers)
	assert(cmd.signal_at==s.tick and cmd.report_id==v.id and cmd.opening==wing)
	assert(cmd.follow==wing and cmd.trailhead.y*wing>10. and u.path[-1]==u.dest)
	assert(other.mission.command.opening==wing and not other.mission.command.follow)
	var route=u.path.duplicate()
	var changes=u.mission.reroutes
	s.tick+=1
	Command.coordinate(s,peers)
	assert(route==u.path and u.mission.reroutes==changes)
	b.wounded=1.
	a.wounded=1.
	s.tick+=Command.REPORT_LIFE+1
	Command.coordinate(s,peers)
	assert(cmd.opening==0 and cmd.report_id==-1)
	b.wounded=0.
	b.at=v.mission.center
	assert(Command.foothold(s,v)==wing)
	assert(s.set_objective([u],Vector2(-64.,-16.),0,true)==1)
	assert(not Command.valid(s,u) and not u.mission.command.follow)
	assert(s.set_objective([u],Vector2(-61.,-10.),0,false,true)==1)
	assert(not Command.valid(s,u) and not u.mission.command.opening)
	print("Report, covered approach, deduplication, withdrawal and new orders ",wing," PASS")

func _initialize():
	assignment()
	covering()
	reports(-1)
	reports(1)
	quit()
