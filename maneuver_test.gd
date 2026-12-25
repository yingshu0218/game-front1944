extends SceneTree
## Isolated unit regressions. Neither map's assets or start positions are used.
const S=preload("res://src/simulation.gd")
const B=preload("res://src/behavior.gd")
const O=Vector2(-40.,-82.)

class Ground:
	const TITLE="测试"
	const TARGET="区域"
	const SECTIONS=[]
	const ATTACK=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
	func ground(_p):return .0
	func terrain():return {"buildings":[],"turns":{},"trees":[],"shelter":[]}

func fixture(team,axis):
	var s=S.new(912,Ground.new())
	s.rng.seed=13
	s.tick=100
	s.behavior=B.new()
	var u=s.spawn(team,0,O,1)
	u.people.resize(2)
	s.refresh_numbers()
	u.mission=S.AreaOrder.new()
	u.mission.center=O+axis*58.
	u.mission.command.forward=axis
	u.mission.command.right=axis.orthogonal()
	u.mission.command.target=u.mission.center
	u.mission.wing=1
	u.pos=O
	u.dest=u.mission.center
	u.path=PackedVector2Array([O+axis.orthogonal()*12.,u.dest])
	u.contact=true
	u.last_focus=O+axis*60.
	u.alert=400
	u.look=axis.angle()
	for member in u.people:
		member.at=O
		member.prev=O
		member.slot=Vector2.ZERO
		member.stamina=1.
	s.spacing.prepare(s)
	return s

