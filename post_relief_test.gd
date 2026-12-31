extends SceneTree
## Closed, reproducible tests of a post exchange. No enemies exist in this
## fixture. The direction is the only information available to the soldiers.
const S=preload("res://src/simulation.gd")
const O=Vector2(-54.,-22.)
class Field:
	const TITLE="测试"
	const TARGET="区域"
	const SECTIONS=[]
	const ATTACK=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
	func ground(_at):return .0
	func terrain():return {"buildings":[],"turns":{},"trees":[],"shelter":[]}

func add_slot(s,axis,p):
	var size=axis.abs()*.6+axis.orthogonal().abs()*2.4
	s.behavior.add(s,p,"矮墙旁",{},-axis,Rect2(p+axis*1.1-size*.5,size))

func place(s,m,p,id,axis):
	m.at=p
	m.prev=p
	m.motion.x=1.
	m.rise=1.
	m.lift=.95
	m.heading=axis.angle()
	s.behavior.occupy(m,id,p)
	m.settled=true

func section(side,axis):
	var s=S.new(900,Field.new())
	s.rng.seed=1402
	s.tick=100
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
	for m in u.people:
		m.at=O-axis*9.+axis.orthogonal()*(4.+1.8*m.number)
		m.prev=m.at
		m.heading=u.facing
		m.slot=Vector2.ZERO
		m.start_at=0
		m.decision.squad=u.id
		m.decision.order=S.Orders.COVER
		m.decision.heard=80
	var a=u.people[5]
	var b=u.people[3]
	add_slot(s,axis,O)
	add_slot(s,axis,O+axis*8.+axis.orthogonal()*4.)
	add_slot(s,axis,O+axis*5.-axis.orthogonal()*2.5)
	s.behavior.corner.index_slots(s.behavior)
	place(s,a,O,0,axis)
	place(s,b,s.behavior.spots[1],1,axis)
	var size=axis.abs()*.5+axis.orthogonal().abs()*2.
	s.grenades.add(Rect2(O+axis*2.8-size*.5,size),2.,S.Grenades.STONE)
	s.spacing.prepare(s)
	s.contact_system.prepare(s)
	a.sense.remember(O+axis*70.,s.tick)
	for t in range(100,145):
		s.tick=t
		u.element.prepare(s,u)
		if t<120:
			u.element.relieve(s,u)
			assert(a.seat==0)
	a.sense.remember(O+axis*70.,s.tick)
	u.element.guards={a.identity:true}
	a.mind.exchange.attend(s,u,a)
	return [s,u,a,b]

func step(side,axis):
	var q=section(side,axis)
	var s=q[0]
	var u=q[1]
	var m=q[2]
	var buddy=q[3]
	var rng=s.rng.state
	var ammo=m.ammo
	var e=u.element
	e.relieve(s,u)
	assert(m.seat==2 and s.behavior.taken.has(2) and not s.behavior.taken.has(0))
	assert(e.guards.has(buddy.identity) and not e.guards.has(m.identity))
	assert(e.movers.has(m.identity) and e.relieving==m.identity)
	assert(s.spacing.goals[side][m.identity]==m.spread_goal and m.spread_goal==s.behavior.spots[2])
	assert(m.mind.exchange.partner==buddy.identity and buddy.mind.exchange.taking_over==m.identity)
	assert(m.mark==-1 and buddy.mark==-1 and not m.aim_at.is_finite() and not buddy.aim_at.is_finite())
	assert(rng==s.rng.state and m.ammo==ammo)
	for j in 45:
		s.tick+=1
		e.prepare(s,u)
		if m.settled:break
		assert(e.guards.has(buddy.identity))
		e.relieve(s,u)
		s.follow(u,m,m.number)
		s.Pose.sample(s,u,m,m.number)
	assert(m.settled and m.seat==2 and e.relieving<0 and buddy.mind.exchange.taking_over<0)
	print("Post exchanged and reached without a target or shot PASS ",side," ",axis)

