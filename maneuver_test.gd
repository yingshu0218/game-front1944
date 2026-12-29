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
		# The local warning is oriented by the caller, including on a rotated approach.
		member.heading=axis.angle()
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
	# A different slot on the same face can resolve to the same footprint.
	assert(m.movement.obstructed(s.tick,m,old+axis.orthogonal()*.14))
	assert(not m.movement.obstructed(s.tick,m,old+axis.orthogonal()*2.))
	assert(not m.movement.obstructed(s.tick+31,m,old))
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

func occupied_landing(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[0]
	var hurt=u.people[1]
	var b=s.behavior
	var old=O+axis*4.
	var other=O+axis*7.+axis.orthogonal()*5.
	for p in [old,other]:
		b.add(s,p,"树旁",{},-axis,Rect2(p+axis*1.2-Vector2.ONE,Vector2.ONE*2.))
	b.occupy(m,0,old)
	m.stalled=s.tick+20
	m.seat_until=s.tick+40
	hurt.at=old+axis.orthogonal()*.74
	hurt.prev=hurt.at
	hurt.wounded=12.
	s.spacing.prepare(s)
	assert(not s.spacing.clear_landing(old,s.traffic.landing_radius(s,u,m,false)))
	b.reconsider(s,u)
	assert(m.seat==1 and not b.taken.has(0))
	assert(b.adjust(s,u,m,u.pos,0)==other)
	hurt.dragged=true
	s.spacing.prepare(s)
	assert(s.spacing.clear_landing(old,s.traffic.landing_radius(s,u,m,false)))
	print("A newly occupied landing redirects the runner immediately, pickup frees it PASS")

func forward_exit(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[0]
	u.path=PackedVector2Array([u.dest])
	u.people[1].at=O-axis*5.
	s.spacing.prepare(s)
	for sign0 in [1.,-1.,1.]:
		m.prev=m.at
		m.at+=axis*sign0*.24
		s.tick+=1
		s.behavior.reconsider(s,u)
	var start=m.at
	assert(m.seat==-1 and m.spread_until>s.tick and (m.spread_goal-start).dot(axis)>1.)
	for i in 6:
		s.follow(u,m,0)
		s.tick+=1
	assert((m.at-start).dot(axis)>1. and not m.settled)
	u.link.hold=true
	assert(m.movement.continue_bound(s,u,m)==m.at)
	u.link.hold=false
	u.mission.set_point(s,u,O-axis*6.)
	assert(m.movement.continue_bound(s,u,m)==m.at)
	print("Recovery on bare ground makes measurable progress without overriding orders PASS")

func pass_sentry(team,axis,narrow):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[0]
	var sentry=u.people[1]
	var post=O+axis*7.
	s.behavior.add(s,post,"树旁",{})
	s.behavior.occupy(m,0,post)
	var peer=s.spawn(team,0,O,1).people[0]
	peer.at=O+axis*3.5+axis.orthogonal()*2.
	peer.prev=peer.at
	peer.motion.y=1.
	sentry.at=O+axis*3.5-axis.orthogonal()*(.5 if narrow else .0)
	sentry.prev=sentry.at
	sentry.settled=true
	s.behavior.add(s,sentry.at,"树旁",{})
	s.behavior.occupy(sentry,1,sentry.at)
	var before=Vector2.ZERO
	var length=0.
	for i in 40:
		s.tick+=1
		m.prev=m.at
		m.at=m.at.move_toward(post,.38)
		s.traffic.begin(s)
		s.traffic.admit(s,u,m)
		s.traffic.admit(s,u,sentry)
		if narrow:s.traffic.admit(s,u,peer)
		s.traffic.solve(s)
		var change=m.at-m.prev
		if narrow:assert(peer.at==peer.prev and m.at.distance_to(peer.at)>=m.gap+peer.gap-.02)
		assert(sentry.at==sentry.prev and m.at.distance_to(sentry.at)>=m.gap+sentry.gap-.02)
		assert(change.dot(before)>=-.02 and change.length()<=.41)
		length+=change.length()
		before=change
		if m.at.distance_to(post)<.22:break
	assert(m.at.distance_to(post)<.22 and length<11.)
	print("Pass fixed sentry, narrow=",narrow," without reversing or reducing separation PASS")

func clear_bend(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[0]
	m.at=O+axis*.89
	var goal=O+axis*8.
	m.detour=PackedVector2Array([O,O+axis*2.,O+axis*4.,goal])
	var next=u.mission.waypoint(s,m,goal)
	assert((next-m.at).dot(axis)>1. and s.walls.clear_leg(s,m.at,next))
	# A short segment intersecting a low wall still needs its outer bend.
	var size=Vector2(.7,4.) if axis.x else Vector2(4.,.7)
	s.walls.add(O+axis*3.,size,.53,[1.19])
	var edge=O+axis+axis.orthogonal()*3.5
	m.detour=PackedVector2Array([O,edge,O+axis*5.,goal])
	assert(u.mission.waypoint(s,m,goal)==edge)
	print("Bypass obsolete cell centres only with clearance along the whole leg PASS")

func bottleneck(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[0]
	var side=axis.orthogonal()
	var post=O+axis*16.+side*3.
	s.behavior.add(s,post,"树旁",{})
	s.behavior.occupy(m,0,post)
	var obstacles=[]
	# Four stationary neighbours form two gaps that look open from the rear.
	var line=s.spawn(team,0,O,1)
	line.mission=u.mission
	line.contact=true
	for offset in [Vector2(2.17,.91),Vector2(2.34,-3.05),Vector2(1.43,2.95),Vector2(-2.11,-3.10)]:
		var peer=line.people[obstacles.size()]
		peer.at=O+axis*offset.x+side*offset.y
		peer.prev=peer.at
		peer.settled=true
		s.behavior.add(s,peer.at,"树旁",{})
		s.behavior.occupy(peer,1+obstacles.size(),peer.at)
		obstacles.append(peer)
	var before=Vector2.ZERO
	var reversals=0
	var walked=0.
	for i in 70:
		s.tick+=1
		m.prev=m.at
		m.at=m.at.move_toward(post,.525)
		s.traffic.begin(s)
		s.traffic.admit(s,u,m)
		for peer in obstacles:s.traffic.admit(s,line,peer)
		s.traffic.solve(s)
		var change=m.at-m.prev
		if change.dot(before)<-.075:reversals+=1
		for peer in obstacles:
			assert(peer.at==peer.prev and m.at.distance_to(peer.at)>=m.gap+peer.gap-.02)
		walked+=change.length()
		before=change
		if m.at.distance_to(post)<.28:break
	assert(walked<26. and reversals==0 and m.at.distance_to(post)<.28)
	print("A row of occupied posts is passed on one side, without displacing the occupants PASS")

func _initialize():
	for team in 2:
		for axis in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
			turn(team,axis)
			contact_change(team,axis)
			route_memory(team,axis)
			obstruction(team,axis,false)
			obstruction(team,axis,true)
			occupied_landing(team,axis)
			forward_exit(team,axis)
			pass_sentry(team,axis,false)
			pass_sentry(team,axis,true)
			clear_bend(team,axis)
			bottleneck(team,axis)
	quit()
