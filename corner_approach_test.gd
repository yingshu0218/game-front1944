extends SceneTree
## Exercise the walking solver against a bare, unmarked building in both
## orientations, including an approach with no warning or prior sighting.
const S=preload("res://src/simulation.gd")
const Corner=preload("res://src/cover_corner.gd")
const O=Vector2(-48.,-52.)
class Ground:
	const TITLE="测试"
	const TARGET="目标"
	const SECTIONS=[]
	const ATTACK=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
	var yaw=.0
	func ground(_p):return .0
	func terrain():return {"buildings":[[O.x,O.y,10.,12.]],"turns":{"0":yaw},"trees":[],"shelter":[]}

func field(team:int,yaw:float):
	var ground=Ground.new()
	ground.yaw=yaw
	var s=S.new(918,ground)
	var b=s.behavior
	var normal=(Vector2.LEFT if team==0 else Vector2.RIGHT).rotated(yaw)
	var axis=Vector2.DOWN.rotated(yaw)
	var i=-1
	for id in b.corner.exits:
		if normal.dot(b.normals[id])>.99 and axis.dot(b.spots[id].direction_to(b.corner.exits[id]))>.99:i=id
	assert(i>=0)
	var home=b.spots[i]
	var tip=b.corner.exits[i]
	var origin=home-axis*1.95+normal*.65
	assert(s.valid(origin) and s.walls.clear_leg(s,origin,home))
	var goal=tip+axis*5.
	s.rng.seed=251
	var u=s.spawn(team,S.Roster.INF,origin,0)
	u.people.resize(1)
	s.groups[team].append(u)
	var m=u.people[0]
	m.at=origin
	m.prev=m.at
	m.slot=Vector2(.0,.25)
	m.heading=axis.angle()
	m.face=m.heading
	m.stamina=1.
	m.kit=S.Roster.SEMI if team==0 else S.Roster.LONG
	var other=s.spawn(1-team,S.Roster.INF,tip-normal*30.+axis*.15,0)
	other.people.resize(1)
	other.people[0].at=other.pos
	other.people[0].prev=other.pos
	other.people[0].hp=100.
	other.waiting=true
	s.groups[1-team].append(other)
	s.refresh_numbers()
	s.contact_system.prepare(s)
	assert(s.set_objective([u],origin+axis*38.,team)==1)
	u.path=PackedVector2Array([goal])
	u.link.center=u.pos
	s.tick=50
	s.spacing.prepare(s)
	return [s,u,m,i,axis,goal,other]

func begin(env):
	var s=env[0]
	var u=env[1]
	var m=env[2]
	var i=env[3]
	var b=s.behavior
	var at=m.at
	var rng=s.rng.state
	assert(m.turn.intercept(s,u,m,env[5],env[5])==b.spots[i])
	assert(m.turn.post==i and b.taken.has(i) and m.seat==i and not m.settled)
	assert(m.at==at and s.rng.state==rng and m.sense.private_track<0)
	assert(not s.sight.clear(at,env[6].pos))

func advance(env):
	var s=env[0]
	var u=env[1]
	var m=env[2]
	s.tick+=1
	s.events.clear()
	m.sense.observe(s,u,m)
	s.spacing.prepare(s)
	s.behavior.reconsider(s,u)
	s.follow(u,m,0)
	if m.edge:s.behavior.corner.limit_lean(s,m)
	s.contact_system.prepare(s)
	s.contact_system.advance(s,u)
	assert(m.at.distance_to(m.prev)<.66)
	assert(s.valid(m.at) and s.sight.clear(m.at,m.prev))

func contact(team,yaw):
	var e=field(team,yaw)
	var s=e[0]
	var m=e[2]
	var tip=s.behavior.corner.exits[e[3]]
	var axis=e[4]
	begin(e)
	var order=[]
	for n in 55:
		advance(e)
		if order.is_empty() or order[-1]!=m.edge:order.append(m.edge)
		if m.edge!=Corner.LOOK:assert(m.mark==-1 and m.fired!=s.tick)
		assert((m.at-tip).dot(axis)<.001)
		if m.fired==s.tick:break
	assert(m.fired==s.tick and m.edge==Corner.LOOK and absf(m.peek)>.74)
	assert(order==[Corner.FREE,Corner.TUCKED,Corner.OUT,Corner.LOOK])
	assert(s.sight.clear(Corner.origin(s,m),e[6].pos) and not s.sight.clear(m.at,e[6].pos))
	assert(m.sense.observed==s.tick)
	m.pressure.pinned=true
	m.hide_until=s.tick+16
	for n in 14:
		advance(e)
		if n==0:assert(m.edge==Corner.BACK)
		assert(m.fired!=s.tick and m.seat==e[3])
	assert(m.edge==Corner.TUCKED and m.at.distance_to(s.behavior.spots[e[3]])<.22)
	assert(Corner.screened(s,m,e[6].pos))
	print("Approach, plant, lean, personal sight, shot and protected return ",team," PASS")

