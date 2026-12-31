extends SceneTree
## Same wall and team rotated through the four cardinal directions.
const S=preload("res://src/simulation.gd")
const O=Vector2(-40.,-48.)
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
	var u=s.spawn(team,S.Roster.INF,O+axis*24.,0)
	s.groups[team].append(u)
	u.people.resize(6)
	s.refresh_numbers()
	u.mission=S.AreaOrder.new()
	u.mission.center=O+axis*87.
	u.mission.command.forward=axis
	u.mission.command.right=axis.orthogonal()
	u.mission.command.target=u.mission.center
	u.pos=O+axis*24.
	u.dest=u.mission.center
	u.path=PackedVector2Array([u.dest])
	u.facing=axis.angle()
	u.contact=true
	u.alert=450
	for man in u.people:
		man.at=u.pos+axis.orthogonal()*(man.number-2)*3.
		man.prev=man.at
		man.heading=u.facing
		man.slot=Vector2.ZERO
		man.start_at=0
		man.decision.squad=u.id
		man.decision.order=S.Orders.COVER
		man.decision.heard=75
	var m=u.people[4 if team==0 else 2]
	m.at=O
	m.prev=O
	m.motion.y=1.
	m.sense.source=O+axis*(s.Gear.effective_reach(m)+15.)
	m.sense.observed=s.tick
	var size=Vector2(1.06,5.58) if axis.x!=0. else Vector2(5.58,1.06)
	s.walls.add(O+axis*2.,size,.53,[1.15],false)
	for i in range(-1,2):s.grid.set_point_solid(s.cell(O+axis*2.+axis.orthogonal()*i*2.))
	s.spacing.prepare(s)
	s.contact_system.prepare(s)
	u.element.prepare(s,u)
	assert(m.decision.gun and u.element.waiting_since.has(m.identity))
	u.element.waiting_since[m.identity]=63
	return s

