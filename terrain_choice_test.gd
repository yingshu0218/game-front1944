extends SceneTree
## All cases use the same soldiers. Rotate the terrain and the orders
## together, then change just one input and check the actual movement.
const S=preload("res://src/simulation.gd")
const O=Vector2(-54.,-22.)
class Field:
	const TITLE="测试"
	const TARGET="区域"
	const SECTIONS=[]
	const ATTACK=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
	func ground(_at):return .0
	func terrain():return {"buildings":[],"turns":{},"trees":[],"shelter":[]}

func fixture(side,axis):
	var s=S.new(900,Field.new())
	s.rng.seed=144
	s.tick=102
	var u=s.spawn(side,S.Roster.INF,O,0)
	u.people.resize(6)
	s.groups[side].append(u)
	s.refresh_numbers()
	u.mission=S.AreaOrder.new()
	u.mission.center=O+axis*70.
	u.mission.command.forward=axis
	u.mission.command.right=axis.orthogonal()
	u.mission.command.target=u.mission.center
	u.pos=O
	u.dest=u.mission.center
	u.path=PackedVector2Array([u.dest])
	u.alert=s.tick+100
	u.contact=true
	u.facing=axis.angle()
	for member in u.people:
		member.at=O-axis*8.+axis.orthogonal()*(3.*member.number-7.)
		member.prev=member.at
		member.heading=u.facing
		member.slot=Vector2.ZERO
		member.start_at=0
		member.decision.squad=u.id
		member.decision.order=S.Orders.COVER
		member.decision.heard=80
	var m=u.people[5]
	m.at=O
	m.prev=O
	m.sense.remember(O+axis*80.,s.tick)
	s.spacing.prepare(s)
	s.contact_system.prepare(s)
	u.element.prepare(s,u)
	assert(u.element.active and m.ammo>0 and not m.decision.gun)
	return s

func barrier(s,axis,where:Vector2,span:float,cap:float,kind:int=S.Grenades.STONE):
	var size=axis.abs()*.42+axis.orthogonal().abs()*span
	s.grenades.add(Rect2(where-size*.5,size),cap,kind)

