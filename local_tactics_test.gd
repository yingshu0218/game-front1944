extends SceneTree
const S=preload("res://src/simulation.gd")
const Mind=S.Tactics
const Act=S.Orders.Action
const Cmd=S.Assault.Command
const P=Vector2(-40.,-96.)
const THREAT=P+Vector2(24.,0.)

func place(m,p:Vector2):
	m.at=p
	m.prev=p

func individual(s,side,kind,pos):
	var u=s.spawn(side,kind,pos,0)
	u.people.resize(1)
	u.alive=1
	place(u.people[0],pos)
	s.groups[side].append(u)
	return u

func everybody():
	for map in [S.VILLAGE,S.RIDGE]:
		var s=S.new(map)
		s.start()
		s.step()
		var count=0
		for u in s.units:
			for m in u.people:
				assert(m.decision.action!=Act.FREE)
				count+=1
		assert(count==67)
		var m=s.groups[0][1].people[1]
		m.sense.remember(THREAT,s.tick)
		m.sense.buddy=9
		m.sense.heard=P
		m.sense.heard_until=s.tick+10
		var lone=S.Formation.apply(s,0,[m.identity],S.Formation.SEPARATE)[0]
		assert(m.sense.buddy<0 and not m.sense.heard.is_finite() and m.sense.source==THREAT)
		assert(s.stand_by(lone,0))
		s.step()
		assert(m.decision.squad<0 and m.decision.action!=Act.FREE and not lone.orders.visible(s,lone))
		m.pressure.pinned=true
		m.decision.assess(s,lone,m)
		assert(m.decision.action==Act.PROTECT)
		m.pressure.clear()
		m.wounded=20.
		m.decision.assess(s,lone,m)
		assert(m.decision.action==Act.FREE)
		print("Active units, lone actor and separation on map ",map," PASS")

func reports():
	var s=S.new()
	var u=individual(s,0,S.Roster.INF,P)
	var caller=u.people[0]
	var listener=individual(s,0,S.Roster.INF,P+Vector2(8,0)).people[0]
	var other=individual(s,0,S.Roster.AID,P+Vector2(16,0)).people[0]
	s.contact_system.prepare(s)
	s.tick=100
	caller.sense.remember(THREAT,s.tick)
	var before=s.rng.state
	Mind.plan(s)
	assert(not listener.sense.focus(s.tick).is_finite())
	assert(listener.sense.arrive>s.tick and listener.sense.pending==Mind.patch(THREAT))
	var sent=listener.sense.sent
	var receipt=listener.sense.arrive
	for t in range(101,receipt+1):
		s.tick=t
		Mind.plan(s)
		assert(not other.sense.focus(t).is_finite() and s.rng.state==before)
		assert(listener.sense.focus(t).is_finite()==(t==receipt))
	assert(listener.sense.focus(s.tick)==Mind.patch(THREAT) and listener.sense.focus(s.tick)!=THREAT)
	assert(listener.mark<0 and not listener.aim_at.is_finite() and not listener.sense.source.is_finite())
	s.tick=sent+Mind.SHARE_AGE
	Mind.plan(s)
	assert(not listener.sense.focus(s.tick).is_finite() and caller.sense.focus(s.tick)==Mind.patch(THREAT))
	s.tick+=Mind.MEMORY
	Mind.plan(s)
	assert(not caller.sense.focus(s.tick).is_finite())
	caller.pressing=true
	caller.aim_at=THREAT
	caller.observed_at=s.tick-1
	Mind.plan(s)
	assert(not caller.sense.focus(s.tick).is_finite())
	s.sight.add(Rect2(P+Vector2(3.,-2.),Vector2(1.,4.)),.0)
	caller.sense.remember(THREAT,s.tick)
	listener.sense.listen(s,listener,[caller])
	assert(not listener.sense.heard.is_finite())
	print("Local report, no relay chain, no blind aim, expiry and walls PASS")

