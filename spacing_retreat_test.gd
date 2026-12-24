extends SceneTree
## Isolated unit decisions, independent of the battleground or objective.
const Sim=preload("res://src/simulation.gd")
const Behavior=preload("res://src/behavior.gd")
const Link=Sim.Coordination
const P=Vector2(-40.,-96.)

func section(s,team:int,count:int):
	var u=s.spawn(team,0,P,s.units.size())
	u.people.resize(count)
	u.auto=true
	u.contact=true
	u.look=.0 if team==0 else PI
	u.last_focus=P+Vector2.from_angle(u.look)*50.
	for m in u.people:
		m.at=P
		m.prev=P
		m.aim_at=u.last_focus
	s.refresh_numbers()
	s.contact_system.prepare(s)
	return u

func wall(s,p:Vector2,dir:Vector2,length:float):
	var size=Vector2(.7,length)
	s.behavior.add_front(s,p,-dir,"石墙旁",Rect2(p+dir*1.2-size*.5,size),{})

func reservations(team:int):
	var s=Sim.new()
	s.behavior=Behavior.new()
	var b=s.behavior
	var u=section(s,team,3)
	var v=section(s,team,1)
	var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
	var p=P+dir*4.
	wall(s,p,dir,4.15)
	wall(s,p+Vector2.DOWN*7.,dir,4.15)
	b.corner.index_slots(b)
	s.spacing.prepare(s)
	var positions=[]
	for m in [u.people[0],u.people[1],v.people[0]]:
		var unit=v if m==v.people[0] else u
		var preview=b.preview(s,unit,m,P)
		assert(m.seat<0 and preview.is_finite() and b.choose(s,unit,m,P))
		assert(b.spots[m.seat]==preview and m.at==P)
		for q in positions:assert(q.distance_to(preview)>=b.Front.POST_GAP-.001)
		positions.append(preview)
	assert(absf(positions[0].y-p.y)<2. and absf(positions[1].y-p.y)<2.)
	assert(positions[2].y>p.y+4.)
	# A third man cannot squeeze between the incoming pair, even
	# before their feet reach the face. Emergency shelter remains usable.
	var third=u.people[2]
	assert(b.choose(s,u,third,P,false,u.last_focus))
	assert(absf(b.spots[third.seat].y-p.y)<2.)
	# Intent reserves a firing interval. Passing feet only need
	# physical space and still affect which side the soldier prefers.
	var runner=v.people[0]
	var check=P-dir*10.
	s.spacing.feet[team][runner.identity]=check+Vector2.DOWN*1.3
	var gap=b.Front.POST_GAP**2
	assert(s.spacing.room(team,third.identity,check,false,.39,gap)>.0)
	assert(s.spacing.room(team,third.identity,check+Vector2.DOWN,false,.39,gap)<.0)
	s.spacing.claim(team,runner.identity,check+Vector2.DOWN*1.3)
	assert(s.spacing.room(team,third.identity,check,false,.39,gap)<.0)
	print("Claims precede feet, neighbouring cover and emergency access ",team," PASS")

func posted(s,m,p:Vector2):
	var b=s.behavior
	for id in b.windows:
		var w=b.windows[id]
		var x=(p-w.front.center).dot(w.front.along)
		if x<w.lo or x>=w.hi:continue
		b.occupy(m,id,p)
		m.at=p
		m.prev=p
		m.settled=true
		m.barrier=1
		return
	assert(false)

func reopen(team:int):
	var s=Sim.new()
	s.behavior=Behavior.new()
	var b=s.behavior
	var u=section(s,team,2)
	var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
	wall(s,P,dir,9.)
	b.corner.index_slots(b)
	var a=u.people[0]
	var peer=u.people[1]
	posted(s,a,P)
	posted(s,peer,P+Vector2.DOWN*1.02)
	var old=a.seat
	var other=peer.seat
	var focus=u.last_focus
	s.tick=100
	s.spacing.prepare(s)
	for dt in [0,10,20,30]:
		s.tick=100+dt
		if dt==20:a.fired=s.tick
		if dt==30:a.pressure.add(s.tick,41.)
		assert(not a.parapet.adjust(s,u,a,focus) and a.seat==old)
	a.pressure.clear()
	s.tick+=10
	assert(a.parapet.adjust(s,u,a,focus))
	var dest=b.spots[a.seat]
	assert(a.parapet.sliding and dest.distance_to(peer.at)>=b.Front.POST_GAP)
	assert(not b.taken.has(old) and s.spacing.goals[team][a.identity]==dest)
	assert(b.screens(a.seat,dest,focus) and peer.seat==other)
	assert(s.spacing.close_post(team,peer.identity,peer.at)==-1)
	assert(not peer.parapet.adjust(s,u,peer,focus))
	peer.rival_pos=peer.at+dir*8.
	assert(Link.limit_step(s,u,peer,peer.at).is_equal_approx(peer.at))
	peer.rival_pos=peer.at-dir*8.
	assert((Link.limit_step(s,u,peer,peer.at)-peer.at).dot(dir)>.0)
	print("Staggered shift, preserved screen and exposed fallback ",team," PASS")

