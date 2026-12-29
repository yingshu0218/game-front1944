extends SceneTree
## Isolate the eye, the gun and the emergency move at the same post.
const Sim=preload("res://src/simulation.gd")
const Behavior=preload("res://src/behavior.gd")
const Vision=preload("res://src/field_vision.gd")
const Ranks=preload("res://src/ranks.gd")
const Corner=Behavior.Corner
const P=Vector2(-40.,-96.)

func actor(s,team,p):
	var u=s.spawn(team,Sim.Roster.INF,p,1)
	u.people.resize(1)
	u.auto=true
	u.contact=true
	u.alive=1
	s.groups[team].append(u)
	var m=u.people[0]
	m.at=p
	m.prev=p
	m.heading=PI*team
	return m

func setup(team):
	var s=Sim.new()
	s.tick=105
	var m=actor(s,team,P)
	var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
	actor(s,1-team,P+dir*35.)
	s.refresh_numbers()
	s.contact_system.prepare(s)
	s.spacing.prepare(s)
	s.behavior=Behavior.new()
	var size=Vector2(.7,9.)
	s.behavior.add_front(s,P,-dir,"矮墙旁",Rect2(P+dir*1.2-size*.5,size),{})
	s.behavior.corner.index_slots(s.behavior)
	s.behavior.occupy(m,s.behavior.windows.size()/2,P)
	m.settled=true
	m.barrier=1
	m.motion.x=1.
	return s

func peek(team):
	var s=setup(team)
	var u=s.units[0]
	var m=u.people[0]
	var n=s.units[1].people[0]
	var v=Vision.new()
	var state=s.rng.state
	var mark=Vector2i(n.at+Vision.OFFSET)
	v.limit_to(m.identity,-1)
	v.update(s,team)
	assert(Corner.screened(s,m,n.at))
	assert(not v.sees(1-team,n) and v.mask().get_pixelv(mark).r<.01)
	assert(Sim.Mind.can_look(s,m,P,P+Vector2.DOWN*3.))
	s.Coordination.survey(s)
	assert(m.rival<0 and n.rival<0)
	m.sense.remember(n.at,s.tick-1,n.identity)
	n.at.y+=1.
	m.sense.observe(s,u,m)
	assert(m.sense.observed==s.tick-1 and m.sense.private_track<0)
	assert(s.contact_system.find_infantry(s,team,P,80.,0,null,Vector2.ZERO,m)<0)
	m.pressure.last=s.tick-12
	for i in 8:
		s.tick+=1
		Corner.low_pose(s,u,m,0)
		m.parapet.sample(s,u,m)
		if m.rise>=m.parapet.GLIMPSE:break
	assert(m.parapet.probing and m.rise>Corner.EYE_LINE)
	assert(not s.contact_system.eligible(u,m) and m.parapet.reaction.y>.5)
	v.update(s,team)
	assert(v.sees(1-team,n) and v.mask().get_pixelv(mark).r>.99)
	var ammo=m.ammo
	s.contact_system.advance(s,u)
	assert(m.mark<0 and m.ammo==ammo)
	s.tick+=1
	m.sense.observe(s,u,m)
	assert(m.sense.observed==s.tick and m.sense.source==n.at)
	Corner.low_pose(s,u,m,0)
	assert(not m.parapet.probing and Corner.can_show(m))
	assert(m.ammo==ammo and state==s.rng.state)
	s.contact_system.advance(s,u)
	assert(m.mark==n.identity and m.ready>s.tick and m.ammo==ammo)
	# A hit on the post precedes the next shot. Do not track a moving
	# target through the screen, even while the stock is still up.
	m.hide_until=s.tick+12
	for i in 4:
		s.tick+=1
		Corner.low_pose(s,u,m,0)
		s.contact_system.advance(s,u)
		m.parapet.sample(s,u,m)
	assert(m.mark<0 and m.ammo==ammo and m.rise==.0 and m.parapet.reaction.x>.5)
	v.update(s,team)
	var dim=v.mask().get_pixelv(mark).r
	assert(not v.sees(1-team,n) and dim>.36 and dim<.5)
	var t=m.sense.observed
	n.at.y+=.5
	for i in 5:
		s.tick+=1
		m.sense.observe(s,u,m)
	assert(m.sense.observed==t and m.sense.source!=n.at)
	print("Directional cover, peek before aim, live fog and broken lock ",team," PASS")