func partner():
	var s=S.new()
	s.tick=90
	var u=s.spawn(0,S.Roster.INF,P,0)
	u.people.resize(3)
	u.alive=3
	s.groups[0].append(u)
	var helper=u.people[0]
	var runner=u.people[1]
	var other=u.people[2]
	place(helper,P)
	place(runner,P+Vector2(0,3))
	place(other,P+Vector2(0,-4))
	var med=individual(s,0,S.Roster.AID,P+Vector2(-2.,0.)).people[0]
	s.contact_system.prepare(s)
	helper.sense.remember(THREAT,s.tick)
	runner.refill_left=21
	runner.sense.remember(THREAT,s.tick)
	helper.heading=.0
	Mind.plan(s)
	assert(helper.sense.buddy<0 and other.sense.buddy<0,"No volunteer should stop in open ground")
	var id=s.behavior.spots.size()
	s.behavior.add(s,P,"wall",{},Vector2.LEFT,Rect2(P+Vector2(1.,-3.),Vector2(.8,6.)))
	s.behavior.occupy(helper,id,P)
	helper.settled=true
	Mind.plan(s)
	helper.decision.assess(s,u,helper)
	assert(helper.sense.buddy==runner.identity and helper.sense.task==Mind.CHANGING)
	assert(helper.decision.action==Act.ASSIST and helper.decision.hold_step(s,u,helper))
	assert(not helper.decision.willing(s,helper,true))
	assert(helper.sense.sector==Mind.patch(THREAT) and helper.sense.sector!=THREAT)
	assert(s.contact_system.watch_partner(s,u,helper,P,60.)==-1)
	var rival=individual(s,1,S.Roster.INF,THREAT).people[0]
	s.contact_system.prepare(s)
	assert(s.contact_system.watch_partner(s,u,helper,P,60.)==rival.identity)
	assert(s.contact_system.watch_partner(s,u,helper,P,12.)==-1)
	s.sight.add(Rect2(P+Vector2(12.,-2.),Vector2(1.,4.)),.0)
	assert(s.contact_system.watch_partner(s,u,helper,P,60.)==-1)
	runner.refill_left=0
	s.tick+=1
	Mind.plan(s)
	assert(helper.sense.buddy<0 and not helper.sense.sector.is_finite())
	s.tick+=9
	helper.sense.remember(P+Vector2(10.,.0),s.tick)
	med.aid_call=34
	Mind.plan(s)
	assert(helper.sense.buddy==med.identity and helper.sense.task==Mind.RESCUE)
	helper.pressure.pinned=true
	Mind.plan(s)
	assert(helper.sense.buddy<0)
	helper.pressure.clear()
	s.tick+=10
	helper.sense.remember(P+Vector2(10.,.0),s.tick)
	Mind.plan(s)
	assert(helper.sense.buddy==med.identity)
	s.tick=helper.sense.until
	helper.sense.remember(P+Vector2(10.,.0),s.tick)
	Mind.plan(s)
	assert(helper.sense.buddy<0,"Temporary duty has a hard end")
	print("Covered partner, reload, medic, pressure and bounded duration PASS")

func lone_watch():
	var s=S.new()
	var u=individual(s,0,S.Roster.INF,P)
	var m=u.people[0]
	s.tick=105
	u.auto=true
	u.mission=S.AreaOrder.new()
	u.mission.setup(s,THREAT)
	u.link.hold=true
	u.path.append(THREAT)
	s.behavior=preload("res://src/behavior.gd").new()
	s.behavior.add_front(s,P,Vector2.LEFT,"矮墙旁",Rect2(P+Vector2(.85,-4.),Vector2(.7,8.)),{})
	s.behavior.occupy(m,s.behavior.windows.size()/2,P)
	m.settled=true
	m.barrier=1
	m.rise=.0
	m.sense.remember(THREAT,s.tick)
	assert(not u.contact and u.alert<s.tick and m.decision.squad<0)
	for i in 12:
		s.tick+=1
		m.decision.assess(s,u,m)
		s.behavior.Corner.low_pose(s,u,m,0)
		assert(m.decision.action==Act.OBSERVE and m.mark<0)
	assert(s.behavior.Corner.can_show(m))
	m.pressure.pinned=true
	for i in 5:
		s.tick+=1
		m.decision.assess(s,u,m)
		s.behavior.Corner.low_pose(s,u,m,0)
	assert(m.decision.action==Act.PROTECT and not s.behavior.Corner.can_show(m))
	m.pressure.clear()
	u.link.hold=false
	assert(not Mind.lone_watch(s,u,m))
	u.link.hold=true
	u.mission.direct=true
	assert(not Mind.lone_watch(s,u,m))
	print("Lone watch without an officer, suppression and release PASS")