func decline(side,axis,reason):
	var q=section(side,axis)
	var s=q[0]
	var u=q[1]
	var m=q[2]
	var buddy=q[3]
	var e=u.element
	match reason:
		"reloading":buddy.refill_left=12
		"one left":buddy.ammo=1
		"ducking":buddy.pressure.pinned=true
		"smoke":s.sight.smoke.append({"at":m.at.lerp(buddy.at,.5),"radius":2.})
		"turned":buddy.heading+=PI
		"moving":buddy.prev+=axis*.2
		"friend":u.people[1].at=buddy.at+buddy.at.direction_to(u.dest)*3.
		"occupied":s.behavior.taken[2]=true
		"direct":u.mission.direct=true
		"defend":u.mission.guard(s,O)
		"manual":m.preference=s.Pose.GROUND
		"danger":m.pressure.pinned=true
		"aid":m.hand=2
		"fire":m.aim_at=u.dest
		"clear":s.grenades.tiles.clear()
		"full":e.capacity=0
	var draws=s.rng.state
	e.relieve(s,u)
	assert(m.seat==0 and m.settled and s.behavior.taken.has(0),reason)
	assert(e.guards.has(m.identity) and not e.movers.has(m.identity) and e.relieving<0,reason)
	assert(buddy.mind.exchange.taking_over<0 and draws==s.rng.state,reason)
	print("Kept original post PASS ",reason," ",side," ",axis)

func dip(side,axis):
	var q=section(side,axis)
	var s=q[0]
	var u=q[1]
	var m=q[2]
	var b=q[3]
	s.behavior.taken[2]=true
	var size=axis.abs()*.45+axis.orthogonal().abs()*2.1
	var crest=O+axis*6.-axis.orthogonal()*2.5
	s.grenades.add(Rect2(crest-size*.5,size),.88,S.Grenades.STONE)
	u.element.relieve(s,u)
	var plan=m.mind.exchange
	assert(plan.fold and plan.crossing(s,m) and m.seat<0 and b.mind.exchange.taking_over==m.identity)
	assert(m.mind.terrain.shields(s,plan.goal,u.dest,.54) and not m.mind.terrain.shields(s,plan.goal,u.dest,1.12))
	assert(s.spacing.goals[side][m.identity]==plan.goal)
	s.tick+=1
	b.refill_left=5
	u.element.prepare(s,u)
	assert(not b.mind.exchange.shielding(s,u,b) and b.mind.exchange.taking_over<0)
	assert(s.stand_by(u,side) and plan.partner<0 and not plan.crossing(s,m))
	assert(m.spread_until<s.tick and not u.element.active)
	print("Fold, relief interruption and stand down PASS ",side," ",axis)

func observe(side,axis):
	var q=section(side,axis)
	var s=q[0]
	var u=q[1]
	var m=q[2]
	var b=q[3]
	s.grenades.tiles.clear()
	s.behavior.release(b)
	b.at=O+axis*4.+axis.orthogonal()*3.
	b.prev=b.at
	u.element.movers[b.identity]=s.tick+6
	var plan=m.mind.exchange
	var ammo=m.ammo
	m.lift=.42
	m.barrier=1
	for j in 9:
		s.tick+=1
		b.prev=b.at
		if j>0:b.at+=axis*.13
		plan.attend(s,u,m)
		if j==0:
			assert(not plan.shielding(s,u,m))
		s.contact_system.advance(s,u)
	assert(plan.shielding(s,u,m) and m.lift>=.74)
	assert(m.ammo==ammo and m.mark<0 and m.watching<0 and not m.aim_at.is_finite())
	m.pressure.pinned=true
	assert(not plan.shielding(s,u,m))
	m.pressure.pinned=false
	s.tick+=18
	s.sight.smoke.append({"at":m.at.lerp(b.at,.5),"radius":2.})
	plan.attend(s,u,m)
	assert(not plan.shielding(s,u,m))
	print("Visible crossing raises rifle without acquiring anyone PASS ",side," ",axis)

