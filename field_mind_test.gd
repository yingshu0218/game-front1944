extends SceneTree
## Exercise the same perception, orders, cover and acquisition functions
## used in a real match. No camera, scripted fights or special map rules.
const S=preload("res://src/simulation.gd")
const Mind=S.Mind
const P=Vector2(-40.,-96.)

func place(m,p:Vector2):
	m.at=p
	m.prev=p

func unit(s,side,p,n=1,kind=S.Roster.INF):
	var u=s.spawn(side,kind,p,0)
	u.people.resize(n)
	u.alive=n
	s.groups[side].append(u)
	for i in n:
		place(u.people[i],p+Vector2.UP*i*4.)
		u.people[i].heading=side*PI
	return u

func everyone():
	for map in [S.VILLAGE,S.RIDGE]:
		var s=S.new(map)
		s.start(194407,S.Opening.DISTANCE)
		var unique={}
		var medics={}
		var clocks={}
		for i in 2:
			s.step()
			for u in s.units:
				for m in u.people:
					assert(m.mind.assessed==s.tick)
					unique[m.mind]=1
					if u.kind==S.Roster.AID:medics[m.mind]=1
					clocks[m.mind.review]=1
		assert(unique.size()==67 and medics.size()==4 and clocks.size()>1)
		print("Map ",map," independent minds ",unique.size()," medics ",medics.size()," review clocks ",clocks.size()," PASS")

func screening():
	var s=S.new()
	s.tick=100
	var a=unit(s,0,P,2)
	var witness=a.people[0]
	var isolated=a.people[1]
	var enemy=unit(s,1,P+Vector2(24,0)).people[0]
	s.contact_system.prepare(s)
	s.sight.add(Rect2(P+Vector2(-2,-3),Vector2(20,1)),.0)
	assert(s.sight.clear(witness.at,enemy.at) and not s.sight.clear(isolated.at,enemy.at))
	assert(not s.sight.clear(witness.at,isolated.at))
	S.Coordination.survey(s)
	assert(witness.rival==enemy.identity and isolated.rival<0)
	a.link.reported=S.Tactics.patch(enemy.at)
	a.contact=true
	a.alert=s.tick+25
	a.last_focus=enemy.at
	a.last_caller=witness.identity
	witness.observed_at=s.tick-1
	var before=s.rng.state
	S.Tactics.plan(s)
	assert(s.rng.state==before)
	assert(witness.sense.source==enemy.at and not isolated.mind.bearing(isolated,s.tick).is_finite())
	assert(not s.behavior.cover_focus(s,a,isolated).is_finite())
	s.contact_system.advance(s,a)
	assert(isolated.mark<0 and not isolated.aim_at.is_finite())
	place(isolated,P+Vector2(4,1))
	isolated.next_scan=s.tick
	s.tick+=1
	S.Coordination.survey(s)
	S.Tactics.plan(s)
	s.contact_system.advance(s,a)
	assert(isolated.mark==enemy.identity and isolated.aim_at==enemy.at)
	var seen=isolated.observed_at
	place(enemy,P+Vector2(10,-6))
	s.tick+=1
	s.contact_system.update_focus(s,a,isolated,1,true,80.)
	assert(isolated.observed_at<seen and isolated.mark<0 and not isolated.aim_at.is_finite())
	print("Wall isolates a squadmate, visual reacquisition and immediate loss of track PASS")

func auditory():
	var s=S.new()
	s.tick=40
	var a=unit(s,0,P)
	var m=a.people[0]
	var source=unit(s,1,P+Vector2(-21,-3))
	var enemy=source.people[0]
	s.contact_system.prepare(s)
	enemy.fired=s.tick-1
	S.Coordination.survey(s)
	S.Tactics.plan(s)
	var cue=m.mind.bearing(m,s.tick)
	assert(cue.is_finite() and cue!=enemy.at and is_equal_approx(m.at.distance_to(cue),30.))
	assert(not m.sense.source.is_finite() and m.rival<0 and not m.aim_at.is_finite())
	a.link.reported=S.Tactics.patch(enemy.at)
	s.contact_system.advance(s,a)
	assert(m.mark<0 and m.watching<0)
	source.pos=Vector2(200,100)
	m.heading=m.at.angle_to_point(cue)
	var pick=s.contact_system.find_infantry(s,0,P,50.,0,null,Vector2.ZERO,m)
	assert(pick==enemy.identity)
	s.tick=m.mind.sound_until
	S.Tactics.plan(s)
	assert(not m.mind.bearing(m,s.tick).is_finite())
	print("Hearing gives direction, no rear lock, no marker dependence and finite memory PASS")

