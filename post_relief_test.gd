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

func _initialize():
	for side in 2:
		for axis in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
			step(side,axis)
			for reason in ["reloading","ducking","smoke","turned","moving","friend","occupied","direct","defend","manual","danger","aid","fire","clear","full"]:decline(side,axis,reason)
			dip(side,axis)
			observe(side,axis)
			fleeting(side,axis)
	quit()
