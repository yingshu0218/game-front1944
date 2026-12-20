extends SceneTree
const Sim=preload("res://src/simulation.gd")
const Orders=Sim.Orders
const Act=Orders.Action
const Form=Sim.Formation

func decisions():
	var s=Sim.new()
	s.start()
	s.step()
	for side in 2:
		for u in s.groups[side]:
			assert(u.orders.visible(s,u)==(u.kind==s.Roster.INF))
			if u.kind!=s.Roster.INF:continue
			assert(u.orders.issuer==u.people[u.lead].identity)
			var times={}
			for m in u.people:
				var d=m.decision
				assert(d.squad==u.id and d.leader==u.orders.issuer and d.serial==u.orders.serial)
				assert((d.heard==s.tick)==(m==u.people[u.lead]))
				times[d.heard]=true
			assert(times.size()>=3)
	var u=s.groups[0][0]
	var lead=u.people[u.lead]
	var m=u.people[3]
	var d=m.decision
	var state=s.rng.state
	var origin=m.at
	var stamp=u.orders.serial
	u.orders.plan(s,u)
	assert(stamp==u.orders.serial)
	s.tick+=Orders.DISPLAY
	assert(not u.orders.visible(s,u))
	m.at=lead.at+Vector2(1,0)
	u.orders.issue(s,u,lead,Orders.ADVANCE)
	var near=d.heard
	m.at=lead.at+Vector2(17,0)
	u.orders.issue(s,u,lead,Orders.ADVANCE)
	assert(d.heard>near and m.start_at==d.heard and d.scatter_delay(s,m)>0)
	m.at=origin
	m.notice_until=s.tick+1
	assert(d.scatter_delay(s,m)==0)
	m.notice_until=-1
	m.pressure.pinned=true
	d.assess(s,u,m)
	assert(d.action==Act.PROTECT and not d.willing(s,m,true))
	m.pressure.clear()
	m.hand=1
	d.assess(s,u,m)
	assert(d.action==Act.WORK and not d.willing(s,m,true))
	m.hand=0
	m.seat=1
	m.settled=true
	m.refill_left=4
	u.contact=true
	d.assess(s,u,m)
	assert(d.action==Act.RELOAD and d.hold_step(s,u,m) and not d.willing(s,m,true))
	m.refill_left=0
	m.energy=.28
	assert(not d.willing(s,m,false) and d.willing(s,m,true))
	m.energy=1.
	var score=d.bid(m)
	m.ammo=1
	assert(d.bid(m)<score)
	assert(s.rng.state==state)
	print("Independent timing, nearby danger, care, reload, fatigue and ammunition PASS")

func succession():
	var s=Sim.new()
	s.start()
	s.step()
	var u=s.groups[0][0]
	var first=u.people[0]
	var deputy=u.people[1]
	var peer=u.people[4]
	var original=peer.decision.initiative
	first.wounded=30.
	s.refresh_numbers()
	assert(not u.orders.visible(s,u))
	s.tick+=1
	u.orders.plan(s,u)
	assert(u.orders.issuer==deputy.identity and u.orders.visible(s,u) and u.orders.spoken.begins_with("我接替"))
	assert(first.decision.squad<0 and peer.decision.leader==deputy.identity)
	var solo=Form.apply(s,0,[peer.identity],Form.SEPARATE)[0]
	assert(peer.decision.squad<0 and u.orders.issuer<0)
	solo.orders.plan(s,solo)
	assert(not solo.orders.visible(s,solo) and peer.decision.order==Orders.NONE)
	Form.apply(s,0,[peer.identity],Form.RETURN)
	u.orders.plan(s,u)
	assert(peer in u.people and peer.decision.leader==deputy.identity)
	assert(peer.decision.initiative==original)
	assert(s.set_objective([u],u.pos,0,false,true)==1)
	assert(not u.orders.visible(s,u) and peer.decision.squad<0)
	u.orders.plan(s,u)
	assert(u.orders.kind==Orders.DEFEND)
	var stamp=u.orders.serial
	assert(s.set_objective([u],u.pos,0,false,true)==1 and u.orders.serial==stamp)
	assert(s.stand_by(u,0) and peer.decision.order==Orders.NONE)
	print("Succession, separation, regrouping, changed orders and cancellation PASS")

func _initialize():
	decisions()
	succession()
	quit()
