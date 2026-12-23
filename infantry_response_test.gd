extends SceneTree
const Sim=preload("res://src/simulation.gd")
const Bomb=Sim.Grenades

func squad(s,team:int,places:Array):
	var u=s.spawn(team,Sim.Roster.INF,places[0],0)
	u.pos=places[0]
	s.groups[team].append(u)
	for i in u.people.size():
		var m=u.people[i]
		m.lost=i>=places.size()
		if m.lost:continue
		m.at=places[i]
		m.prev=m.at
		m.slot=Vector2.ZERO
		m.stamina=1.
		m.try_cast=1000
	s.refresh_numbers()
	s.contact_system.prepare(s)
	return u

func land(s,pos:Vector2,id:int=66):
	var g=Bomb.Flight.new()
	g.actor=id
	g.born=s.tick-18
	g.due=s.tick+9
	g.position=Vector3(pos.x,.09,pos.y)
	g.previous=g.position
	g.resting=true
	s.grenades.live.append(g)
	return g

func observe(s,u):
	s.grenades.advance(s)
	s.spacing.prepare(s)
	s.reflex.prepare(s,u)

func open_ground():
	var s=Sim.new()
	s.tick=60
	var p=Vector2(-12,-96)
	var u=squad(s,0,[p,p+Vector2(0,1.3),p+Vector2(0,10),p+Vector2(0,-2)])
	var m=u.people[0]
	var other=u.people[1]
	var late=u.people[2]
	var busy=u.people[3]
	busy.hand=2
	busy.job=1
	m.cast=Bomb.Cast.new()
	m.mark=40
	m.sequence_left=1
	m.relay_role=Sim.Relay.TRAVEL
	m.spread_until=90
	var ammo=m.ammo
	var g=land(s,p-Vector2(2,0))
	observe(s,u)
	assert(m.escape and other.escape and not late.escape and not busy.escape)
	assert(m.escape.go!=other.escape.go and m.escape.goal.distance_to(other.escape.goal)>=1.2)
	assert(m.cast==null and m.grenades==2 and m.mark==-1 and m.sequence_left==0)
	assert(m.spread_until<=s.tick and m.relay_role==Sim.Relay.FREE)
	assert(not s.contact_system.eligible(u,m) and not Sim.Gear.can_refill(m,s.tick))
	var exit=m.escape.goal
	assert(exit.distance_to(g.flat())>m.at.distance_to(g.flat()))
	var start=m.evade_at
	var lane=Sim.Relief.Job.new()
	lane.center=p
	s.relief.lanes.append(lane)
	late.at=p+Vector2(0,-4)
	for i in 9:
		if i:
			s.tick+=1
			observe(s,u)
			assert(late.escape and late.evade_at==start+1)
		s.follow(u,m,0)
		Sim.Pose.sample(s,u,m,0)
		assert(not m.yielding and m.evade_at==start and m.escape.goal==exit)
		assert(m.at.distance_to(m.prev)<.65 and m.fired!=s.tick and m.ammo==ammo)
	assert(m.at.distance_to(p)>.8 and m.motion.y>.68 and m.guard>.9)
	assert(Sim.Pose.label(u,m)=="卧倒护头")
	s.relief.lanes.clear()
	s.grenades.live.clear()
	for i in 13:
		s.tick+=1
		observe(s,u)
		s.follow(u,m,0)
		Sim.Pose.sample(s,u,m,0)
	assert(not m.escape and not m.avoiding() and m.guard==.0 and m.ammo==ammo)
	print("Individual delays, clearance, late arrival, interruption, carrier lane, dive and recovery PASS")