func caution(team):
	var s=setup(team)
	var u=s.units[0]
	var m=u.people[0]
	var b=s.behavior
	var n=s.units[1].people[0]
	m.pressure.last=s.tick-12
	m.notice_until=s.tick+24
	m.notice_origin=n.at
	n.at.y+=300.
	var saw=false
	for i in 15:
		s.tick+=1
		m.sense.observe(s,u,m)
		Corner.low_pose(s,u,m,0)
		assert(not Corner.can_show(m) and m.mark<0)
		if m.rise>Corner.EYE_LINE:saw=true
		if saw and m.rise==.0:break
	assert(saw and m.parapet.checking and m.parapet.pause_until>s.tick)
	var peer=Sim.Trooper.new()
	u.people.append(peer)
	peer.at=m.at+Vector2.DOWN*3.
	peer.seat=m.seat+3
	peer.settled=true
	peer.parapet.probing=true
	assert(not m.parapet.begin_check(s,u,m))
	s.tick=m.parapet.alternate_until
	assert(m.parapet.begin_check(s,u,m))
	m.refill_left=10
	Corner.low_pose(s,u,m,0)
	assert(not m.parapet.probing and m.rise==.0)
	b.release(m)
	assert(m.parapet.alternate_until<0 and m.parapet.scan_at<0)
	print("No target, stagger with neighbour, reload and leave ",team," PASS")

func shift(team):
	var s=setup(team)
	var u=s.units[0]
	var m=u.people[0]
	var n=s.units[1].people[0]
	var b=s.behavior
	var old=m.seat
	m.pressure.rattle(s,m,n.at)
	s.tick+=3
	m.pressure.rattle(s,m,n.at)
	assert(not m.parapet.adjust(s,u,m,n.at))
	s.tick+=14
	m.pressure.value=.0
	var state=s.rng.state
	m.decision.gun=true
	assert(not m.parapet.adjust(s,u,m,n.at))
	m.decision.gun=false
	assert(m.parapet.adjust(s,u,m,Vector2.INF))
	var dest=b.spots[m.seat]
	assert(m.seat!=old and m.parapet.sidestep and m.parapet.sliding and not m.settled)
	assert(not b.taken.has(old) and b.taken.has(m.seat) and m.at.distance_to(dest)>=1.18)
	assert(s.spacing.goals[team][m.identity]==dest and m.rise==.0)
	for i in 10:
		m.at=P.lerp(dest,float(i)/10.)
		assert(Corner.screened(s,m,n.at) and not Corner.can_show(m))
	assert(state==s.rng.state)
	print("Clustered strikes, protected reservation, gunner holds ",team," PASS")

func runner():
	var s=setup(0)
	var u=s.units[0]
	var m=u.people[0]
	s.behavior.release(m)
	m.stride=.98
	m.motion=Vector4.ZERO
	m.evade_side=-1.
	m.pressure.last=s.tick
	m.pressure.value=22.
	m.parapet.sample(s,u,m)
	var data=PackedByteArray()
	data.resize(Ranks.ROW_BYTES)
	m.parapet.write(data,0,.5)
	assert(data[132]>0 and data[135]<127)
	m.parapet.write(data,0,1.)
	assert(data[132]>90 and m.stride==.98 and m.at==P)
	for i in 14:
		s.tick+=1
		m.parapet.sample(s,u,m)
	assert(m.parapet.reaction==Vector4.ZERO)
	print("Running tuck, interpolation and recovery without a stop PASS")

func _initialize():
	for team in 2:
		peek(team)
		caution(team)
		shift(team)
	runner()
	quit()
