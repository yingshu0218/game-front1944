extends SceneTree
const Sim=preload("res://src/simulation.gd")
const P=Vector2(-52.,-32.)

func actor(s,side,where):
	var u=s.spawn(side,s.Roster.INF,where,0)
	u.people.resize(1)
	u.alive=1
	u.pos=where
	u.auto=true
	var m=u.people[0]
	m.at=where
	m.prev=where
	s.groups[side].append(u)
	return u

# A small obstacle in the collision index, below the eyes but in
# front of the actual prone barrel. No changes to any playable field.
func pair(side:int,axis:Vector2,height=.83):
	var s=Sim.new()
	s.sight=preload("res://src/sight.gd").new()
	s.behavior=preload("res://src/behavior.gd").new()
	s.walls=Sim.Walls.new()
	s.grid.fill_solid_region(s.grid.region,false)
	s.grenades.tiles.clear()
	var box=P+axis*2.65
	s.grenades.add(Rect2(box-Vector2.ONE*.54,Vector2.ONE*1.08),height,0)
	s.tick=120
	var u=actor(s,side,P)
	var enemy=actor(s,1-side,P+axis*62.)
	var m=u.people[0]
	m.heading=axis.angle()
	m.old_heading=m.heading
	m.motion=Vector4(1.,1.,1.,.0)
	m.previous_pose=m.motion
	m.mark=enemy.people[0].identity
	m.aim_at=enemy.pos
	m.observed_at=s.tick
	m.lift=1.
	s.Gear.equip(m,s.Roster.SEMI if side==0 else s.Roster.LONG)
	m.ready=s.tick
	m.until=s.tick+9
	m.sequence_left=1
	m.next_scan=s.tick
	u.contact=true
	u.alert=s.tick+40
	s.refresh_numbers()
	s.contact_system.prepare(s)
	s.spacing.prepare(s)
	return [s,u,m,enemy]

func raise_and_fire(side,axis):
	var a=pair(side,axis)
	var s=a[0]
	var u=a[1]
	var m=a[2]
	var target=a[3]
	var lane=m.sense.lane
	var rounds=m.ammo
	var rng=s.rng.state
	var start=s.tick
	assert(not u.element.clear_shot(s,u,m,P,m.aim_at))
	s.contact_system.advance(s,u)
	assert(lane.raised(s.tick) and m.ammo==rounds and s.rng.state==rng)
	assert(m.aim_at==target.pos and m.sense.denied==start)
	var previous=1.
	for i in 12:
		s.tick+=1
		s.Pose.sample(s,u,m,0)
		assert(m.motion.y<=previous and m.motion.y>=previous-.27)
		previous=m.motion.y
		s.contact_system.advance(s,u)
		m.action.sample(s,u,m,0)
		if m.fired==s.tick:break
		assert(m.ammo==rounds)
	assert(m.fired==s.tick and m.fired-start>=6 and m.ammo==rounds-1)
	assert(m.action.mode==m.action.KNEEL and m.motion.x>.78 and m.motion.y<.08)
	assert(m.at==P and m.fired_from.is_finite() and not s.Contact.Landing.masked(s,m.fired_from,m.fired_at,P))
	assert(s.stand_by(u,side) and not lane.raised(s.tick))
	assert(m.sense.denied<0 and not m.sense.obstruction.is_finite())

func interrupts(side,axis):
	var a=pair(side,axis)
	var s=a[0]
	var u=a[1]
	var m=a[2]
	var lane=m.sense.lane
	var friend=actor(s,side,P+axis*4.).people[0]
	assert(not lane.refused(s,u,m,1.2))
	friend.at+=axis.orthogonal()*4.
	m.pressure.pinned=true
	assert(not lane.refused(s,u,m,1.2))
	m.pressure.clear()
	u.stance=s.Pose.GROUND
	assert(not lane.refused(s,u,m,1.2))
	u.stance=s.Pose.FREE
	u.mission=s.AreaOrder.new()
	u.mission.direct=true
	assert(not lane.refused(s,u,m,1.2))
	u.mission=null
	m.refill_left=6
	assert(not lane.refused(s,u,m,1.2))
	m.refill_left=0
	s.Gear.equip(m,s.Roster.AUTO)
	m.sequence_left=2
	assert(not lane.refused(s,u,m,1.2))
	m.sequence_left=s.Gear.TRAIN[m.kit]
	assert(lane.refused(s,u,m,1.2))
	var ammo=m.ammo
	s.tick+=1
	m.notice_until=s.tick+4
	s.Pose.sample(s,u,m,0)
	assert(not lane.raised(s.tick) and m.motion.y>.9 and m.ammo==ammo)
	m.notice_until=-1
	assert(not lane.refused(s,u,m,1.2))
	m.sense.regroup()
	assert(not lane.screened(s,m))
	# A disappearing target must not generate a round after the rise.
	assert(lane.refused(s,u,m,1.2))
	a[3].people[0].at=P-axis*62.
	for i in 20:
		s.tick+=1
		s.Pose.sample(s,u,m,0)
		s.contact_system.advance(s,u)
	assert(m.ammo==ammo and m.mark<0 and not lane.raised(s.tick))

func sidestep(side,axis):
	var a=pair(side,axis,2.)
	var s=a[0]
	var u=a[1]
	var m=a[2]
	var target=a[3].pos
	var lane=m.sense.lane
	var ammo=m.ammo
	s.contact_system.advance(s,u)
	assert(not lane.raised(s.tick) and lane.screened(s,m) and m.mark<0)
	assert(not lane.clear_low(s,u,m,target))
	assert(lane.clear_low(s,u,m,P+(axis+axis.orthogonal()*.7)*62.))
	assert(not lane.sentry(s,u,m))
	s.tick+=20
	m.sense.remember(target,s.tick)
	assert(s.Mind.can_look(s,m,P,target))
	var across=axis.orthogonal()
	s.spacing.wounded.append(Vector3(P.x+across.x,P.y+across.y,.56))
	u.mission=Sim.AreaOrder.new()
	u.mission.defending=true
	u.mission.center=P
	u.mission.radius=1.4
	assert(not lane.sentry(s,u,m))
	u.mission.radius=4.
	s.tick+=10
	assert(lane.sentry(s,u,m))
	assert(m.spread_until>s.tick and lane.crawling(s,m))
	assert(s.spacing.goals[side][m.identity]==m.spread_goal)
	assert((m.spread_goal-P).dot(across)<-1.6 and u.mission.contains(m.spread_goal))
	assert(m.ammo==ammo and u.element.clear_shot(s,u,m,m.spread_goal,target))
	s.Pose.sample(s,u,m,0)
	assert(m.motion.y>.99)
	m.pressure.pinned=true
	assert(not u.spread.moving(s,u,m) and not lane.crawling(s,m))
	assert(not u.element.shift_point(s,u,m,target).is_finite())
	s.grenades.tiles.clear()
	assert(lane.clear_low(s,u,m,target))

func _initialize():
	for side in 2:
		for axis in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
			raise_and_fire(side,axis)
			interrupts(side,axis)
			sidestep(side,axis)
	print("Low and tall obstacles, knee transition, interrupted aim, cover geometry and lateral reservations PASS")
	quit()
