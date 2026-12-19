extends SceneTree
## Fixed-tick checks for the actual follow/contact/pose pipeline.
const Sim=preload("res://src/simulation.gd")
const Gear=Sim.Gear
const Org=Sim.Roster
const Ranks=preload("res://src/ranks.gd")
const Sight=preload("res://src/sight.gd")
var s
var u
var m
var target
var markers=[]

func advance():
	s.events.clear()
	s.step()
	for event in s.events:
		if event[0]=="cycle":markers.append(event[4])

func first_shot(kit):
	s=Sim.new()
	s.rng.seed=897
	s.behavior.bins.clear()
	markers.clear()
	for side in 2:
		var team=s.spawn(side,Org.INF,Vector2(-100.+side*84.,-96.),0)
		team.people.resize(1)
		team.auto=false
		team.waiting=side==1
		var actor=team.people[0]
		actor.at=team.pos
		actor.prev=team.pos
		actor.slot=Vector2.ZERO
		actor.grenades=0
		actor.next_scan=0
	u=s.units[0]
	m=u.people[0]
	target=s.units[1].people[0]
	target.hp=100.
	Gear.equip(m,kit)
	s.refresh_numbers()
	s.contact_system.prepare(s)
	for n in 30:
		advance()
		if m.exchanges:break
	assert(m.fired==s.tick and m.lift>.94 and m.mark==target.identity)
	assert(m.ammo==Gear.CAPACITY[kit]-1 and m.action.mode!=Sim.ShotPose.NONE)

func burst(kit):
	first_shot(kit)
	var pose=m.action.mode
	var start=m.heading
	var next=s.tick
	var pulse=1
	while pulse<Gear.TRAIN[kit]:
		var count=2 if pulse+1<Gear.TRAIN[kit] and Gear.interval(kit,pulse+1)==0 else 1
		next+=Gear.interval(kit,pulse)
		while s.tick<next:
			advance()
			assert(m.mark==target.identity and m.lift>.94 and m.action.mode==pose)
			assert(absf(angle_difference(start,m.heading))<.035 and m.bolt<0)
			assert(m.exchanges==pulse+count*int(s.tick==next))
		pulse+=count
		assert(m.fired==next and m.series_step==pulse)
	assert(markers.is_empty() and m.ammo==Gear.CAPACITY[kit]-Gear.TRAIN[kit])
	var due=m.rest
	while s.tick<due:
		advance()
		assert(m.lift>.94 and m.action.mode==pose and absf(angle_difference(start,m.heading))<.035)
	assert(m.fired==due and m.series_step==1 and m.exchanges==Gear.TRAIN[kit]+1)

func reacquire_sector():
	first_shot(Org.SEMI)
	# Two replacement targets in the same group. Scan the off-axis one
	# first, then hide the aligned one to check the visibility fallback.
	var other=s.units[1]
	var side=Sim.Trooper.new()
	side.identity=target.identity+1
	side.at=target.at+Vector2(-6.,27.)
	other.people.append(side)
	s.refresh_numbers()
	s.contact_system.prepare(s)
	var contact=s.contact_system
	assert(contact.find_infantry(s,u.team,m.at,168.,1,null,Vector2.RIGHT)==target.identity)
	s.sight=Sight.new()
	s.sight.add(Rect2(-65.,-99.,2.,6.))
	assert(contact.find_infantry(s,u.team,m.at,168.,1,null,Vector2.RIGHT)==side.identity)

func sight_gap():
	first_shot(Org.SUPPORT)
	var start=m.heading
	var due=m.rest
	var pose=m.action.mode
	var clear=s.sight
	s.sight=Sight.new()
	s.sight.add(Rect2(-65.,-99.,2.,6.))
	for n in 6:
		u.look=PI*.67
		advance()
		assert(m.mark<0 and m.watching<0 and m.sequence_left==0 and not m.aim_at.is_finite())
		assert(m.exchanges==1 and m.ammo==Gear.CAPACITY[m.kit]-1)
		assert(m.lift>.94 and absf(angle_difference(start,m.heading))<.035 and m.action.mode==pose)
	s.sight=clear
	for n in 30:
		advance()
		assert(m.lift>.94 and m.action.mode==pose)
		if m.exchanges>1:break
	assert(m.exchanges==2 and m.series_step==1 and m.fired>=due)
	# The visual hold cannot fire forever or follow a hidden actor.
	target.at.x+=135.
	s.units[1].pos=target.at
	for n in 35:advance()
	assert(m.exchanges==2 and m.mark<0 and m.lift<.1 and m.action.mode==0)

func lateral_step():
	first_shot(Org.SEMI)
	var start=m.heading
	var origin=m.at
	var due=m.rest
	var flat=m.motion.y
	s.contact_system.release(m,due)
	u.pos+=Vector2(.0,.51)
	for n in 4:
		u.look=PI*.5
		advance()
		assert(m.lift>.94 and absf(angle_difference(start,m.heading))<.04)
		if flat>.55:assert(m.motion.y>=flat)
		assert(m.exchanges==1)
	assert(m.at.distance_to(origin)>.18)
	for n in 25:
		advance()
		if m.exchanges==2:break
	assert(m.exchanges==2 and m.fired>=due and m.mark==target.identity)
	# A real move must be allowed to take over after the short correction.
	s.contact_system.release(m,s.tick+35)
	u.pos+=Vector2(.0,4.)
	for n in 16:advance()
	assert(m.at.distance_to(origin)>1.5 and m.lift<.1 and m.exchanges==2)

func bolt():
	first_shot(Org.LONG)
	var due=m.rest
	for i in 5:advance()
	assert(m.bolt==5 and markers==[false])
	var paused=Ranks.wrist_phase(m,s.tick,1.)
	m.hide_until=s.tick+9
	for i in 8:
		advance()
		assert(m.bolt==5 and m.exchanges==1 and markers==[false])
		assert(is_equal_approx(paused,Ranks.wrist_phase(m,s.tick,.52)))
	assert(m.lift<.2)
	for i in 42:
		advance()
		if m.exchanges>1:break
		if m.bolt>=0 and m.bolt<9:assert(markers==[false])
	assert(m.exchanges==2 and m.fired>due and markers==[false,true])
	assert(m.ammo==Gear.CAPACITY[Org.LONG]-2)
	# An empty weapon hands off directly to refill, without a phantom cycle.
	m.ammo=1
	for i in 45:
		advance()
		if m.ammo==0:break
	assert(m.refill_left==Gear.REFILL[Org.LONG] and m.bolt==-1)
	for i in 7:advance()
	assert(m.refilling and m.lift<.15 and m.exchanges==3 and markers==[false,true,false,true])

func _initialize():
	for kit in [Org.COMPACT,Org.US_COMPACT,Org.SUPPORT,Org.US_SUPPORT,Org.AUTO]:burst(kit)
	reacquire_sector()
	sight_gap()
	lateral_step()
	bolt()
	print("Steady bursts, blocked sight, step / departure, bolt recovery and reload PASS")
	quit()