func three_abreast(team:int):
	var s=Sim.new()
	s.behavior=Behavior.new()
	var b=s.behavior
	var u=section(s,team,3)
	var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
	wall(s,P,dir,5.7)
	b.corner.index_slots(b)
	var center=u.people[0]
	var outer=u.people[1]
	var other=u.people[2]
	posted(s,center,P)
	posted(s,outer,P+Vector2.UP*1.9)
	posted(s,other,P+Vector2.DOWN*1.9)
	s.tick=100
	s.spacing.prepare(s)
	var old=outer.at
	var middle=center.seat
	var focus=u.last_focus
	assert(s.spacing.close_post(team,center.identity,P)<0)
	assert(s.spacing.close_post(team,outer.identity,old)==center.identity)
	for m in u.people:assert(not m.parapet.adjust(s,u,m,focus))
	s.tick+=20
	outer.pressure.add(s.tick,41.)
	assert(not outer.parapet.adjust(s,u,outer,focus))
	outer.pressure.clear()
	s.tick+=8
	assert(outer.parapet.adjust(s,u,outer,focus))
	var q=b.spots[outer.seat]
	assert(outer.at==old and not outer.settled and outer.parapet.sliding)
	assert(old.distance_to(q)<.7 and q.distance_squared_to(P)>=s.spacing.GROUP_SQ)
	assert(b.screens(outer.seat,q,focus) and b.taken.size()==3)
	assert(center.seat==middle and center.at==P and s.spacing.goals[team][outer.identity]==q)
	assert(s.spacing.close_post(team,other.identity,other.at)<0)
	assert(not other.parapet.adjust(s,u,other,focus))
	print("One end opens a screened interval after a lull ",team," PASS")

func middle_gap(team:int):
	var s=Sim.new()
	s.behavior=Behavior.new()
	var b=s.behavior
	var u=section(s,team,4)
	var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
	wall(s,P,dir,8.6)
	b.corner.index_slots(b)
	var man=u.people[1]
	posted(s,man,P)
	posted(s,u.people[0],P+Vector2.UP*1.85)
	posted(s,u.people[2],P+Vector2.UP*3.75)
	posted(s,u.people[3],P+Vector2.DOWN*2.65)
	s.tick=100
	s.spacing.prepare(s)
	assert(not man.parapet.adjust(s,u,man,u.last_focus))
	# The far edge of this interval would squeeze the man on the right.
	# A protected half-step leaves both neighbours room to go prone.
	s.tick+=35
	assert(man.parapet.adjust(s,u,man,u.last_focus))
	var place=b.spots[man.seat]
	assert(man.at==P and man.parapet.sliding and b.screens(man.seat,place,u.last_focus))
	assert(s.spacing.room(team,man.identity,place)>=s.spacing.GROUP_SQ)
	assert(place.distance_to(P)<.56 and place.distance_to(P)>=.24)
	assert(b.taken.size()==4)
	print("Room inside a continuous interval, no neighbour displaced ",team," PASS")

func incoming_pair(team:int):
	var s=Sim.new()
	s.behavior=Behavior.new()
	var b=s.behavior
	var u=section(s,team,1)
	var other=section(s,team,2)
	var m=u.people[0]
	var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
	var close=P+dir*4.
	var wide=P+dir*7.
	for p in [close,wide]:
		wall(s,p,dir,1.08)
	b.corner.index_slots(b)
	s.spacing.prepare(s)
	for i in 2:
		s.spacing.claim(team,other.people[i].identity,close+Vector2.DOWN*1.95*(i+1))
	assert(s.spacing.group_peer(s.spacing.goals[team],m.identity,close)>=0)
	assert(s.spacing.close_post(team,m.identity,close)<0)
	assert(is_equal_approx(b.preview(s,u,m,P).x,wide.x))
	# If that second wall fills, use the legal screened interval.
	for id in b.windows:
		if b.windows[id].front.center==wide:b.taken[id]=true
	assert(b.choose(s,u,m,P) and b.windows[m.seat].front.center==close)
	print("Prefer a second screen to extending another squad's incoming pair ",team," PASS")

