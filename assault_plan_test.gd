extends SceneTree
## Use production orders and navigation on an outlying portion of the map.
const S=preload("res://src/simulation.gd")
const B=preload("res://src/behavior.gd")
const O=Vector2(-46.,-94.)
const GOAL=O+Vector2(48.,0.)

func line(s,p:Vector2,lane:int):
	var u=s.spawn(0,0,p,lane)
	s.groups[0].append(u)
	u.people.resize(4)
	for i in 4:
		var m=u.people[i]
		m.at=p+Vector2.DOWN*2.4*i
		m.prev=m.at
	s.refresh_numbers()
	s.contact_system.prepare(s)
	assert(s.set_objective([u],GOAL,0)==1)
	u.link.center=p
	return u

func wall(s,p:Vector2):
	s.behavior.add(s,p,"矮墙旁",{},Vector2.LEFT,Rect2(p+Vector2(.75,-2.),Vector2(.88,4.)))

func chain():
	var s=S.new()
	s.behavior=B.new()
	var u=line(s,O,1)
	var b=s.behavior
	var m=u.people[0]
	u.link.other=GOAL
	for i in range(2,10):wall(s,O+Vector2(i*2,-4))
	var dest=O+Vector2(22,0)
	var normal=s.grid.get_point_path(s.cell(O),s.cell(dest))
	var path=u.mission.trail.follow(s,u,normal,dest)
	var near=0
	for p in path:
		if u.mission.trail.shelters.has(s.cell(p)):near+=1
	assert(near>=3 and path[-1]==dest)
	assert(s.grid.get_point_path(s.cell(O),s.cell(dest))==normal)
	for i in range(4):
		u.pos=m.at
		var before=m.seat
		var start=m.at
		s.spacing.prepare(s)
		assert(b.choose(s,u,m,m.at+Vector2.RIGHT*6.,false,Vector2.INF,false,b.MARCH))
		assert(not b.taken.has(before) and b.taken.has(m.seat))
		m.at=b.spots[m.seat]
		m.settled=true
		assert(m.at.x>start.x and b.faces(m,GOAL))
	print("Protected cells ",near,", four successive reservations and grid restoration PASS")

func around_corner():
	var s=S.new()
	var u=line(s,O,1)
	s.behavior=B.new()
	var b=s.behavior
	var m=u.people[0]
	var obstacle=Rect2(O+Vector2(4.,-1.1),Vector2(2.,2.2))
	s.sight.add(obstacle)
	s._mark(obstacle.grow(.62),true)
	var end=O+Vector2(10.,0.)
	wall(s,end)
	s.spacing.prepare(s)
	assert(not s.sight.clear(m.at,end))
	assert(b.choose(s,u,m,end,false,Vector2.INF,false,b.MARCH))
	assert(m.detour.size()>=2 and m.detour[-1]==end)
	var p=m.at
	for bend in m.detour:
		assert(s.valid(bend) and s.sight.clear(p,bend))
		p=bend
	b.release(m)
	assert(not b.choose(s,u,m,end,false,GOAL))
	print("Reachable protected endpoint around obstruction, no long reflex dash PASS")

func replace_order():
	var s=S.new()
	s.behavior=B.new()
	var u=line(s,O,1)
	var peer=line(s,O+Vector2(0,14),2)
	var task=u.mission
	var plan=task.plan_state
	var id=u.people[1]
	var forward=O+Vector2(36,0)
	wall(s,O+Vector2(11,-7))
	u.contact=true
	u.link.other=forward
	u.link.gap=36.
	u.link.blocked=true
	u.link.guns=1
	peer.link.guns=2
	id.aim_at=forward
	id.sequence_left=3
	plan.observe(s,u)
	var old=u.path.duplicate()
	s.tick=28
	s.Coordination.Plan.review(s,[u,peer])
	assert(u.path==old)
	s.tick=100
	plan.observe(s,u)
	s.Coordination.Plan.review(s,[u,peer])
	assert(plan.active and plan.partner==peer.id and task==u.mission)
	assert(u.path!=old and u.path[-1]==u.dest and not u.link.breach)
	assert(id.aim_at==forward and id.sequence_left==3)
	# The next survey applies the protected move before scheduling its base.
	s.tick+=1
	s.coordination[0].assess(s,u)
	s.coordination[0].schedule(s,[u,peer])
	assert(peer.link.hold and not peer.link.breach)
	var goal=O+Vector2(-12,1)
	s.set_objective([u],goal,0,true)
	assert(u.mission.direct and u.mission!=task and not u.mission.plan_state.active and u.dest==goal)
	s.set_objective([u],O,0,false,true)
	assert(u.mission.defending and not plan.eligible(s,u))
	print("Stall, coordinated change, burst continuity and explicit orders PASS")