func willingness():
	var s=S.new()
	s.tick=120
	var u=unit(s,0,P,2)
	var m=u.people[0]
	var peer=u.people[1]
	m.decision.order=S.Orders.BOUND
	m.decision.squad=u.id
	m.ammo=s.Gear.CAPACITY[m.kit]
	m.energy=1.
	m.mind.think(s,u,m)
	var normal=m.decision.bid(m)
	peer.fired=s.tick
	peer.fired_at=P+Vector2.RIGHT*32.
	s.tick+=4
	m.mind.think(s,u,m)
	assert(m.mind.covered_by_peer and m.decision.bid(m)>normal)
	var supported=m.decision.bid(m)
	m.ammo=1
	s.tick+=4
	m.mind.think(s,u,m)
	assert(m.decision.bid(m)<supported)
	peer.refill_left=8
	s.tick+=4
	m.mind.think(s,u,m)
	assert(not m.mind.covered_by_peer and m.mind.nearby_help and m.decision.bid(m)<normal)
	place(peer,P+Vector2.RIGHT*22.)
	s.tick+=4
	m.mind.think(s,u,m)
	assert(not m.mind.nearby_help)
	m.pressure.pinned=true
	m.mind.think(s,u,m)
	assert(m.mind.intent==Mind.AVOID and not m.decision.willing(s,m,true))
	print("Same instruction, different bids with local support, distance, ammunition and danger PASS")

func recover():
	var s=S.new()
	var u=unit(s,0,P)
	s.behavior=preload("res://src/behavior.gd").new()
	s.tick=130
	var m=u.people[0]
	m.energy=.18
	m.pressure.value=59.
	m.sense.remember(P+Vector2(28,0),s.tick)
	m.mind.think(s,u,m)
	assert(m.mind.intent==Mind.SHELTER and not m.mind.resting(s,u,m))
	s.behavior.add(s,P,"石墙旁",{},Vector2.LEFT,Rect2(P+Vector2(.8,-2.),Vector2(.7,4.)))
	s.behavior.occupy(m,0,P)
	m.settled=true
	s.tick+=5
	m.mind.think(s,u,m)
	m.decision.assess(s,u,m)
	assert(m.mind.resting(s,u,m) and m.decision.action==S.Orders.Action.RECOVER)
	var end=m.mind.rest_until
	assert(end<=s.tick+14 and end>=s.tick+6)
	s.behavior.release(m)
	s.tick+=1
	m.mind.think(s,u,m)
	assert(not m.mind.resting(s,u,m) and m.mind.intent==Mind.SHELTER)
	print("Recovery only under actual cover and immediate cancellation in the open PASS")

func medical():
	var s=S.new()
	s.tick=13
	var aid=unit(s,0,P,1,S.Roster.AID)
	var m=aid.people[0]
	var team=unit(s,0,P+Vector2.LEFT*32.,2)
	var p=team.people[0]
	var witness=team.people[1]
	p.wounded=12.
	witness.pressure.pinned=true
	assert(not S.AidFollow.knows_patient(s,m,p,team))
	witness.pressure.pinned=false
	assert(S.AidFollow.knows_patient(s,m,p,team))
	place(witness,P+Vector2(0,6))
	assert(not S.AidFollow.knows_patient(s,m,p,team))
	m.heading=PI
	assert(S.AidFollow.knows_patient(s,m,p,team))
	print("Medic needs proximity, personal sight or a local witness PASS")

func _initialize():
	everyone()
	screening()
	auditory()
	willingness()
	recover()
	medical()
	print("Personal field decisions PASS")
	quit()