func handoff(team:int):
	var s=Sim.new()
	s.behavior=Behavior.new()
	var u=section(s,team,6)
	var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
	s.groups[team].append(u)
	assert(s.set_objective([u],P+dir*45.,team)==1)
	wall(s,P,dir,6.)
	wall(s,P+dir*5.,dir,16.)
	s.behavior.corner.index_slots(s.behavior)
	s.tick=100
	u.contact=true
	u.last_focus=P+dir*50.
	for i in 6:
		var m=u.people[i]
		s.Gear.equip(m,s.Roster.SEMI if team==0 else s.Roster.LONG)
		m.relay_role=s.Relay.SUPPORT
		m.aim_at=u.last_focus
		if i<2:posted(s,m,P+Vector2.DOWN*i)
		else:
			m.at=P+Vector2.DOWN*[-6.,-3.,3.,6.][i-2]
			m.prev=m.at
	var anchor=u.people[5]
	anchor.fired=s.tick
	anchor.mark=99
	s.spacing.prepare(s)
	var chosen=u.relay.select_movers(s,u,u.people,true)
	assert(chosen.size()==2 and not chosen.has(anchor))
	assert(chosen.has(u.people[0])!=chosen.has(u.people[1]))
	assert(u.people[0].settled and u.people[1].settled)
	print("Handoff keeps one close neighbour and the strongest shooter ",team," PASS")

func crisis(team:int):
	var s=Sim.new()
	var u=section(s,team,6)
	for i in 3:u.people[i].wounded=25.
	s.refresh_numbers()
	u.morale=27.
	for t in range(100,151):
		s.tick=t
		u.shock=t+2
		for i in range(3,6):u.people[i].fired=t
		assert(not Link.should_withdraw(s,u))
	u.morale=6.
	for t in range(151,171):
		s.tick=t
		for i in range(3,6):u.people[i].pressure.add(t,44.)
		assert(not Link.should_withdraw(s,u))
	for i in range(3,6):u.people[i].pressure.clear()
	s.tick=171
	assert(not Link.should_withdraw(s,u) and u.crisis_since<0)
	for t in range(180,204):
		s.tick=t
		for i in range(3,6):u.people[i].pressure.add(t,44.)
		assert(not Link.should_withdraw(s,u))
	s.tick=204
	assert(Link.should_withdraw(s,u))
	s.march(u)
	assert(u.retreat>0. and u.order=="重整")
	u.retreat=.0
	u.morale=5.
	for t in range(275,350):
		s.tick=t
		u.shock=t+2
		assert(not Link.should_withdraw(s,u))
	s.tick=u.retreat_after+1
	u.shock=0
	assert(not Link.should_withdraw(s,u) and u.crisis_since<0)
	s.route(u,P+Vector2.LEFT*3.,"撤回",true)
	assert(u.order=="撤回" and not u.path.is_empty())
	print("Effective fire, transient pressure, collapse, cooldown and explicit order ",team," PASS")

func survivors(team:int):
	var s=Sim.new()
	var u=section(s,team,6)
	for i in 4:u.people[i].lost=true
	s.refresh_numbers()
	u.morale=23.
	for t in range(100,150):
		s.tick=t
		u.shock=t+2
		u.people[4].fired=t
		assert(not Link.should_withdraw(s,u))
	# One old impact cannot sustain a crisis after return fire ends.
	for t in range(150,200):
		s.tick=t
		assert(not Link.should_withdraw(s,u))
	assert(u.crisis_since<0)
	for t in range(200,241):
		s.tick=t
		u.people[5].pressure.add(t,1.)
		assert(Link.should_withdraw(s,u)==(t==240))
	print("Isolated survivors hold while effective, withdraw under sustained fire ",team," PASS")

func _initialize():
	for team in 2:
		reservations(team)
		reopen(team)
		three_abreast(team)
		middle_gap(team)
		incoming_pair(team)
		handoff(team)
		crisis(team)
		survivors(team)
	quit()