func fleeting(side,axis):
	var q=section(side,axis)
	var s=q[0]
	var u=q[1]
	var m=q[2]
	var peer=u.people[1]
	var plan=m.mind.exchange
	s.grenades.tiles.clear()
	s.tick+=4
	assert(plan.watch_value(s,u,m)>0.)
	var start=peer.at
	peer.at=O+axis*3.
	s.tick+=3
	assert(plan.watch_value(s,u,m)>=.0 and plan.blind_since==s.tick)
	u.element.relieve(s,u)
	assert(m.settled and m.seat==0)
	peer.at=start
	s.tick+=3
	assert(plan.watch_value(s,u,m)>0. and plan.blind_since<0)
	peer.at=O+axis*3.
	for j in 3:
		s.tick+=3
		plan.watch_value(s,u,m)
	assert(plan.rating<.0)
	print("Transient and sustained obstruction distinguished PASS ",side," ",axis)

# Missing a firing position is a personal retry, not a departure by the team.
func failed_search(side,axis):
	var q=section(side,axis)
	var s=q[0]
	var u=q[1]
	var m=q[2]
	u.path.clear()
	u.aiming=1
	u.shift_after=0
	m.seat_until=0
	s.behavior.taken[2]=true
	s.behavior.adjust(s,u,m,m.at,m.number)
	assert(m.settled and m.seat==0 and m.seat_until>s.tick)
	assert(u.shift_after==0 and u.element.relieving<0)
	print("Unsuccessful query keeps the squad window PASS ",side," ",axis)

func existing_run(side,axis,loaded):
	var q=section(side,axis)
	var s=q[0]
	var u=q[1]
	var m=q[2]
	var b=q[3]
	u.element.guards.erase(m.identity)
	if not loaded:b.refill_left=5
	var choice=s.behavior.Offer.new()
	choice.slot=2
	choice.point=s.behavior.spots[2]
	var ammo=b.ammo
	var rng=s.rng.state
	assert(s.behavior.reserve(s,u,m,choice,Vector2.INF,s.behavior.COVER_BOUND))
	assert(m.seat==2 and not m.settled and s.behavior.spots[m.seat]==choice.point)
	assert(m.spread_until<s.tick and not b.aim_at.is_finite() and b.ammo==ammo and s.rng.state==rng)
	if loaded:
		assert(m.mind.exchange.attached and u.element.relieving==m.identity)
		assert(b.mind.exchange.taking_over==m.identity)
		s.tick+=1
		u.element.prepare(s,u)
		assert(u.element.guards.has(b.identity) and b.mind.exchange.shielding(s,u,b))
		b.pressure.pinned=true
		s.tick+=1
		u.element.prepare(s,u)
		assert(b.mind.exchange.taking_over<0 and not b.mind.exchange.shielding(s,u,b))
		assert(m.seat==2 and m.mind.exchange.crossing(s,m))
		assert(m.mind.explanation(s,u,m).contains("中断"))
	else:
		assert(u.element.relieving<0 and b.mind.exchange.taking_over<0)
	print("Ordered leg retains destination, local support ",loaded," PASS ",side," ",axis)

