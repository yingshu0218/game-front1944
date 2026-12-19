extends SceneTree
var Patrol=load(get_script().resource_path.get_base_dir().path_join("encounter_fixture.gd"))
const Sim=preload("res://src/simulation.gd")
const Gear=Sim.Gear
const Org=Sim.Roster

# Use empty ground outside the village to measure a single gun's reach.
# Only the observer and one standing target are in the acquisition pool.
func pair(kit:int,distance:float):
	var s=Sim.new()
	s.rng.seed=707
	s.behavior.bins.clear() # No unscripted move to cover during the boundary check.
	for side in 2:
		var team=s.spawn(side,Org.INF,Vector2(-106.+side*distance,-96.),0)
		team.auto=false
		team.waiting=side==1
		for i in team.people.size():
			var m=team.people[i]
			m.lost=i>0
			m.at=team.pos
			m.prev=m.at
			m.slot=Vector2.ZERO
			m.next_scan=0
	Gear.equip(s.units[0].people[0],kit)
	s.refresh_numbers()
	s.contact_system.prepare(s)
	return s

func limits(kit):
	var r=Gear.REACH[kit]
	var s=pair(kit,r+.5)
	var m=s.units[0].people[0]
	var enemy=s.units[1].people[0]
	for i in 20:s.step()
	assert(m.mark<0 and m.exchanges==0 and m.ammo==Gear.CAPACITY[kit])
	enemy.at.x-=.5
	s.units[1].pos=enemy.at
	for i in 32:
		s.step()
		if m.exchanges:break
	assert(m.exchanges==1 and is_equal_approx(m.last_span,r))
	assert(m.ammo==Gear.CAPACITY[kit]-1)
	# Losing the sight line must also cancel the remaining burst.
	enemy.at.x+=.6
	s.units[1].pos=enemy.at
	for i in 10:s.step()
	assert(m.exchanges==1 and m.sequence_left==0 and m.mark<0 and m.watching<0)
	assert(Sim.Contact.infantry_quality(80.,r)>Sim.Contact.infantry_quality(r,r))

func blocked():
	var s=pair(Org.SUPPORT,158.)
	s.sight.add(Rect2(-30,-97,1,2))
	for i in 35:s.step()
	assert(s.contact_system.rounds==[0,0])

func approach():
	var s=Sim.new()
	s.start()
	var u=s.groups[0][1]
	var c=u.link
	c.center=u.pos
	c.gap=Sim.Coordination.HOLD-1.
	c.other=c.center+Vector2.RIGHT*c.gap
	for i in Sim.Coordination.TURN:
		s.coordination[0].assess(s,u)
		assert(c.blocked and not c.breach)
		s.tick+=1
	s.coordination[0].assess(s,u)
	assert(not c.blocked and not c.breach)
	c.gap=Sim.Coordination.BUFFER
	s.coordination[0].assess(s,u)
	assert(c.blocked and not c.breach)

func firefight():
	var s=Sim.new()
	Patrol.crossing(s)
	var first=[0.,0.]
	var long_fire=[0,0]
	var cover=[0,0]
	var misses=0
	for i in 160:
		s.step()
		for event in s.events:
			if event[0]!="shot":continue
			var team=event[3]
			var d=event[1].distance_to(event[2])
			var m=s.contact_system.actors[event[9]]
			if first[team]==.0:first[team]=d
			assert(d<=Gear.REACH[m.kit]+.001 and is_equal_approx(d,m.last_span))
			assert(s.sight.clear(event[1],event[2]))
			if d<=Gear.FIELD:continue
			assert(m.at.distance_squared_to(m.prev)<=.0016)
			long_fire[team]+=1
			if m.settled:cover[team]+=1
			if not event[5]:misses+=1
		s.events.clear()
	print("Opening distances ",first," long shots ",long_fire," at cover ",cover," misses ",misses)
	assert(first.min()>120. and long_fire.min()>20 and cover.min()>0 and misses>0)

func _initialize():
	for kit in Org.BAG:limits(kit)
	assert(Gear.REACH[Org.BAG]==0.)
	assert(Gear.REACH[Org.SUPPORT]>Gear.REACH[Org.LONG] and Gear.REACH[Org.LONG]>Gear.REACH[Org.COMPACT])
	assert(Gear.REACH[Org.US_SUPPORT]>Gear.REACH[Org.SEMI] and Gear.REACH[Org.SEMI]>Gear.REACH[Org.US_COMPACT])
	blocked()
	approach()
	firefight()
	print("Weapon reach, lost contact, obstructions, bounded approach and opening exchange PASS")
	quit()
