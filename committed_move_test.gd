extends SceneTree
# Rotate the entire fixture. No dependency on obstacles in a playable map.
const S=preload("res://src/simulation.gd")
const O=Vector2(-40.,-51.)
class Ground:
	const TITLE="测试"
	const TARGET="区域"
	const SECTIONS=[]
	const ATTACK=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
	func ground(_p):return .0
	func terrain():return {"buildings":[],"turns":{},"trees":[],"shelter":[]}

func fixture(team,axis):
	var s=S.new(912,Ground.new())
	s.rng.seed=46
	s.tick=100
	var u=s.spawn(team,S.Roster.INF,O,0)
	s.groups[team].append(u)
	u.people.resize(6)
	s.refresh_numbers()
	u.mission=S.AreaOrder.new()
	u.mission.center=O+axis*78.
	u.mission.command.forward=axis
	u.mission.command.right=axis.orthogonal()
	u.mission.command.target=u.mission.center
	u.pos=O
	u.dest=u.mission.center
	u.path=PackedVector2Array([u.dest])
	u.facing=axis.angle()
	u.contact=true
	u.alert=450
	for m in u.people:
		m.at=O+axis.orthogonal()*(3.+m.number*2.7)
		m.prev=m.at
		m.heading=u.facing
		m.slot=Vector2.ZERO
		m.start_at=0
		m.decision.squad=u.id
		m.decision.order=S.Orders.COVER
		m.decision.heard=75
	var runner=u.people[5]
	runner.at=O-8.*axis
	runner.prev=runner.at
	runner.rival_pos=u.dest
	runner.rival=400
	s.spacing.prepare(s)
	s.contact_system.prepare(s)
	u.element.prepare(s,u)
	assert(u.element.active and u.element.capacity==2 and not runner.decision.gun)
	return s