func covered_arrival(side,axis,mode):
	var q=section(side,axis)
	var s=q[0]
	var u=q[1]
	var m=q[2]
	s.behavior.taken[2]=true
	var size=axis.abs()*.45+axis.orthogonal().abs()*2.1
	var crest=O+axis*6.-axis.orthogonal()*2.5
	s.grenades.add(Rect2(crest-size*.5,size),.88,S.Grenades.STONE)
	u.element.relieve(s,u)
	var ex=m.mind.exchange
	assert(ex.fold and ex.crossing(s,m))
	m.at=ex.goal
	m.prev=m.at
	if mode=="exposed":s.grenades.tiles.clear()
	assert(not u.spread.moving(s,u,m))
	assert(m.seat<0 and not m.settled)
	if mode=="exposed":
		assert(ex.settle_until<0)
	else:
		assert(ex.settle_until>s.tick and not u.element.room(s,u,m))
		assert(u.element.kneeling(s,m))
		var at=m.at
		for j in 5:
			s.tick+=1
			m.sense.remember(u.dest,s.tick)
			u.element.prepare(s,u)
			s.follow(u,m,m.number)
			s.Pose.sample(s,u,m,m.number)
			assert(m.at==at and m.spread_until<s.tick and m.seat<0)
		assert(m.motion.x>.7 and m.motion.y<.08)
		match mode:
			"destroyed":s.grenades.tiles.clear()
			"flank":m.sense.remember(m.at+axis.orthogonal()*60.,s.tick)
			"suppressed":m.pressure.pinned=true
			"stand down":s.stand_by(u,side)
			"time":s.tick=ex.settle_until
		s.tick+=1
		u.element.prepare(s,u)
		assert(ex.settle_until<s.tick)
	print("Real feet and changing protection ",mode," PASS ",side," ",axis)

func active_flank(side,axis):
	var q=section(side,axis)
	var s=q[0]
	var u=q[1]
	var m=q[2]
	var b=q[3]
	# The same flank position can watch but cannot launch a forward
	# movement until the rifle has actually covered this sector.
	s.behavior.release(b)
	var p=O+axis.orthogonal()*4.
	add_slot(s,axis,p)
	place(s,b,p,3,axis)
	s.spacing.prepare(s)
	u.element.relieve(s,u)
	assert(m.settled and m.seat==0)
	m.mind.exchange.next_check=-1
	b.fired=s.tick-1
	b.fired_at=u.dest
	u.element.relieve(s,u)
	assert(m.seat==2 and b.mind.exchange.taking_over==m.identity and not m.mind.exchange.attached)
	print("Only active flank fire covers a forward bound PASS ",side," ",axis)

func interruption(side,axis,visible):
	var q=section(side,axis)
	var s=q[0]
	var u=q[1]
	var m=q[2]
	var b=q[3]
	var e=u.element
	e.relieve(s,u)
	assert(e.relieving==m.identity)
	var guard=u.people[1]
	var spot=O+axis.orthogonal()*4.
	add_slot(s,axis,spot)
	place(s,guard,spot,3,axis)
	b.refill_left=10
	s.tick+=1
	m.prev=m.at
	m.at+=axis*.2
	e.prepare(s,u)
	assert(b.mind.exchange.taking_over<0 and m.mind.exchange.partner<0)
	e.guards[guard.identity]=true
	guard.sense.remember(u.dest,s.tick)
	guard.mind.exchange.next_look=s.tick
	if not visible:s.sight.smoke.append({"at":m.at.lerp(spot,.5),"radius":1.6})
	var ammo=guard.ammo
	guard.mind.exchange.attend(s,u,guard)
	assert((guard.mind.exchange.taking_over==m.identity)==visible)
	assert((m.mind.exchange.partner==guard.identity)==visible)
	assert(guard.mark<0 and not guard.aim_at.is_finite() and guard.ammo==ammo)
	print("Reserve observer needs own view ",visible," PASS ",side," ",axis)

func changing_bearing(side,axis):
	var q=section(side,axis)
	var s=q[0]
	var u=q[1]
	var m=q[2]
	u.element.relieve(s,u)
	var ex=m.mind.exchange
	assert(ex.crossing(s,m))
	var distant=O+axis*235.+axis.orthogonal()*15.
	s.tick+=10
	assert(ex.keep_leg(s,m,distant))
	assert(not ex.keep_leg(s,m,O+axis*11.))
	assert(not ex.keep_leg(s,m,O+axis.orthogonal()*235.))
	m.sense.remember(distant,s.tick)
	assert(not ex.keep_leg(s,m,distant))
	s.behavior.release(m)
	place(s,m,s.behavior.spots[2],2,axis)
	m.settled=false
	assert(not ex.crossing(s,m))
	print("Distant reports, direct observation and stale reservations PASS ",side," ",axis)