func empty(team,yaw):
	var e=field(team,yaw)
	var s=e[0]
	var m=e[2]
	var i=e[3]
	var corner=s.behavior.corner
	e[6].aboard=true
	s.contact_system.prepare(s)
	begin(e)
	var sight=-1
	for n in 48:
		advance(e)
		if m.edge==Corner.LOOK and sight<0:sight=s.tick
		if m.turn.cleared==i:break
		assert((m.at-corner.exits[i]).dot(e[4])<.001)
	assert(sight>=0 and m.sense.sampled>=sight and s.tick-sight>=6)
	assert(m.turn.cleared==i and not s.behavior.taken.has(i) and m.edge==Corner.FREE)
	assert(m.turn.find(s,e[1],m,e[5])!=i and m.mark==-1)
	print("Unseen corner, full observation, release and no repeated check ",team," PASS")

func constraints(team,yaw):
	var e=field(team,yaw)
	var s=e[0]
	var u=e[1]
	var m=e[2]
	var i=e[3]
	var goal=e[5]
	var b=s.behavior
	assert(m.turn.find(s,u,m,m.at+e[4]*.5)==-1)
	assert(m.turn.find(s,u,m,m.at-e[4]*6.)==-1)
	u.mission.defending=true
	assert(m.turn.intercept(s,u,m,goal,goal)==goal and m.seat<0)
	u.mission.defending=false
	u.mission.direct=true
	assert(m.turn.intercept(s,u,m,goal,goal)==goal and m.seat<0)
	u.mission.direct=false
	m.pressure.pinned=true
	assert(m.turn.intercept(s,u,m,goal,goal)==goal and m.seat<0)
	m.pressure.pinned=false
	# A known threat behind the walker is not screened by this face.
	m.notice_until=s.tick+5
	m.notice_origin=m.at+b.normals[i]*9.
	assert(m.turn.intercept(s,u,m,goal,goal)==goal and m.seat<0)
	m.notice_until=-1
	m.relay_role=s.Relay.TRAVEL
	m.relay_point=goal
	begin(e)
	assert(m.relay_point==b.spots[i] and m.relay_role==s.Relay.TRAVEL and not m.settled)
	assert(b.screens(i,b.spots[i],m.shelter_focus))
	assert(not b.cover_focus(s,u,m).is_finite() and m.sense.evidence(s.tick)==s.Tactics.EMPTY)
	assert(s.set_objective([u],m.at-e[4]*7.,team,false,true)==1)
	assert(m.turn.post<0 and m.seat<0 and not b.taken.has(i) and b.corner.reserved.is_empty())
	print("Leg geometry, explicit orders, pressure, relay and reassignment ",team," PASS")

func occupied(team,yaw):
	var e=field(team,yaw)
	var s=e[0]
	var u=e[1]
	var m=e[2]
	var i=e[3]
	var goal=e[5]
	var b=s.behavior
	var guard=s.spawn(team,S.Roster.INF,b.spots[i],1)
	guard.people.resize(1)
	var peer=guard.people[0]
	peer.at=b.spots[i]
	peer.prev=peer.at
	b.occupy(peer,i,peer.at)
	peer.settled=true
	peer.edge=Corner.TUCKED
	s.contact_system.prepare(s)
	s.spacing.prepare(s)
	var p=m.turn.intercept(s,u,m,goal,goal)
	assert(m.seat==-1 and m.turn.shielding==s.tick and p!=goal)
	assert(b.screens(i,p,e[6].pos) and p.distance_to(peer.at)>1.65 and b.taken.size()==1)
	# A delay cannot become a traffic jam or a second claim on the lane.
	s.tick=m.turn.defer_until+1
	assert(m.turn.intercept(s,u,m,goal,goal)==goal and m.seat==-1)
	b.release(peer)
	peer.at=peer.at-e[4]*7.
	s.spacing.prepare(s)
	begin(e)
	print("Occupied lane, sheltered spacing, bounded delay and release ",team," PASS")

func rejoin(team,yaw):
	var e=field(team,yaw)
	var s=e[0]
	var u=e[1]
	var m=e[2]
	# The old threat has expired. The new leg runs across the squad's
	# axis, with a closer but unprotective side wall and a usable post.
	s.behavior=preload("res://src/behavior.gd").new()
	var b=s.behavior
	m.at=O-Vector2(18.,16.)
	m.prev=m.at
	u.pos=m.at
	u.dest=u.pos+Vector2.DOWN*22.
	u.path=PackedVector2Array([u.dest])
	m.shelter_focus=m.at+Vector2.DOWN*35.
	m.shelter_until=s.tick-1
	var point=m.at+Vector2.RIGHT*5.
	b.add(s,m.at+Vector2.RIGHT*3.,"石墙旁",{},Vector2.UP,Rect2(m.at+Vector2(2.,.9),Vector2(2.,.6)))
	b.add(s,point,"石墙旁",{},Vector2.LEFT,Rect2(point+Vector2(.9,-2.),Vector2(.6,4.)))
	b.corner.index_slots(b)
	s.spacing.prepare(s)
	assert(b.choose(s,u,m,point,true,Vector2.INF,false,b.REJOIN))
	assert(m.seat==1 and b.screens(m.seat,point,m.shelter_focus))
	assert(not b.cover_focus(s,u,m).is_finite() and not m.aim_at.is_finite())
	print("Fresh screen direction on lateral rejoin without invented contact ",team," PASS")

func _initialize():
	for team in 2:
		var yaw=.0 if team==0 else -.18
		contact(team,yaw)
		empty(team,yaw)
		constraints(team,yaw)
		occupied(team,yaw)
		rejoin(team,yaw)
	quit()