func backed_leg(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[5]
	var guard=u.people[4 if team==0 else 2]
	var start=m.at
	m.motion.y=1.
	assert(u.spread.follow_step(s,u,m,O)==start)
	guard.mark=400
	guard.aim_at=u.dest
	guard.lift=1.
	guard.fired=s.tick
	guard.fired_at=u.dest
	guard.refill_left=8
	s.tick+=1
	u.element.prepare(s,u)
	assert(u.spread.follow_step(s,u,m,O)==start)
	guard.refill_left=0
	s.tick+=1
	u.element.prepare(s,u)
	m.hide_until=s.tick+1
	assert(u.spread.follow_step(s,u,m,O)==start and not u.element.movers.has(m.identity))
	s.tick+=1
	u.element.prepare(s,u)
	var end=u.spread.follow_step(s,u,m,O)
	assert((end-start).dot(axis)>3. and end.distance_to(start)<9.)
	assert(m.spread_goal==end and s.spacing.goals[team][m.identity]==end)
	assert(u.element.backed_runs==1 and u.element.guards.has(guard.identity))
	assert(not u.element.depart(s,u,guard,false))
	# A prone runner's first push can be smaller than the normal stride
	# threshold. The next steps must still point at the same landing.
	u.spread.pending_at=s.tick
	u.spread.note_stride(s.tick,m)
	assert(u.spread.starts==0)
	var due=m.spread_until
	for i in 12:
		s.tick+=1
		if i==5:
			s.route(u,u.mission.center+axis.orthogonal()*5.,"攻占 测试",true)
			assert(m.spread_until==due and m.spread_goal==end)
		u.pos=O+axis.orthogonal()*(2. if i%2 else -2.)
		u.element.prepare(s,u)
		assert(u.element.movers.has(m.identity) and u.spread.moving(s,u,m))
		s.follow(u,m,5)
		assert(m.spread_goal==end and u.element.backed_runs==1)
		assert(m.at.distance_to(end)<=m.prev.distance_to(end))
		u.spread.note_stride(s.tick+1,m)
	assert(m.at.distance_to(start)>1. and u.spread.starts==1 and u.spread.pending_at<0)
	m.pressure.pinned=true
	assert(not u.spread.moving(s,u,m))
	assert(s.stand_by(u,team) and not u.element.active and m.spread_until<0)
	print("One committed leg from prone, one covering weapon, real interruption PASS")

func immediate_shelter(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[5]
	var p=m.at+axis*4.
	s.behavior.add(s,p,"矮墙旁",{},-axis,Rect2(p+axis*1.2-Vector2.ONE,Vector2.ONE*2.))
	assert(u.spread.follow_step(s,u,m,O)==p)
	assert(u.element.shelter_runs==1 and u.element.backed_runs==0)
	assert(m.seat>=0 and s.behavior.taken.has(m.seat))
	m.at=p
	m.prev=p
	m.settled=true
	m.spread_until=-1
	s.tick+=1
	u.element.prepare(s,u)
	assert(u.element.keep_cover(s,u,m))
	assert(s.behavior.adjust(s,u,m,O,5)==p and m.settled)
	assert(s.stand_by(u,team) and not u.element.keep_cover(s,u,m))
	print("Reach a vacant post before a supporting shot and keep the landing PASS")

func distant_gun(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[4 if team==0 else 2]
	m.at=O-axis*56.
	m.prev=m.at
	s.spacing.prepare(s)
	var q=u.element.return_point(s,u,m,false)
	assert(q.is_finite() and (q-m.at).dot(axis)>3. and m.at.distance_to(q)<7.)
	# Leave room behind a man standing in our file. The same
	# man off to the side should not shorten a clear step.
	var mate=u.people[0]
	mate.at=m.at+axis*8.
	mate.prev=mate.at
	s.spacing.prepare(s)
	var direct=u.element.return_point(s,u,m,false)
	assert(direct.is_finite() and (direct-m.at).dot(axis)<=5.01)
	mate.at+=axis.orthogonal()*5.
	mate.prev=mate.at
	s.spacing.prepare(s)
	var clear=u.element.return_point(s,u,m,false)
	assert(clear.is_finite() and (clear-m.at).dot(axis)>5.5)
	mate.at=O
	mate.prev=mate.at
	s.spacing.prepare(s)
	m.heading=(-axis).angle()
	assert(not u.element.return_point(s,u,m,false).is_finite())
	m.heading=axis.angle()
	s.sight.add(Rect2(m.at+axis*16.-Vector2.ONE*6.,Vector2.ONE*12.))
	assert(not u.element.return_point(s,u,m,true).is_finite())
	print("Separated gunner follows visible mates only PASS")

func wall_slide(team,axis):
	var s=fixture(team,axis)
	var m=s.units[0].people[5]
	var across=axis.orthogonal()
	var size=Vector2(1.06,5.58) if axis.x!=0. else Vector2(5.58,1.06)
	s.walls.add(O,size,.53,[1.15],false)
	m.at=O-axis*.80
	m.arrival_gap=36.
	for i in 9:
		s.tick+=1
		m.prev=m.at
		m.at+=axis*.23+across*.065
		s.traffic.begin(s)
		s.traffic.admit(s,s.units[0],m)
		# The crowd pushes alternate directions after the intended step.
		m.at+=across*(.16 if i%2 else -.16)
		s.walls.constrain(s,m)
		assert((m.at-m.prev).dot(across)>.07 and (O-m.at).dot(axis)>.79)
		assert(m.prev.distance_to(m.at)<=m.movement.intended_step.length()+.001)
	assert((m.at-O).dot(across)>1.3)
	print("Alternating pressure along a solid wall keeps the chosen side PASS")

func _initialize():
	for team in 2:
		for axis in [Vector2.RIGHT,Vector2.DOWN,Vector2.UP,Vector2.LEFT]:
			distant_gun(team,axis)
			wall_slide(team,axis)
			backed_leg(team,axis)
			immediate_shelter(team,axis)
	quit()
