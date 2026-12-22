extends SceneTree
## Probe the normal watch, slot ownership, contact and shot eligibility.
const Sim=preload("res://src/simulation.gd")
const Behavior=preload("res://src/behavior.gd")
const Corner=Behavior.Corner
const P=Vector2(-40.,-96.)

func setup(team:int):
	var s=Sim.new()
	var u=s.spawn(team,0,P,1)
	var m=u.people[0]
	u.auto=true
	u.contact=true
	for n in u.people:n.lost=n!=m
	m.at=P
	m.prev=P
	m.heading=.0 if team==0 else PI
	s.refresh_numbers()
	s.contact_system.prepare(s)
	s.spacing.prepare(s)
	s.behavior=Behavior.new()
	var face=Vector2.RIGHT if team==0 else Vector2.LEFT
	var size=Vector2(.7,8.)
	s.behavior.add_front(s,P,-face,"矮墙旁",Rect2(P+face*1.2-size*.5,size),{})
	s.behavior.corner.index_slots(s.behavior)
	var id=s.behavior.windows.size()/2
	s.behavior.occupy(m,id,P)
	m.settled=true
	m.barrier=1
	s.tick=105
	return s

func observe(team:int):
	var s=setup(team)
	var u=s.units[0]
	var m=u.people[0]
	var other=P+Vector2.from_angle(m.heading)*25.
	m.rise=1.
	m.expose_at=1
	m.aim_at=other
	for i in 50:
		s.tick+=1
		Corner.low_pose(s,u,m,0)
		assert(m.rise==1. and m.parapet.pause_until<0)
	m.aim_at=Vector2.INF
	m.shoulder_until=s.tick+12
	for i in 11:
		s.tick+=1
		Corner.low_pose(s,u,m,0)
		assert(m.rise==1.)
	for i in 5:
		s.tick+=1
		Corner.low_pose(s,u,m,0)
	assert(m.rise==.0 and m.parapet.checking and not Corner.can_show(m))
	assert(Corner.screened(s,m,other) and not Corner.screened(s,m,2.*P-other))
	m.rival_pos=P.move_toward(other,4.)
	m.pressure.pinned=true
	for i in 7:
		s.tick+=1
		Corner.low_pose(s,u,m,0)
		assert(m.rise==.0)
	m.pressure.pinned=false
	for i in 16:
		s.tick+=1
		Corner.low_pose(s,u,m,0)
	assert(Corner.can_show(m))
	m.refill_left=10
	for i in 6:
		s.tick+=1
		Corner.low_pose(s,u,m,0)
	assert(m.rise==.0 and not Corner.can_show(m))
	print("Planted aim, pause, flank, pressure and reload ",team," PASS")

func move(team:int):
	var s=setup(team)
	var u=s.units[0]
	var m=u.people[0]
	var b=s.behavior
	var old=m.seat
	var face=b.windows[old].front
	var foe=P-face.normal*24.
	var watch=m.parapet
	watch.checking=true
	watch.pause_until=s.tick+9
	assert(not watch.adjust(s,u,m,foe) and m.seat==old)
	s.tick+=20
	watch.checking=true
	watch.pause_until=s.tick+9
	# A narrow intervening obstruction leaves both flanks open.
	s.sight.add(Rect2(P-face.normal*4.-Vector2(.2,.82),Vector2(.4,1.64)))
	assert(not watch.lane(s,P,foe,old))
	m.refill_left=4
	assert(not watch.adjust(s,u,m,foe))
	m.refill_left=0
	m.aim_at=foe
	assert(not watch.adjust(s,u,m,foe))
	m.aim_at=Vector2.INF
	m.relay_role=s.Relay.SUPPORT
	assert(not watch.adjust(s,u,m,foe))
	m.relay_role=s.Relay.FREE
	u.stance=s.Pose.GROUND
	assert(not watch.adjust(s,u,m,foe))
	u.stance=s.Pose.FREE
	for offset in [-1,1]:
		face.hold(old+offset,P+face.along*offset*1.05,.42)
	assert(not watch.adjust(s,u,m,foe) and m.seat==old)
	face.occupied.erase(old+1)
	s.tick+=22
	watch.checking=true
	watch.pause_until=s.tick+9
	assert(watch.adjust(s,u,m,foe))
	assert(m.seat>old and watch.sliding and not m.settled)
	assert(not face.occupied.has(old) and not b.taken.has(old) and face.occupied.has(m.seat))
	var p=b.spots[m.seat]
	assert(s.spacing.goals[team][m.identity]==p and watch.lane(s,p,foe,m.seat))
	assert(not s.contact_system.eligible(u,m))
	m.at=P.lerp(p,.5)
	assert(Corner.screened(s,m,foe) and not Corner.screened(s,m,2.*P-foe))
	m.at+=2.*face.normal
	assert(not Corner.screened(s,m,foe))
	b.release(m)
	assert(not watch.sliding and not watch.checking and b.taken.is_empty())
	print("Blocked lane, protected move, occupied bays, reservations and interruption ",team," PASS")

func trunk(team:int):
	var s=setup(team)
	var u=s.units[0]
	var m=u.people[0]
	var face=-s.behavior.normals[m.seat]
	m.rival_pos=P+face.rotated(.23)*25.
	assert(m.parapet.shoulder(s,u,m)>0.)
	m.rise=1.
	m.rival_pos=P+face.rotated(-.24)*25.
	assert(m.parapet.shoulder(s,u,m)>0.)
	m.rise=.0
	assert(m.parapet.shoulder(s,u,m)<0.)
	print("Shoulder remains stable until concealed ",team," PASS")

func _initialize():
	for team in 2:
		observe(team)
		move(team)
		trunk(team)
	quit()