func real_entry():
	var s=S.new()
	var u=line(s,O,1)
	s.set_objective([u],s.POSTS[0])
	u.pos=u.dest
	u.path.clear()
	for i in u.people.size():
		var m=u.people[i]
		m.at=Vector2(-24.,-5.+i*3.)
		m.prev=m.at
	u.mission.observe(s,u)
	assert(u.mission.catch_up and u.mission.present==0 and not u.mission.entered)
	for j in 220:
		s.step()
		s.events.clear()
		if u.mission.entered:break
	assert(u.mission.entered and u.mission.present>=2 and s.heads[0][0]>=2)
	print("Only actual infantry establish entry, marker alone does not score PASS")

func cross_cover():
	var s=S.new()
	var u=line(s,O,1)
	var guard=line(s,O+Vector2(0,11),2)
	s.behavior=B.new()
	wall(s,O+Vector2(9,0))
	var b=s.behavior
	b.corner.index_slots(b)
	s.tick=50
	var at=O+Vector2.RIGHT*32.
	u.contact=true
	u.contact_hold=true
	u.line_dir=Vector2.RIGHT
	u.link.blocked=true
	u.link.other=at
	u.link.gap=32.
	u.link.hold=true
	u.link.covered_by=guard.id
	for m in u.people:m.rival_pos=at
	guard.link.hold=true
	guard.link.covering=u.id
	var gun=guard.people[0]
	gun.mark=901
	gun.aim_at=at
	gun.lift=1.
	s.spacing.prepare(s)
	u.relay.update(s,u,true)
	assert(not u.relay.active and b.taken.is_empty())
	s.tick+=10
	gun.fired=s.tick
	gun.aim_at=at+Vector2(0.,26.)
	assert(not u.relay.covering_peer(s,u))
	gun.aim_at=at
	assert(u.relay.covering_peer(s,u))
	u.relay.update(s,u,true)
	var movers=u.people.filter(func(m):return m.relay_role==S.Relay.TRAVEL)
	assert(movers.size()==1 and u.relay.linking and b.taken.size()==1)
	var runner=movers[0]
	assert(not u.link.breach and runner.seat==0)
	u.link.covered_by=-1
	guard.link.covering=-1
	guard.link.partner=u.id
	guard.link.partner_until=s.tick+12
	assert(u.relay.covering_peer(s,u))
	guard.link.covering=99
	assert(not u.relay.covering_peer(s,u))
	guard.link.covering=-1
	runner.at=O+Vector2(6.,0.)
	var step=runner.at+Vector2(.18,0.)
	assert(s.Coordination.limit_step(s,u,runner,step).is_equal_approx(step))
	gun.refill_left=3
	u.relay.update(s,u,true)
	assert(not u.relay.active and b.taken.is_empty() and runner.seat==-1)
	print("Cross-squad fire direction, single protected runner and reload cancellation PASS")

func follow_cover():
	var s=S.new()
	var u=line(s,O,1)
	s.behavior=B.new()
	var b=s.behavior
	wall(s,O+Vector2(7.,0.))
	var m=u.people[0]
	u.pos=O+Vector2(30.,0.)
	s.spacing.prepare(s)
	s.tick=100
	var q=b.adjust(s,u,m,u.pos,0)
	assert(m.seat==0 and q==b.spots[0] and b.taken.has(0))
	s.tick+=1
	assert(b.adjust(s,u,m,u.pos,0)==q and m.seat==0)
	print("Straggler retains intermediate shelter when the marker is 30 m ahead PASS")

func inward_only():
	var s=S.new(S.RIDGE)
	s.start()
	var u=s.groups[0][0]
	u.pos=Vector2(10.,-30.)
	u.link.center=u.pos
	u.mission.plan_state.observe(s,u)
	assert(u.mission.plan_state.turned)
	var normal=s.grid.get_point_path(s.cell(u.pos),s.cell(u.dest))
	assert(u.mission.corridor(s,u,u.dest,normal)==normal)
	print("No return to an outer waypoint after the inward turn PASS")

func _initialize():
	cross_cover()
	follow_cover()
	inward_only()
	chain()
	around_corner()
	replace_order()
	real_entry()
	quit()