func second_bid(side,axis):
	var q=section(side,axis)
	var s=q[0]
	var u=q[1]
	var m=q[2]
	var b=q[3]
	var first=u.people[0]
	add_slot(s,axis,O+axis.orthogonal()*12.)
	place(s,first,s.behavior.spots[3],3,axis)
	first.sense.remember(O-axis*70.,s.tick)
	var ex=first.mind.exchange
	ex.watch(s,first)
	ex.since=s.tick-90
	ex.guarded=s.tick
	s.spacing.prepare(s)
	assert(ex.urgency(s,u,first)>m.mind.exchange.urgency(s,u,m))
	u.element.relieve(s,u)
	assert(ex.next_check>s.tick and first.seat==3 and first.settled)
	assert(m.seat==2 and b.mind.exchange.taking_over==m.identity)
	print("Invalid bid does not block another member PASS ",side," ",axis)

func same_crater(side,axis):
	var q=section(side,axis)
	var s=q[0]
	var u=q[1]
	var m=q[2]
	var p=s.behavior.spots[2]
	var center=O.lerp(p,.5)
	var bowl=Vector3(center.x,center.y,6.)
	s.behavior.pits[0]=bowl
	s.behavior.pits[2]=bowl
	u.aiming=2
	var offer=s.behavior.Offer.new()
	m.mind.exchange.blind_since=s.tick-2
	s.behavior.find_cover(s,u,m,m.at,false,Vector2.INF,false,s.behavior.OVERWATCH,offer)
	assert(offer.slot<0)
	m.mind.exchange.blind_since=s.tick-10
	s.behavior.find_cover(s,u,m,m.at,false,Vector2.INF,false,s.behavior.OVERWATCH,offer)
	assert(offer.slot==2)
	s.grenades.tiles.clear()
	offer=s.behavior.Offer.new()
	s.behavior.find_cover(s,u,m,m.at,false,Vector2.INF,false,s.behavior.OVERWATCH,offer)
	assert(offer.slot<0 and m.seat==0)
	print("No shuffle around a crater without a better lane PASS ",side," ",axis)

func watches_arrival(side,axis):
	var q=section(side,axis)
	var s=q[0]
	var u=q[1]
	var m=q[2]
	var b=q[3]
	var plan=m.mind.exchange
	plan.watching=b.identity
	plan.until=s.tick+11
	plan.next_check=s.tick+25
	plan.next_look=s.tick
	b.refill_left=2
	plan.attend(s,u,m)
	assert(plan.watching==b.identity and plan.next_check>s.tick)
	b.refill_left=0
	s.tick+=6
	plan.attend(s,u,m)
	assert(plan.watching<0 and plan.next_check==s.tick)
	assert(m.settled and m.seat==0 and not m.aim_at.is_finite())
	print("Visible arrival triggers a check only when ready PASS ",side," ",axis)

