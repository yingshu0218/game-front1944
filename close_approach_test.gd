extends SceneTree
## Both directions on empty terrain with a local (non-post) objective.
const Sim=preload("res://src/simulation.gd")
const Entry=Sim.Relay.Approach
const O=Vector2(-44.,-48.)
class Ground:
	const TITLE="试验地"
	const TARGET="区域"
	const SECTIONS=[]
	const ATTACK=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
	func ground(_p):return .0
	func terrain():return {"buildings":[],"turns":{},"trees":[],"shelter":[]}

func field(team):
	var d=Vector2.RIGHT if team==0 else Vector2.LEFT
	var s=Sim.new(902,Ground.new())
	s.rng.seed=15
	var u=s.spawn(team,Sim.Roster.INF,O,0)
	u.people.resize(3)
	s.groups[team].append(u)
	for i in 3:
		var m=u.people[i]
		m.at=O+Vector2.DOWN*4.*i
		m.prev=m.at
		m.heading=d.angle()
		m.next_scan=0
	var other=s.spawn(1-team,Sim.Roster.INF,O+d*25.,1)
	other.people.resize(1)
	other.people[0].at=other.pos
	s.groups[1-team].append(other)
	s.refresh_numbers()
	s.contact_system.prepare(s)
	assert(s.set_objective([u],O+d*18.,team)==1)
	assert(u.mission.post<0)
	u.pos=u.mission.center
	u.path.clear()
	u.contact=true
	u.alert=200
	u.last_focus=other.pos
	s.tick=50
	u.mission.observe(s,u)
	s.spacing.prepare(s)
	Sim.Coordination.survey(s)
	u.link.blocked=true
	u.link.hold=true
	u.link.leader=0
	for i in 2:
		var m=u.people[i]
		s.behavior.add(s,m.at,"石墙旁",{},-d,Rect2(m.at+d*1.2-Vector2(.4,2.),Vector2(.8,4.)))
		s.behavior.occupy(m,i,m.at)
		m.settled=true
	s.behavior.corner.index_slots(s.behavior)
	u.people[2].pressure.pinned=true
	return s

func firing(s,u,m):
	m.mark=s.groups[1-u.team][0].people[0].identity
	m.aim_at=u.last_focus
	m.lift=1.
	m.fired=s.tick
	m.fired_at=m.aim_at

func decision(team):
	var s=field(team)
	var u=s.groups[team][0]
	var runner=u.people[0]
	var guard=u.people[1]
	var a=runner.movement.approach
	var b=guard.movement.approach
	var rng=s.rng.state
	firing(s,u,guard)
	u.relay.update(s,u,true)
	assert(u.mission.catch_up and a.choice==Entry.COVER and b.choice==Entry.COVER)
	assert(not u.mission.present and not u.mission.entered)
	u.link.breach=true
	u.link.hold=false
	s.tick+=5
	guard.fired_at+=Vector2.UP*24.
	u.relay.update(s,u,false)
	assert(a.choice==Entry.COVER and runner.settled)
	s.tick+=5
	firing(s,u,guard)
	u.relay.update(s,u,false)
	assert(a.choice==Entry.ENTER and u.mission.contains(a.goal) and runner.settled)
	assert(b.choice==Entry.COVER and guard.settled)
	u.relay.finish(u,s.tick)
	assert(u.relay.finishing and a.choice==Entry.ENTER)
	s.tick=a.ready_at
	guard.refill_left=6
	u.relay.update(s,u,false)
	assert(runner.settled and runner.seat==0 and runner.relay_role!=Sim.Relay.TRAVEL)
	s.tick+=7
	guard.refill_left=0
	firing(s,u,guard)
	u.relay.update(s,u,false)
	assert(a.choice==Entry.ENTER)
	s.tick=a.ready_at
	s.spacing.claim(team,u.people[2].identity,a.goal)
	u.relay.update(s,u,false)
	assert(runner.settled and s.behavior.taken.has(0) and runner.relay_role!=Sim.Relay.TRAVEL)
	s.tick+=7
	s.spacing.prepare(s)
	firing(s,u,guard)
	u.relay.update(s,u,false)
	assert(a.choice==Entry.ENTER)
	s.tick=a.ready_at
	u.relay.update(s,u,false)
	assert(runner.relay_role==Sim.Relay.TRAVEL and runner.seat<0 and not runner.settled)
	assert(guard.relay_role==Sim.Relay.SUPPORT and guard.settled)
	assert(s.rng.state==rng)
	assert(s.stand_by(u,team))
	assert(runner.relay_role==Sim.Relay.FREE and a.choice==Entry.FREE and not u.relay.finishing)
	print("Authority, fire sector, late reload, occupied landing, release and cancel ",team," PASS")

