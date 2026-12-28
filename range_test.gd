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
	# Measure weapon reach from a steady prone position. The roster's
	# original squad leader was configured for a short gun at spawn.
	var shooter=s.units[0].people[0]
	Gear.equip(shooter,kit)
	shooter.decision.character(shooter,Org)
	s.units[0].stance=Sim.Pose.GROUND
	s.refresh_numbers()
	s.contact_system.prepare(s)
	return s

func limits(kit):
	var r=Gear.REACH[kit]
	var s=pair(kit,r+.5)
	var m=s.units[0].people[0]
	var enemy=s.units[1].people[0]
	for i in 20:s.step()
	assert(is_equal_approx(Gear.effective_reach(m),r) and r<=Sim.Mind.radius(m)*.9)
	assert(m.sense.private_track==enemy.identity)
	assert(m.mark<0 and m.exchanges==0 and m.ammo==Gear.CAPACITY[kit])
	enemy.at.x-=.5
	s.units[1].pos=enemy.at
	for i in 32:
		s.step()
		if m.exchanges:break
	assert(m.exchanges==1 and is_equal_approx(m.last_span,r))
	assert(m.ammo==Gear.CAPACITY[kit]-1)
	# Stepping beyond weapon reach cancels the burst even in clear sight.
	enemy.at.x+=.6
	s.units[1].pos=enemy.at
	for i in 10:s.step()
	assert(m.exchanges==1 and m.sequence_left==0 and m.mark<0 and m.watching<0)
	var scale=Gear.ACCURACY_SCALE[kit]
	assert(Sim.Contact.infantry_quality(80.,scale)>Sim.Contact.infantry_quality(r,scale))

func interrupted_burst():
	var s=pair(Org.SUPPORT,180.)
	var m=s.units[0].people[0]
	var target=s.units[1].people[0]
	for step in 40:
		s.step()
		if m.exchanges:break
	assert(m.exchanges>0 and m.sequence_left>0 and s.Coordination.standing(target))
	var ammo=m.ammo
	m.pressure.value=30.
	s.step()
	assert(Sim.Mind.in_view(m,m.at,target.at) and Gear.effective_reach(m)<180.)
	assert(m.mark<0 and m.ammo==ammo and m.sequence_left==0)
	print("Visible target, pressure narrows reach and stops an active burst PASS")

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

func approach_line(map_id:int):
	var s=Sim.new(map_id)
	s.start()
	var rear=s.groups[0][3]
	var distance=INF
	for u in s.groups[0].slice(0,3):
		assert(s.valid(u.pos) and u.pos==s.site.ATTACK[u.lane])
		assert(u.mission.center==s.POSTS[0] and rear.pos.x<u.pos.x-8.)
		distance=minf(distance,u.pos.distance_to(s.POSTS[0]))
		for m in u.people:assert(s.valid(m.at))
	assert(distance>=90.)
	var ranges=[.0,.0]
	var count=[0,0]
	var arrivals=[false,false,false]
	var guards=[{},{},{}]
	for tick in 200:
		s.step()
		for event in s.events:
			if event[0]!="shot" or tick>=150:continue
			var actor=s.contact_system.actors[event[9]]
			var d=event[1].distance_to(event[2])
			assert(d<=Gear.REACH[actor.kit]+.001 and s.sight.clear(event[1],event[2]))
			ranges[event[3]]+=d
			count[event[3]]+=1
		s.events.clear()
		var advancing=[]
		for u in s.groups[0].slice(0,3):
			for m in u.people:
				if Sim.Default.seeking(m) and m.at.distance_squared_to(m.prev)>.04:advancing.append(u.lane)
				if Sim.Default.covered(s,m) and m.at.x>s.site.ATTACK[u.lane].x+3.:
					arrivals[u.lane]=true
		for u in s.groups[0].slice(0,3):
			if not u.link.hold or not advancing.any(func(other):return other!=u.lane):continue
			for m in u.people:
				if m.fired==s.tick and m.at.distance_squared_to(m.prev)<.04:guards[u.lane][m.identity]=true
	assert(count.min()>0)
	var mean=(ranges[0]+ranges[1])/(count[0]+count[1])
	print("Approach ",map_id," nearest start ",distance," opening mean ",mean," sheltered advance ",arrivals)
	# Both moving elements must gain real cover. A stationary element
	# must supply actual supporting shots while another runs to cover.
	assert(mean>70. and arrivals.count(true)>=2)
	for lane in 3:
		if not arrivals[lane]:assert(guards[lane].size()>=2)

func _initialize():
	for kit in Org.BAG:limits(kit)
	interrupted_burst()
	assert(Gear.REACH[Org.BAG]==0.)
	assert(Gear.REACH[Org.SUPPORT]>Gear.REACH[Org.LONG] and Gear.REACH[Org.LONG]>Gear.REACH[Org.COMPACT])
	assert(Gear.REACH[Org.US_SUPPORT]>Gear.REACH[Org.SEMI] and Gear.REACH[Org.SEMI]>Gear.REACH[Org.US_COMPACT])
	blocked()
	approach()
	approach_line(Sim.VILLAGE)
	approach_line(Sim.RIDGE)
	firefight()
	print("Weapon reach, lost contact, obstructions, bounded approach and opening exchange PASS")
	quit()