func traverse(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[4 if team==0 else 2]
	var e=u.element
	var side=axis.orthogonal()
	assert(not s.walls.clear_leg(s,O,O+axis*6.))
	# A casualty in the first exit. Keep room through the bend and
	# reserve the final landing, even when the formation target moves.
	s.spacing.wounded.append(Vector3(O.x+side.x*2.,O.y+side.y*2.,.92))
	e.reconnect(s,u)
	assert(e.returning==m.identity and e.movers.size()==1)
	var corner=e.route.bend
	var goal=m.spread_goal
	assert(corner.is_finite() and (corner-O).dot(side)< -2.)
	assert((goal-O).dot(axis)>3. and (goal-O).dot(axis)<=6.01)
	assert(s.spacing.goals[team][m.identity]==goal and m.spread_until>s.tick)
	var turn=false
	for t in 54:
		s.tick+=1
		u.pos+=side*(.25 if t%2 else -.25)
		e.prepare(s,u)
		s.follow(u,m,m.number)
		s.Pose.sample(s,u,m,m.number)
		assert(not m.vault and s.valid(m.at) and s.walls.room_for_feet(m.at))
		assert(m.at.distance_to(m.prev)<.7)
		if m.at.distance_to(corner)<.55:turn=true
		if not turn:assert((m.at-O).dot(axis)<1.)
		if m.spread_until<0:break
		assert(e.returning==m.identity and m.spread_goal==goal)
	assert(turn and m.at.distance_to(goal)<.65 and m.spread_until<0)
	print("Gunner passed a low wall and a casualty, one committed landing PASS ",team," ",axis)

func limits(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[4 if team==0 else 2]
	var e=u.element
	m.heading=(-axis).angle()
	e.reconnect(s,u)
	assert(e.returning<0 and m.spread_until<0)
	m.heading=axis.angle()
	s.tick+=5
	s.sight.smoke.append({"at":O+axis*12.,"radius":6.})
	e.reconnect(s,u)
	assert(e.returning<0 and m.spread_until<0)
	s.sight.smoke.clear()
	s.tick+=5
	m.sense.source=O+axis*35.
	e.reconnect(s,u)
	assert(e.returning<0 and m.spread_until<0)
	s.tick+=5
	m.sense.source=O+axis*(s.Gear.effective_reach(m)+15.)
	e.reconnect(s,u)
	assert(e.returning==m.identity)
	m.pressure.pinned=true
	assert(not u.spread.moving(s,u,m))
	m.pressure.pinned=false
	s.tick+=1
	e.prepare(s,u)
	assert(e.returning<0 and s.stand_by(u,team) and not e.active)
	e.reconnect(s,u)
	assert(m.spread_until<0)
	print("No visible friend, enemy in range, suppression and new orders PASS")

func blocked(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[4 if team==0 else 2]
	for i in range(-4,5):s.grid.set_point_solid(s.cell(O+axis*2.+axis.orthogonal()*i*2.))
	u.element.reconnect(s,u)
	assert(u.element.returning<0 and m.spread_until<0 and not s.spacing.goals[team].has(m.identity))
	print("No open second leg, no departure PASS")

func precision(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[4 if team==0 else 2]
	var e=u.element
	var side=axis.orthogonal()
	var bend=O+side*3.12
	var goal=O+side*2.96+axis*6.
	m.at=O+side*3.
	m.prev=m.at
	m.motion.y=.0
	m.slot=Vector2(2.,1.)
	m.heading=side.angle()
	assert(not s.walls.clear_leg(s,m.at,goal) and s.walls.clear_leg(s,bend,goal))
	e.reserve(s,m,false,false)
	e.returning=m.identity
	u.spread.rush(s,u,m,goal,0)
	e.route.commit(m,PackedVector2Array([bend]))
	# Stopping within the usual 16 cm tolerance leaves a blocked diagonal.
	for i in 4:
		s.tick+=1
		e.prepare(s,u)
		s.follow(u,m,m.number)
		s.Pose.sample(s,u,m,m.number)
	assert(not e.route.turning(m) and (m.at-O).dot(axis)>.05)
	# After being pushed beyond the corner the shortest clear path wins.
	e.route.bend=bend
	m.at=bend+side*.8
	assert(e.route.waypoint(s,u,m)==goal)
	print("Tight clearance and crowd displacement at the turn PASS")

func priority(team,axis):
	# A blocked candidate must not keep another eligible man waiting.
	for screened in [false,true]:
		var s=fixture(team,axis)
		var u=s.units[0]
		var e=u.element
		var m=u.people[4 if team==0 else 2]
		var first=u.people[0]
		first.at=O+axis.orthogonal()*9.
		first.prev=first.at
		s.spacing.prepare(s)
		e.prepare(s,u)
		e.waiting_since[first.identity]=68
		e.waiting_since[m.identity]=18
		if screened:m.heading=(-axis).angle()
		e.reconnect(s,u)
		assert(e.returning==(first.identity if screened else m.identity))
		assert((m if screened else first).spread_until<0)
	print("Oldest eligible man goes first without blocking the rest PASS")

func between_waves(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var e=u.element
	var m=u.people[4 if team==0 else 2]
	e.reconnect(s,u,true)
	assert(e.returning<0)
	e.waiting_since[m.identity]=s.tick-e.LONG_WAIT-10
	m.sense.observed=s.tick-30
	e.reconnect(s,u,true)
	assert(e.returning<0)
	m.sense.observed=s.tick
	e.reserve(s,u.people[0],true,false)
	e.reserve(s,u.people[1],true,false)
	e.reconnect(s,u,true)
	assert(e.returning<0 and e.movers.size()==e.capacity)
	e.movers.erase(u.people[0].identity)
	e.reconnect(s,u,true)
	assert(e.returning==m.identity and e.movers.size()==e.capacity)
	print("No early departure or extra opening with a full wave PASS")

func _initialize():
	for team in 2:
		for axis in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
			traverse(team,axis)
			limits(team,axis)
			blocked(team,axis)
			precision(team,axis)
			priority(team,axis)
			between_waves(team,axis)
	quit()