# No forced guards, no explicit attend call. The replacement has to
# notice the runner during prepare, independently of his scan timer.
func relief_chain(side,axis,mode):
	var q=section(side,axis)
	var s=q[0]
	var u=q[1]
	var m=q[2]
	var b=q[3]
	var e=u.element
	e.relieve(s,u)
	assert(e.relieving==m.identity)
	var h=u.people[1]
	var spot=O+axis.orthogonal()*4.
	if mode.begins_with("rear"):
		spot-=axis*20.
		if mode!="rear silent":
			h.fired=s.tick-3
			h.fired_at=u.dest
	add_slot(s,axis,spot)
	place(s,h,spot,3,axis)
	h.mind.exchange.next_look=s.tick+18
	if mode!="no bearing":h.sense.remember(u.dest,s.tick)
	b.refill_left=9
	m.prev=m.at
	m.at+=axis*.24
	match mode:
		"last round":
			b.refill_left=0
			b.ammo=1
		"smoke","rear smoke":s.sight.smoke.append({"at":h.at.lerp(m.at,.5),"radius":1.6})
		"wall":s.sight.add(Rect2(h.at+axis*4.-Vector2.ONE,Vector2(2.,2.)),.0)
		"friend":u.people[2].at=h.at+h.at.direction_to(u.dest)*1.62
		"turned":h.heading+=PI
		"busy":h.job=7
		"pressure":h.pressure.pinned=true
		"moving":h.prev-=axis*.21
		"empty":h.ammo=0
		"alarm":
			u.contact=false
			u.alert=s.tick
	s.tick+=1
	var ammo=h.ammo
	e.prepare(s,u)
	var take=mode in ["reload","last round","alarm","rear fire"]
	assert((m.mind.exchange.partner==h.identity)==take,mode)
	assert(b.mind.exchange.taking_over<0 and h.mind.exchange.shielding(s,u,h)==take,mode)
	assert(h.mark<0 and not h.aim_at.is_finite() and h.ammo==ammo)
	assert(m.mind.exchange.crossing(s,m) and m.spread_goal==s.behavior.spots[2])
	if take:
		assert(m.mind.exchange.replacements==1 and e.guards.has(h.identity))
		assert(not e.room(s,u,h))
		m.at=m.spread_goal
		m.spread_until=-1
		m.settled=true
		s.tick+=1
		e.prepare(s,u)
		assert(e.relieving==-1 and h.mind.exchange.taking_over==-1 and h.mind.exchange.watching==-1)
	else:
		assert(m.mind.exchange.partner<0)
		# The blocked observer remains in protection. Someone out in
		# the open can still run to safety during a gap.
		if mode=="busy":assert(not e.eligible(s,u,h))
		else:assert(not e.depart(s,u,h,true))
		var i=u.people[4]
		assert(e.depart(s,u,i,true))
	print("Independent replacement ",mode," PASS ",side," ",axis)

func prone_cycle(side,axis):
	var q=section(side,axis)
	var s=q[0]
	var u=q[1]
	var m=q[2]
	var b=q[3]
	u.element.relieve(s,u)
	s.behavior.release(b)
	b.motion.y=1.
	b.kit=S.Roster.LONG
	b.aim_at=u.dest
	b.fired_at=u.dest
	b.fired=s.tick-10
	b.rest=s.tick+7
	b.lift=1.
	b.ammo=2
	s.tick+=1
	u.element.prepare(s,u)
	assert(b.mind.exchange.taking_over==m.identity and b.mind.exchange.shielding(s,u,b))
	b.aim_at=Vector2.INF
	s.tick+=1
	u.element.prepare(s,u)
	assert(m.mind.exchange.partner<0 and b.mind.exchange.taking_over<0)
	print("Prone rifle tracks across bolt cycle, releases after losing aim PASS ",side," ",axis)

func _initialize():
	for side in 2:
		for axis in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
			step(side,axis)
			for reason in ["reloading","one left","ducking","smoke","turned","moving","friend","occupied","direct","defend","manual","danger","aid","fire","clear","full"]:decline(side,axis,reason)
			dip(side,axis)
			observe(side,axis)
			fleeting(side,axis)
			failed_search(side,axis)
			for armed in [false,true]:existing_run(side,axis,armed)
			for mode in ["exposed","destroyed","flank","suppressed","stand down","time"]:covered_arrival(side,axis,mode)
			active_flank(side,axis)
			for visible in [false,true]:interruption(side,axis,visible)
			for mode in ["reload","last round","alarm","rear fire","rear silent","rear smoke","smoke","wall","friend","turned","busy","pressure","moving","empty","no bearing"]:relief_chain(side,axis,mode)
			prone_cycle(side,axis)
			changing_bearing(side,axis)
			second_bid(side,axis)
			same_crater(side,axis)
			watches_arrival(side,axis)
	quit()
