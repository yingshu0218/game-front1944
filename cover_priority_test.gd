extends SceneTree
## Local navigation probes. All movement and firing use the ordinary
## unit update, with known empty terrain and small sets of free places.
const Sim=preload("res://src/simulation.gd")
const Behavior=preload("res://src/behavior.gd")
const HERE=Vector2(-40.,-96.)

func fixture(count=1):
	var s=Sim.new()
	s.rng.seed=13
	s.behavior=Behavior.new()
	var u=s.spawn(0,0,HERE,1)
	u.people.resize(count)
	for i in count:
		var m=u.people[i]
		m.slot=Vector2(0.,(i-(count-1)*.5)*5.)
		m.at=HERE+m.slot
		m.prev=m.at
		m.nerve=1.
		m.stamina=1.
	s.spawn(1,0,Vector2(125.,93.),1).waiting=true
	s.refresh_numbers()
	s.contact_system.prepare(s)
	return s

func wall(s,offset:Vector2):
	var point=HERE+offset
	s.behavior.add(s,point,"石墙旁",{},Vector2.LEFT,Rect2(point+Vector2(.8,-1.8),Vector2(.7,3.6)))

func step(s):
	s.step()
	s.events.clear()

func approach():
	var s=fixture()
	var u=s.units[0]
	var m=u.people[0]
	wall(s,Vector2(5.,2.))
	s.behavior.corner.index_slots(s.behavior)
	assert(s.set_objective([u],HERE+Vector2.RIGHT*32.)==1)
	var order=u.mission
	var visited=false
	for i in 72:
		step(s)
		assert(not u.contact and u.mission==order)
		if m.at.distance_to(s.behavior.spots[0])<.5:visited=true
	assert(visited and m.at.x>HERE.x+10.)
	print("Advance via a sheltered intermediate position without a contact PASS")

func scatter():
	var s=fixture(2)
	var u=s.units[0]
	var b=s.behavior
	u.alert=200
	u.last_focus=HERE+Vector2.RIGHT*60.
	# A much closer side wall leaves both soldiers exposed.
	b.add(s,HERE+Vector2(1.,.0),"石墙旁",{},Vector2.DOWN,Rect2(HERE+Vector2(-1.,-1.5),Vector2(4.,.65)))
	for y in [-2.5,2.5]:wall(s,Vector2(13.,y))
	b.corner.index_slots(b)
	for i in 64:
		step(s)
		for m in u.people:
			assert(m.seat>0 and b.faces(m,u.last_focus))
			if not m.settled:assert(m.fired<s.tick)
		assert(u.people[0].seat!=u.people[1].seat)
	for m in u.people:
		assert(Sim.Default.covered(s,m) and m.at.x>HERE.x+12.)
	print("Separate reservations, advance across the open and reject side cover PASS")

func orders():
	var s=fixture()
	var u=s.units[0]
	var m=u.people[0]
	var b=s.behavior
	wall(s,Vector2(10.,.0))
	wall(s,Vector2(5.,.0))
	b.corner.index_slots(b)
	assert(s.set_objective([u],HERE,0,false,true)==1)
	u.alert=150
	u.last_focus=HERE+Vector2.RIGHT*61.
	b.taken[1]=true
	for i in 18:
		step(s)
		assert(m.seat<0 and u.mission.contains(m.at))
	b.taken.erase(1)
	for i in 42:
		step(s)
		assert(m.seat!=0 and u.mission.contains(m.at))
	assert(m.seat==1 and m.settled)
	assert(s.set_objective([u],HERE-Vector2.RIGHT*5.,0,true)==1)
	assert(m.seat<0 and not b.taken.has(1))
	print("Occupied position, new opening, defence boundary and explicit retask PASS")

func settle():
	var s=fixture()
	var u=s.units[0]
	var m=u.people[0]
	wall(s,Vector2(6.,.0))
	var b=s.behavior
	b.corner.index_slots(b)
	u.contact=true
	u.aiming=2
	m.aim_at=HERE+Vector2.RIGHT*50.
	s.spacing.prepare(s)
	assert(b.choose(s,u,m,m.at,false,Vector2.INF,false,b.OVERWATCH))
	assert(m.seat==0 and not s.Relay.available(m,s.tick))
	b.release(m)
	m.aim_at=HERE+Vector2.RIGHT*50.
	m.cover_for=12
	assert(not b.leave_open_ground(s,u,m))
	m.cover_for=-1
	assert(b.leave_open_ground(s,u,m) and m.seat==0)
	print("Approach before reassignment, throw support and newly seen target PASS")

func _initialize():
	approach()
	scatter()
	orders()
	settle()
	quit()
