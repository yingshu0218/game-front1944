extends SceneTree
const Sim=preload("res://src/simulation.gd")
const Pressure=Sim.Suppression
const P=Vector2(-40.,-96.)

func locality():
	var s=Sim.new()
	var u=s.spawn(0,0,P,0)
	u.people.resize(2)
	var m=u.people[0]
	var peer=u.people[1]
	m.nerve=1.
	m.at=P
	peer.at=P+Vector2(0.,4.)
	s.refresh_numbers()
	var origin=P+Vector2(18.,0.)
	var end=P+Vector2(.25,0.)
	var state=s.rng.state
	s.reflex.notice(s,origin,end,0,false)
	s.reflex.notice(s,origin,P+Vector2(4.,0.),1,false)
	assert(m.pressure.value==.0)
	var pass_by=P+Vector2(.0,.2)
	s.reflex.notice(s,pass_by+Vector2(6.,.0),pass_by-Vector2(6.,.0),1,false)
	assert(m.pressure.value>0. and m.pressure.value<Pressure.ALERT)
	for i in 10:s.reflex.notice(s,origin,end,1,false)
	assert(m.pressure.value==Pressure.MAX_IMPULSE and not m.pressure.pinned)
	assert(m.pressure.caption()=="受压")
	for i in 4:
		s.tick+=1
		s.reflex.notice(s,origin,end,1,false)
	assert(m.pressure.pinned and m.pressure.value==100.)
	assert(m.hp==1. and peer.pressure.value==.0 and state==s.rng.state)
	assert(not s.contact_system.eligible(u,m) and not Sim.Relay.available(m,s.tick))
	var report=Pressure.group(u)
	assert(report.count==2 and report.average==50. and report.pinned==1)
	m.pressure.clear()
	s.sight.add(Rect2(P+Vector2(.10,-3.),Vector2(.10,6.)))
	s.reflex.notice(s,origin,end,1,true)
	assert(m.pressure.value==.0)
	print("Near misses, friendly fire, occlusion, local impulse cap and squad mean PASS")

func protection():
	var s=Sim.new()
	var u=s.spawn(0,0,P,0)
	var m=u.people[0]
	m.at=P
	m.nerve=1.
	var b=s.behavior
	b.add(s,P,"石墙旁",{},Vector2.LEFT,Rect2(P+Vector2(.8,-3.),Vector2(.6,6.)))
	m.seat=b.spots.size()-1
	m.settled=true
	var source=P+Vector2(12.,.0)
	m.notice_origin=source
	var safe=m.pressure
	safe.incoming(s,u,m,source,1.)
	var exposed=Pressure.new()
	exposed.incoming(s,u,m,P+Vector2(0.,12.),1.)
	assert(safe.value<exposed.value)
	safe.clear()
	exposed.clear()
	for t in 3:
		safe.add(t,40.)
		exposed.add(t,40.)
	var released=false
	for t in range(3,60):
		s.tick=t
		# Expired immediate warnings must not invalidate actual cover.
		m.notice_origin=source
		safe.recover(s,u,m)
		m.notice_origin=P+Vector2(0.,12.)
		exposed.recover(s,u,m)
		assert(safe.value<=exposed.value)
		assert(safe.pinned==(safe.value>Pressure.RELEASE))
		if not safe.pinned and exposed.pinned:released=true
	assert(released and safe.value==.0 and exposed.value==.0)
	assert(safe.caption()=="稳定" and safe.reading()==0)
	print("Directional shelter, distinct entry and release thresholds, full recovery PASS")

func ownership():
	var s=Sim.new()
	s.start()
	var u=s.groups[0][0]
	var m=u.people[1]
	m.nerve=1.
	s.apply_pressure(u,m,.15,false)
	var hit=m.pressure.value
	assert(hit>0. and not m.pressure.pinned)
	s.tick+=1
	s.apply_pressure(u,m,.1,false,.4,false,.43,true)
	assert(m.pressure.value>hit)
	s.tick+=1
	m.pressure.add(s.tick,22.)
	var old=m.pressure.value
	var squad=s.Formation.apply(s,0,[m.identity],s.Formation.SEPARATE)[0]
	assert(Pressure.group(squad).average==old and Pressure.group(squad).pinned==1)
	assert(Pressure.group(u).pinned==0)
	s.Formation.apply(s,0,[m.identity],s.Formation.RETURN)
	assert(Pressure.group(u).pinned==1 and m.pressure.value==old)
	s.apply_pressure(u,m,10.,false)
	assert(m.pressure.value==.0 and not m.pressure.pinned)
	assert(Pressure.group(u).count==u.people.size()-1)
	print("Impact, blast, split, return and casualty exclusion PASS")

func encounter():
	var s=Sim.new()
	s.start()
	var held={}
	var resumed={}
	var independent=false
	for t in 600:
		s.step()
		s.events.clear()
		for u in s.units:
			if u.kind!=Sim.Roster.INF:continue
			var firing=false
			var pinned=false
			for m in u.people:
				if not Pressure.active(m):continue
				if m.pressure.pinned:
					pinned=true
					held[m.identity]=s.tick
					# An impact may occur after this actor already fired.
					if m.hit_tick!=s.tick:assert(m.fired!=s.tick)
				elif m.fired==s.tick:
					firing=true
					if held.has(m.identity):resumed[m.identity]=true
			if firing and pinned:independent=true
	assert(independent and not resumed.is_empty())
	print("Live encounter, independent fire and return to fire PASS")

func _initialize():
	locality()
	protection()
	ownership()
	encounter()
	quit()