func turn(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[0]
	var b=s.behavior
	var ahead=O+axis*14.-axis.orthogonal()*10.
	var flank=O+axis*5.
	var cap=Rect2(ahead+axis*1.2-Vector2.ONE,Vector2.ONE*2.)
	b.add(s,ahead,"矮墙旁",{},-axis,cap)
	m.at=ahead
	m.prev=ahead
	b.occupy(m,0,ahead)
	m.settled=true
	assert(not s.Assault.corridor(u,ahead) and b.faces(m,u.last_focus))
	for t in 24:
		s.tick+=1
		u.link.hold=t<2
		assert(b.adjust(s,u,m,flank,0)==ahead and m.seat==0 and m.settled)
	# A moving squad marker can turn away from an already reserved post.
	m.at=ahead-axis*4.
	m.prev=m.at
	m.seat_until=s.tick+36
	m.best_gap=INF
	m.settled=false
	assert(b.adjust(s,u,m,flank,0)==ahead and m.seat==0)
	b.release(m)
	m.recheck=s.tick+3
	assert(b.adjust(s,u,m,flank,0)==m.at)
	u.mission.set_point(s,u,flank)
	assert(not m.movement.ahead_of_line(s,u,m))
	assert(b.adjust(s,u,m,flank,0)==flank)
	print("Turn preserves a forward post and a live reservation, explicit order wins PASS")

func contact_change(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[0]
	var b=s.behavior
	var old=O+axis*14.
	var offset=O+axis*8.
	m.at=offset
	m.prev=offset
	# A second firing direction leaves the original shelter exposed.
	b.add(s,old,"矮墙旁",{},-axis,Rect2(old+axis*1.2-Vector2.ONE,Vector2.ONE*2.))
	b.occupy(m,0,old)
	m.relay_role=S.Relay.TRAVEL
	m.relay_point=old
	m.seat_until=s.tick+42
	m.stalled=s.tick+20
	m.rival_pos=old+axis.orthogonal()*38.
	assert(not b.faces(m,m.rival_pos))
	b.reconsider(s,u)
	assert(m.seat==0)
	for t in 9:
		s.tick+=1
		b.reconsider(s,u)
	assert(m.seat<0 and m.relay_point==m.at and not b.taken.has(0))
	# The new target is near the former one but the old first bend
	# would send the runner back through the line on unobstructed ground.
	m.detour=PackedVector2Array([offset-axis*2.,offset-axis*4.])
	var next=offset+axis*2.
	assert(u.mission.waypoint(s,m,next)==next and m.detour.is_empty())
	print("Lost screen never recalls a runner into the open or down an obsolete path PASS")

func route_memory(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[0]
	var b=s.behavior
	# A temporary detour or a genuine change of direction is allowed.
	for direction in [axis,axis.orthogonal(),axis]:
		for i in 6:
			m.prev=m.at
			m.at+=direction*.32
			s.tick+=1
			assert(not b.recover_route(s,u,m))
	var base=m.at
	# A collision alternately undoes every proposed step on a long leg.
	var old=base+axis*10.
	var fresh=base+axis*3.+axis.orthogonal()*4.
	for p in [old,fresh]:
		b.add(s,p,"矮墙旁",{},-axis,Rect2(p+axis*1.2-Vector2.ONE,Vector2.ONE*2.))
	b.occupy(m,0,old)
	m.relay_role=S.Relay.TRAVEL
	m.relay_point=old
	m.detour=PackedVector2Array([base+axis*2.,old])
	for sign0 in [1.,-1.,1.]:
		m.prev=m.at
		m.at+=axis*sign0*.24
		s.tick+=1
		b.reconsider(s,u)
	assert(m.blocked_slot==0 and m.seat==1 and not b.taken.has(0))
	assert(m.relay_point==fresh and m.detour.is_empty())
	# A broad loop has no sudden reversal. Measure the actual displacement.
	var result=false
	m.movement.last_walk=-100
	for i in 16:
		m.prev=m.at
		m.at+=axis.rotated(TAU*i/16.)*.3
		s.tick+=1
		if m.movement.circling(s.tick,m):result=true
	assert(result)
	print("A real turn is allowed, repeated collisions and a closed loop replan PASS")

func obstruction(team,axis,late):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[0]
	var other=u.people[1]
	var side=axis.orthogonal()
	var goal=O+axis*5.
	var start=O-axis*1.38-side*.82
	var size=Vector2(1.06,5.58) if axis.x!=0. else Vector2(5.58,1.06)
	s.walls.add(O,size,.53,[1.19])
	m.at=start
	m.prev=start
	m.gap=1.03
	other.at=O-axis*.97-side*3.48
	other.prev=other.at
	other.wounded=20.
	other.free_step=.0
	if late:
		other.at=O+axis*9.
		assert(not s.walls.try_cross(s,u,m,goal) and m.bypass)
		other.at=other.prev
	var reversed=0
	var before=Vector2.ZERO
	var length=0.
	for i in 70:
		s.tick+=1
		m.prev=m.at
		assert(not s.walls.try_cross(s,u,m,goal))
		var p=m.bypass.point() if m.bypass else goal
		m.at=m.at.move_toward(p,.39)
		s.traffic.begin(s)
		s.traffic.admit(s,u,m)
		s.traffic.admit(s,u,other)
		s.traffic.solve(s)
		s.walls.constrain(s,m)
		var delta=m.at-m.prev
		length+=delta.length()
		if delta.dot(before)<-.025:reversed+=1
		before=delta
		assert(m.at.distance_to(other.at)>=m.collision_radius()+other.collision_radius())
		assert(other.at==other.prev and not m.vault)
		if (m.at-O).dot(axis)*(m.prev-O).dot(axis)<.0:assert(absf((m.at-O).dot(side))>2.79)
		if m.at.distance_to(goal)<.18:break
	assert(m.at.distance_to(goal)<.18 and length<19. and reversed<=2)
	print("Occupied bend, late=",late," walked ",snappedf(length,.1)," reversals ",reversed," PASS")

func _initialize():
	for team in 2:
		for axis in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
			turn(team,axis)
			contact_change(team,axis)
			route_memory(team,axis)
			obstruction(team,axis,false)
			obstruction(team,axis,true)
	quit()