func fire_lane():
	var s=S.new()
	s.tick=75
	var u=individual(s,0,S.Roster.INF,P)
	var m=u.people[0]
	var friend=individual(s,0,S.Roster.AID,P+Vector2(6.,0.)).people[0]
	var target=individual(s,1,S.Roster.INF,THREAT).people[0]
	s.contact_system.prepare(s)
	m.aim_at=THREAT
	m.mark=target.identity
	m.heading=.0
	m.lift=1.
	m.until=s.tick+20
	s.Gear.equip(m,S.Roster.SEMI)
	m.sequence_left=1
	u.auto=false
	var muzzle=P+Vector2(1.4,0.)
	var height=1.4+s.site.ground(P)
	assert(not Cmd.clear_lane(s,u,m,muzzle,height,THREAT,1.2,P))
	friend.motion.y=1.
	assert(Cmd.clear_lane(s,u,m,muzzle,height,THREAT,1.2,P))
	friend.motion.y=.0
	place(friend,P+Vector2(.7,0.))
	assert(not Cmd.clear_lane(s,u,m,muzzle,height,THREAT,1.2,P))
	place(friend,P+Vector2(-1.,0.))
	assert(Cmd.clear_lane(s,u,m,muzzle,height,THREAT,1.2,P))
	place(friend,P+Vector2(6.,0.))
	var ammo=m.ammo
	var state=s.rng.state
	for t in 3:
		s.contact_system.advance(s,u)
		assert(m.sense.blocked==s.tick and m.fired<0 and m.ammo==ammo and m.mark==target.identity)
		assert(s.rng.state==state)
		s.tick+=1
	place(friend,P+Vector2(6.,2.))
	s.contact_system.advance(s,u)
	assert(m.fired==s.tick and m.ammo==ammo-1 and s.contact_system.rounds[0]==1)
	# Reacquire a fresh actor. The released shot may already have put
	# the previous target out of action.
	s.tick+=24
	target=individual(s,1,S.Roster.INF,THREAT+Vector2(3.,.0)).people[0]
	s.contact_system.prepare(s)
	m.aim_at=target.at
	place(friend,P+Vector2(6.,0.))
	m.mark=target.identity
	m.watching=-1
	m.sequence_left=1
	m.ready=s.tick
	m.until=s.tick+20
	for i in 5:
		s.contact_system.advance(s,u)
		s.tick+=1
	assert(m.mark==-1 and m.blocked_aim.has(target.identity) and m.ammo==ammo-1)
	s.tick+=16
	assert(m.sense.needs_lane(s,u,m) and s.contact_system.masked(s,m,target.identity))
	place(friend,P+Vector2(6.,3.))
	s.tick+=3
	assert(not m.sense.needs_lane(s,u,m) and not s.contact_system.masked(s,m,target.identity))
	print("Crossing medic, muzzle clearance, no banked rounds and persistent obstruction PASS")

func medical():
	var s=S.new()
	var u=s.spawn(0,S.Roster.AID,P,3)
	var a=u.people[0]
	var b=u.people[1]
	place(a,P)
	place(b,P+Vector2(0.,2.))
	var pickup=P+Vector2(5.,0.)
	a.pressure.pinned=true
	assert(s.relief.best_helper(s,u,pickup,null)==b)
	assert(s.relief.best_helper(s,u,pickup,b)==a)
	b.aid_call=45
	b.decision.assess(s,u,b)
	assert(b.decision.action==Act.RESPOND)
	b.hand=3
	b.decision.assess(s,u,b)
	assert(b.decision.action==Act.CARRY)
	b.hand=0
	b.aid_call=-1
	b.decision.assess(s,u,b)
	assert(b.decision.action==Act.REAR)
	print("Medic exposure, sole responder, approach, carry and standby PASS")