func silhouette(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[5]
	var plan=m.mind.terrain
	var q=O+axis.orthogonal()*4.
	var source=O+axis*80.
	var run=m.movement.pace(s,u,m,q,true,4.)
	assert(plan.mode==plan.CROSS and m.movement.gait==m.movement.RUSH)
	var open=plan.exposure(s,m,q,source)
	barrier(s,axis,O-axis*2.,16.,1.3)
	assert(is_equal_approx(open,plan.exposure(s,m,q,source)))
	s.grenades.tiles.clear()
	barrier(s,axis,O+axis*2.,16.,1.3,s.Grenades.LEAVES)
	assert(is_equal_approx(open,plan.exposure(s,m,q,source)))
	s.grenades.tiles.clear()
	barrier(s,axis,O+axis*2.,16.,1.22)
	assert(plan.exposure(s,m,q,source)<open)
	s.tick+=3
	var bent=m.movement.pace(s,u,m,q,true,4.)
	assert(plan.mode==plan.BEND and m.movement.gait==m.movement.LOW_STEP and bent<run)
	m.prev=O-axis.orthogonal()*.2
	for i in 6:
		s.tick+=1
		m.movement.pace(s,u,m,q,true,4.)
		s.Pose.sample(s,u,m,m.number)
	assert(m.motion.x>.43 and m.motion.y<.1 and plan.explanation(s,m)!="")
	# Keep the same feet and order. A new threat from the other
	# side must invalidate the cached shield immediately.
	m.sense.remember(O-axis*80.,s.tick)
	m.movement.pace(s,u,m,q,true,4.)
	assert(plan.mode==plan.CROSS and m.movement.gait==m.movement.RUSH)
	assert(u.people[0].mind.terrain!=plan and u.people[0].mind.terrain.sampled==-1)
	print("Independent gait, posture, swapped threat and soft cover PASS ",team," ",axis)

func crawl(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[5]
	var plan=m.mind.terrain
	var q=O+axis.orthogonal()*3.
	barrier(s,axis,O+axis*2.,14.,.8)
	m.motion.y=1.
	m.motion.x=1.
	u.element.reserve(s,m,true,false)
	s.spacing.claim(team,m.identity,q)
	u.spread.rush(s,u,m,q,0)
	var due=m.spread_until
	s.follow(u,m,m.number)
	s.Pose.sample(s,u,m,m.number)
	assert(plan.mode==plan.CRAWL and m.motion.y>.96 and m.spread_until>due)
	assert(m.at.distance_to(q)<3. and m.at.distance_to(O)<.25)
	# A destroyed screen cannot support the rest of a crawl.
	s.grenades.tiles.clear()
	s.tick+=1
	s.follow(u,m,m.number)
	s.Pose.sample(s,u,m,m.number)
	assert(plan.mode==plan.CROSS and not plan.crawling(s,m) and m.motion.y<.96)
	m.pressure.pinned=true
	assert(not u.spread.moving(s,u,m))
	print("Short prone transfer, destroyed shield and suppression PASS")

func flanks(s,axis):
	for sign0 in [-1.,1.]:
		barrier(s,axis,O+axis*5.3+axis.orthogonal()*3.*sign0,2.6,.92)

func objective(team,axis):
	for direction in [1.,-1.]:
		var s=fixture(team,axis)
		var u=s.units[0]
		var m=u.people[5]
		var plan=m.mind.terrain
		var flank=axis.orthogonal()*direction
		u.mission.center=O+flank*52.
		flanks(s,axis)
		assert(plan.seek(s,u,m))
		assert((plan.destination-O).dot(flank)>1.5 and m.spread_goal==plan.destination)
		assert(s.spacing.goals[team][m.identity]==m.spread_goal and m.seat<0)
		assert(not m.aim_at.is_finite() and m.mark==-1 and u.element.movers.size()==1)
		var origin=m.at
		for i in 5:
			s.tick+=1
			u.element.prepare(s,u)
			s.follow(u,m,m.number)
			s.Pose.sample(s,u,m,m.number)
		assert((m.at-origin).dot(flank)>.1)
		assert(s.stand_by(u,team) and m.spread_until<0)
	print("Changing only the objective reverses the chosen approach PASS")

func hold(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[5]
	var plan=m.mind.terrain
	var flank=axis.orthogonal()
	u.mission.guard(s,O+flank*7.9)
	m.sense.remember(O+axis*28.,s.tick)
	u.path.clear()
	u.element.prepare(s,u)
	flanks(s,axis)
	assert(plan.seek(s,u,m) and u.mission.contains(plan.destination))
	assert((plan.destination-O).dot(flank)>1.5)
	s.stand_by(u,team)
	s.tick+=115
	s.spacing.prepare(s)
	m.movement.watch_at=O
	m.sense.remember(O+axis*80.,s.tick)
	s.spacing.claim(team,u.people[2].identity,O+flank*3.)
	assert(plan.seek(s,u,m) and (plan.destination-O).dot(flank)<-1.)
	assert((plan.destination-O).dot(axis)<=S.Default.LOCAL_CLOSE)
	print("Guard perimeter, claimed landing and local watch PASS")

func overrides(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[5]
	var plan=m.mind.terrain
	flanks(s,axis)
	m.sense.forget()
	assert(not plan.seek(s,u,m))
	m.sense.remember(O+axis*80.,s.tick)
	u.mission.direct=true
	assert(not plan.seek(s,u,m))
	u.mission.direct=false
	u.stance=s.Pose.GROUND
	assert(not plan.seek(s,u,m))
	u.stance=s.Pose.FREE
	m.hand=1
	assert(not plan.seek(s,u,m))
	m.hand=0
	m.pressure.pinned=true
	assert(not plan.seek(s,u,m))
	m.pressure.pinned=false
	m.refill_left=8
	assert(not plan.seek(s,u,m))
	m.refill_left=0
	assert(plan.seek(s,u,m))
	print("No contact, direct order, stance, aid, suppression and reload PASS")

func watch(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[5]
	var plan=m.mind.terrain
	u.mission.guard(s,O)
	u.path.clear()
	m.sense.forget()
	m.motion.y=1.
	m.motion.x=1.
	m.sense.heard=O+axis*62.
	m.sense.received=s.tick
	m.sense.heard_until=s.tick+35
	m.sense.sent=s.tick-6
	barrier(s,axis,O+axis*2.,8.,2.3)
	plan.observe(s,u,m)
	assert(not m.sense.lane.raised(s.tick))
	s.grenades.tiles.clear()
	barrier(s,axis,O+axis*2.,8.,.78)
	s.sight.smoke.append({"at":O+axis*13.,"radius":5.})
	plan.observe(s,u,m)
	assert(not m.sense.lane.raised(s.tick))
	s.sight.smoke.clear()
	var rounds=m.ammo
	var state=s.rng.state
	m.mind.think(s,u,m)
	assert(m.sense.lane.raised(s.tick) and plan.last_look==s.tick)
	for j in 9:
		s.tick+=1
		s.Pose.sample(s,u,m,m.number)
	assert(m.motion.y<.1 and m.motion.x>.8)
	assert(not m.aim_at.is_finite() and m.mark<0 and m.sense.private_track<0)
	assert(m.ammo==rounds and s.rng.state==state)
	m.pressure.pinned=true
	s.Pose.sample(s,u,m,m.number)
	assert(not m.sense.lane.raised(s.tick))
	m.pressure.pinned=false
	s.tick+=42
	m.motion.y=1.
	m.sense.heard_until=s.tick+20
	plan.observe(s,u,m)
	assert(not m.sense.lane.raised(s.tick))
	print("Report permits one look, no target or bullet, suppression interrupts PASS")

func decide_route(team,axis):
	for direction in [-1.,1.]:
		var s=fixture(team,axis)
		var u=s.units[0]
		var m=u.people[5]
		u.mission.approach=preload("res://src/open_advance.gd").new()
		var side=axis.orthogonal()*direction
		m.sense.remember(O+side*80.,s.tick)
		var straight=u.mission.approach.bound(s,u,m,axis)
		assert(absf((straight-O).dot(side))<.1)
		# A screen alongside the route protects an offset path. It
		# doesn't obstruct the old route or either candidate endpoint.
		barrier(s,side,O+axis*10.+side*8.35,22.,1.25)
		var offset=u.mission.approach.bound(s,u,m,axis)
		assert((offset-O).dot(side)>2. and (offset-O).dot(axis)>12.)
		var cost=m.mind.terrain.exposure(s,m,offset,m.sense.source)
		assert(cost<m.mind.terrain.exposure(s,m,straight,m.sense.source))
		var path=PackedVector2Array([O+axis*6.-side*2.])
		assert(cost<m.mind.terrain.exposure(s,m,offset,m.sense.source,path))
		assert(m.seat<0 and not m.aim_at.is_finite())
	print("Same goal, safer path on either side and actual detour cost PASS")

func _initialize():
	for team in 2:
		for axis in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
			silhouette(team,axis)
			crawl(team,axis)
			objective(team,axis)
			hold(team,axis)
			overrides(team,axis)
			watch(team,axis)
			decide_route(team,axis)
	quit()