func check_angle(team):
	var s=field(team)
	var u=s.groups[team][0]
	var m=u.people[0]
	var d=O.direction_to(u.mission.center)
	var q=O+Vector2.UP*4.
	s.behavior.add(s,q,"石墙旁",{},-d,Rect2(q+d*1.2-Vector2(.4,2.),Vector2(.8,4.)))
	s.behavior.corner.index_slots(s.behavior)
	s.sight.add(Rect2(O+d*4.-Vector2(1,1),Vector2(2,2)))
	m.rival_pos=Vector2.INF
	m.rival=-1
	u.relay.update(s,u,true)
	assert(m.movement.approach.choice==Entry.SHIFT and m.seat==2 and m.relay_point==q)
	assert(s.sight.clear(q,u.link.other) and s.behavior.faces(m,u.link.other))
	assert(s.set_objective([u],O,team,true)==1)
	assert(m.movement.approach.choice==Entry.FREE and not Entry.applies(s,u))
	assert(s.set_objective([u],O,team,false,true)==1 and not Entry.applies(s,u))
	print("Protected firing angle, manual destination and defence ",team," PASS")

func crossfire(team):
	var s=field(team)
	var u=s.groups[team][0]
	var d=O.direction_to(u.mission.center)
	var m=u.people[0]
	var b=s.behavior
	# A short screen on the near lane and a longer wall beyond it.
	var near=O+2.5*d
	var far=O+4.5*d
	for row in [[near,.45],[far,3.]]:
		var half=row[1]
		b.add(s,row[0],"石墙旁",{},-d,Rect2(row[0]+d*1.2-Vector2(.3,half),Vector2(.6,half*2.)))
	b.corner.index_slots(b)
	var primary=O+d*40.
	var side=O+d*40.+Vector2.UP*33.
	m.rival_pos=primary
	u.link.other=primary
	u.link.breach=true
	u.mission.catch_up=false
	u.pos=O
	u.last_shot=-100
	m.notice_until=s.tick+12
	m.notice_origin=primary
	assert(b.preview(s,u,m,far,false,true)==near)
	m.rival_pos=side
	assert(b.screens(2,near,primary) and not b.screens(2,near,side) and b.screens(3,far,side))
	assert(b.preview(s,u,m,far,false,true)==far)
	b.taken[3]=true
	assert(b.preview(s,u,m,far,false,true)==near)
	print("Crossfire, second screen and sole refuge ",team," PASS")

func turn(team):
	var s=field(team)
	var u=s.groups[team][0]
	var m=u.people[0]
	var d=O.direction_to(u.mission.center)
	var q=O+18.*d
	var building=Rect2(O+d*6.-Vector2(3.,9.),Vector2(6.,18.))
	s._mark(building,true)
	s.sight.add(building)
	var bend=m.movement.next_leg(s,m,q)
	assert(s.valid(bend) and s.sight.clear(m.at,bend) and absf(bend.y-m.at.y)>4.)
	assert(not s.sight.clear(m.at,q))
	m.detour=s.grid.get_point_path(s.cell(m.at),s.cell(q))
	var original=m.detour.duplicate()
	assert(m.movement.next_leg(s,m,q)==bend and m.detour==original)
	print("Visible bend and unchanged personal route ",team," PASS")

func quiet(team):
	var s=field(team)
	var u=s.groups[team][0]
	var foe=s.groups[1-team][0]
	foe.people[0].lost=true
	s.refresh_numbers()
	u.contact=false
	u.alert=-1
	u.link.hold=false
	u.link.blocked=false
	u.last_focus=Vector2.INF
	Sim.Coordination.survey(s)
	s.spacing.prepare(s)
	u.relay.update(s,u,false)
	var waiting=u.people.filter(func(m):return m.movement.approach.choice==Entry.ENTER)
	assert(waiting.size()==1)
	var m=waiting[0]
	var step=m.movement.approach
	s.tick=step.ready_at
	u.relay.finish(u,s.tick)
	u.relay.update(s,u,false)
	assert(m.relay_role==Sim.Relay.TRAVEL and u.mission.contains(m.relay_point))
	assert(not u.mission.entered and not u.mission.present)
	assert(s.set_objective([u],O,team,false,true)==1)
	assert(m.relay_role==Sim.Relay.FREE and step.choice==Entry.FREE)
	print("Quiet gap, first volunteer and defence override ",team," PASS")

func _initialize():
	for team in 2:
		decision(team)
		check_angle(team)
		crossfire(team)
		turn(team)
		quiet(team)
	quit()