func screening():
	var s=Sim.new()
	s.tick=80
	# Register the same wall with the stance and obstruction systems.
	# A village remodel must not remove the protected side of this test.
	var p0=Vector2(-40.,-96.)
	var wall=Rect2(p0-Vector2(1.55,4.),Vector2(.7,8.))
	s.behavior=preload("res://src/behavior.gd").new()
	s.behavior.add_front(s,p0,Vector2.RIGHT,"矮墙旁",wall,{})
	s.behavior.corner.index_slots(s.behavior)
	s.grenades.add(wall,1.198,Bomb.STONE)
	var u=squad(s,0,[p0])
	var m=u.people[0]
	var seat=s.behavior.windows.size()/2
	s.behavior.occupy(m,seat,p0)
	m.settled=true
	var g=land(s,p0+Vector2(-2.38,1.16))
	observe(s,u)
	assert(m.escape and m.escape.sheltered and m.escape.goal==m.at and m.seat==seat)
	assert(m.hide_until>g.due and m.seat_until>g.due)
	# Roll around the wall. A previous warning must not mask this change.
	g.position=Vector3(p0.x+.62,.09,p0.y+2.16)
	s.tick+=1
	observe(s,u)
	assert(not m.escape.sheltered and m.seat<0 and not s.behavior.taken.has(seat))
	var a=Vector3(m.at.x,.48,m.at.y)
	var p=m.escape.goal
	assert(s.grenades.obstruction(a,Vector3(p.x,.48,p.y))==null)
	# A second object on the other side cannot make the actor run into it.
	var x=Sim.new()
	x.tick=60
	var at=Vector2(0,-96)
	var team=squad(x,1,[at])
	var first=land(x,at-Vector2(2,0))
	var next=land(x,at+Vector2(2,0),3)
	observe(x,team)
	var dest=team.people[0].escape.goal
	assert(dest.distance_to(first.flat())>=1.8 and dest.distance_to(next.flat())>=1.8)
	var guard=Sim.AreaOrder.new()
	guard.guard(x,at)
	team.mission=guard
	guard.radius=.3
	Sim.Reflex.cancel(x.behavior,team.people[0])
	observe(x,team)
	assert(team.mission==guard and guard.contains(team.people[0].escape.goal))
	assert(team.people[0].evade==Sim.Reflex.DROP)
	print("Actual wall, changed side, blocked route, overlapping threats and defence order PASS")

func teamwork():
	var s=Sim.new()
	s.tick=60
	var u=squad(s,0,[Vector2(-12,-96),Vector2(-12,-98),Vector2(-12,-94)])
	var enemy=squad(s,1,[Vector2(12,-96),Vector2(-3,-96)])
	var caster=u.people[0]
	var buddy=u.people[1]
	var reserve=u.people[2]
	var target=enemy.people[0]
	for m in u.people:m.motion.y=1.
	var order=Bomb.Cast.new()
	order.target=target.identity
	order.aim=target.at
	order.start=s.tick
	caster.cast=order
	buddy.heading=buddy.at.angle_to_point(target.at)
	buddy.mark=target.identity
	buddy.aim_at=target.at
	buddy.until=s.tick+6
	buddy.lift=1.
	buddy.sequence_left=Sim.Gear.TRAIN[buddy.kit]-1
	buddy.ready=s.tick
	var ammo=buddy.ammo
	reserve.refill_left=3
	s.contact_system.cover_throw(s,u,caster)
	assert(order.partner==buddy.identity and buddy.cover_for==caster.identity)
	assert(reserve.cover_for==-1 and buddy.ammo==ammo)
	caster.grenades=2
	s.contact_system.advance(s,u)
	assert(buddy.fired==s.tick and buddy.ammo==ammo-1 and caster.fired!=s.tick)
	assert(Sim.Pose.label(u,buddy)=="掩护投弹")
	buddy.refill_left=5
	reserve.refill_left=0
	reserve.refilling=false
	target.hp=1.
	target.lost=false
	target.wounded=0.
	s.tick+=1
	s.contact_system.prepare_throws(s,u)
	assert(buddy.cover_for==-1 and reserve.cover_for==caster.identity)
	Bomb.cancel(caster,s.tick)
	s.contact_system.prepare_throws(s,u)
	assert(reserve.cover_for==-1 and caster.grenades==2)
	# Preserve a burst in progress, then stop tracking the distant mark.
	# Switching may neither refund a shot nor skip the weapon cooldown.
	Sim.Coordination.survey(s)
	assert(buddy.rival==enemy.people[1].identity)
	buddy.refill_left=0
	buddy.ready=s.tick+2
	buddy.rest=s.tick+10
	buddy.sequence_left=2
	buddy.mark=target.identity
	buddy.aim_at=target.at
	buddy.until=s.tick+5
	s.contact_system.advance(s,u)
	assert(buddy.mark==target.identity and buddy.ammo==ammo-1)
	buddy.sequence_left=0
	s.contact_system.advance(s,u)
	assert(buddy.mark!=target.identity and buddy.ammo==ammo-1 and buddy.rest==s.tick+10)
	s.tick=buddy.rest
	s.contact_system.advance(s,u)
	assert(buddy.mark==buddy.rival and buddy.ready>s.tick and buddy.ammo==ammo-1)
	buddy.aim_at=buddy.at+Vector2(10,0)
	assert(not Sim.Contact.urgent(buddy))
	print("Cover fire, replacement, cancellation, nearby priority, burst integrity and recovery PASS")

func _initialize():
	open_ground()
	screening()
	teamwork()
	quit()