func stale_report():
	var s=S.new()
	var u=individual(s,0,S.Roster.INF,P)
	var caller=u.people[0]
	var listener=individual(s,0,S.Roster.INF,P+Vector2(0,9)).people[0]
	var stranger=individual(s,0,S.Roster.INF,P+Vector2(0,17)).people[0]
	var host=individual(s,1,S.Roster.INF,P+Vector2(35,1))
	var enemy=host.people[0]
	s.contact_system.prepare(s)
	s.tick=100
	caller.heading=.0
	listener.heading=PI
	stranger.heading=PI
	var rng=s.rng.state
	var snapshot=enemy.at
	caller.sense.remember(snapshot,s.tick,enemy.identity)
	listener.sense.listen(s,listener,[caller])
	var due=listener.sense.arrive
	assert(due>=s.tick+2 and listener.sense.private_track<0)
	enemy.at+=Vector2(19,-4)
	caller.sense.remember(enemy.at,s.tick+1,enemy.identity)
	for t in range(s.tick+1,due+1):
		s.tick=t
		listener.sense.deliver(s,listener)
		assert(listener.sense.focus(t).is_finite()==(t==due))
	assert(listener.sense.focus(due)==Mind.patch(snapshot))
	assert(listener.sense.focus(due)!=Mind.patch(enemy.at) and listener.sense.private_track<0)
	assert(not listener.sense.source.is_finite() and listener.sense.sent==100)
	stranger.sense.listen(s,stranger,[listener])
	assert(stranger.sense.arrive<0)
	var a=listener.sense.uncertainty(s.tick)
	s.tick+=14
	assert(listener.sense.uncertainty(s.tick)>a)
	assert(is_finite(listener.sense.sweep(s,u,listener)) and listener.mark<0)
	assert(s.rng.state==rng)
	listener.sense.forget()
	caller.sense.remember(enemy.at,s.tick,enemy.identity)
	listener.sense.listen(s,listener,[caller])
	assert(listener.sense.arrive>s.tick)
	listener.sense.remember(snapshot,s.tick+1,enemy.identity)
	assert(listener.sense.arrive<0 and listener.sense.focus(s.tick+2)==snapshot)
	print("One-hop delayed snapshot, lost track, growing uncertainty and direct override PASS")

func distant_observer():
	var s=S.new()
	var u=individual(s,0,S.Roster.INF,P)
	var m=u.people[0]
	m.heading=.0
	m.kit=S.Roster.COMPACT
	var enemy=individual(s,1,S.Roster.INF,P+Vector2(124,0)).people[0]
	s.contact_system.prepare(s)
	s.tick=75-m.identity%5
	assert(S.Mind.radius(m)>124. and S.Gear.REACH[m.kit]<124.)
	for i in 9:
		m.sense.observe(s,u,m)
		assert(m.sense.observed==s.tick and not m.sense.searching(s.tick))
		assert(m.sense.private_track==enemy.identity and m.mark<0)
		s.tick+=1
	var original=enemy.at
	s.sight.add(Rect2(P+Vector2(11.,-3.),Vector2(2.,6.)),.0)
	enemy.at+=Vector2(2.,2.)
	m.sense.observe(s,u,m)
	assert(m.sense.source==original and m.sense.private_track<0)
	s.tick+=2
	m.sense.observe(s,u,m)
	assert(m.sense.searching(s.tick) and m.sense.focus(s.tick)==original)
	assert(m.sense.focus(s.tick+Mind.MEMORY)==Vector2.INF)
	print("Beyond weapon reach, optical continuity, immediate wall loss and expiry PASS")

func _initialize():
	stale_report()
	distant_observer()
	everybody()
	reports()
	partner()
	lone_watch()
	fire_lane()
	medical()
	quit()
