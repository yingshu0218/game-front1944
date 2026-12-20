extends SceneTree
const Sim=preload("res://src/simulation.gd")
const Auto=Sim.Default

func pair_at(a,b):
	var s=Sim.new()
	s.rng.seed=916
	for side in 2:
		var u=s.spawn(side,Sim.Roster.INF,[a,b][side],1)
		u.auto=true
		s.groups[side].append(u)
		s.initial[side]=u.people.size()
	s.refresh_numbers()
	s.contact_system.prepare(s)
	return s

func idle(bare:bool):
	var s=pair_at(Vector2(-32.,-96.),Vector2(32.,-96.))
	var protected=0
	if bare:s.behavior.bins.clear()
	var ground=0
	var scatter=0
	for i in 78:
		s.step()
		s.events.clear()
		for u in s.units:
			assert(u.mission==null and u.path.is_empty())
			for m in u.people:
				if m.spread_until>s.tick:scatter+=1
				if m.fired!=s.tick:continue
				if m.seat>=0:
					assert(not bare and Auto.covered(s,m))
					protected+=1
					continue
				if m.at.distance_squared_to(m.prev)<=.002:
					assert(m.motion.y>=.76)
					ground+=1
	assert(ground>0 and scatter>0)
	assert(bare or protected>0)
	print("No order, spread, covered ",protected," prone ",ground," PASS")

func guard():
	var s=pair_at(Vector2(-51.,1.),Vector2(105.,-86.))
	var u=s.units[0]
	var anchor=Vector2(-38.,0.)
	assert(s.set_objective([u],anchor,0,false,true)==1)
	assert(not u.mission.direct and Auto.guarding(u) and u.mission.post<0)
	for t in 145:
		s.step()
		s.events.clear()
		assert(not u.link.breach)
		if u.mission.contains(u.pos):
			for m in u.people:
				if m.seat>=0:assert(u.mission.contains(s.behavior.spots[m.seat]))
	print("Guard ",u.pos," ",u.mission.stage," ",u.mission.present," sheltered ",u.sheltered)
	assert(u.mission.entered and u.path.is_empty() and u.sheltered>1)
	assert(u.mission.present>=u.alive-1)
	var old=u.mission.center
	var party=s.Formation.apply(s,0,[u.people[1].identity],Sim.Formation.SEPARATE)[0]
	assert(Auto.guarding(party) and party.mission.center==old)
	assert(s.set_objective([party],old,0,true)==1)
	assert(party.mission.direct and not Auto.guarding(party) and Auto.guarding(u))
	assert(s.set_objective([u],s.POSTS[0],0)==1)
	assert(not Auto.guarding(u) and u.mission.post==0)
	assert(not s.stand_by(u,1) and u.mission!=null)
	assert(s.stand_by(u,0) and u.mission==null and u.path.is_empty() and not u.contact_hold)
	var solo=s.Formation.apply(s,0,[u.people[2].identity],Sim.Formation.SEPARATE)[0]
	assert(solo.mission==null and solo.path.is_empty() and solo.auto)
	print("Independent guard, arrival, cover, split, retask and cancel PASS")

func hold_in_contact():
	var s=pair_at(Vector2(-38.,.0),Vector2(38.,.0))
	for u in s.units:
		assert(s.set_objective([u],u.pos,u.team,false,true)==1)
	var protected=[0,0]
	var engaged=[0,0]
	for t in 140:
		s.step()
		s.events.clear()
		for u in s.units:
			assert(u.mission.defending and not u.link.breach)
			assert(u.mission.contains(u.pos) and u.path.is_empty())
			if u.contact:engaged[u.team]+=1
			for m in u.people:
				if m.lost or m.wounded>0. or m.job!=0:continue
				if m.seat>=0:assert(u.mission.contains(s.behavior.spots[m.seat]))
				if m.fired==s.tick:
					assert(u.mission.contains(m.at))
					if not Auto.covered(s,m):assert(m.motion.y>=.76)
					else:protected[u.team]+=1
	assert(engaged.min()>10 and protected.min()>0)
	print("Guard orders in contact, protected events ",protected," PASS")

# A defender starting in the open must disperse on contact too. A squad
# which already has three separate bays should not abandon one to count.
func open_guard():
	var s=pair_at(Vector2(-32.,-96.),Vector2(32.,-96.))
	s.behavior.bins.clear()
	var guard=s.groups[1][0]
	assert(s.set_objective([guard],guard.pos,1,false,true)==1)
	var moving={}
	for i in 45:
		s.step()
		s.events.clear()
		for m in guard.people:
			if m.spread_until>s.tick:
				assert(m.fired!=s.tick and guard.mission.contains(m.spread_goal))
				moving[m.identity]=true
	assert(guard.spread.starts>=1 and moving.size()>=2)
	print("Unposted defenders spread inside the guard zone ",moving.size()," PASS")

func match_log(seed_value):
	var s=Sim.new()
	s.start(seed_value)
	var sheltered=0
	var types={}
	var ground=0
	var moving=0
	var arrivals=0
	var progress={}
	var reactions={}
	var posting={}
	var reserved={}
	for i in 2400:
		s.step()
		reserved.clear()
		for u in s.units:
			if u.kind!=Sim.Roster.INF:continue
			assert(u.style==Auto.Style.DEFAULT)
			if u.mission.entered:progress[u.id]=true
			if u.spread.starts:reactions[u.id]=true
			for m in u.people:
				if m.seat>=0:
					assert(not reserved.has(m.seat))
					reserved[m.seat]=m.identity
				if m.fired!=s.tick or m.lost or m.wounded>0.:continue
				if u.team==1 and s.tick<=60 and m.seat in s.behavior.garrison:
					assert(m.rise>=.74 and m.settled and u.mission.contains(m.at))
					posting[u.id]=true
				if m.seat>=0:
					assert(s.behavior.taken.has(m.seat) and m.settled)
					var point=s.behavior.spots[m.seat]
					if m.edge==s.behavior.Corner.LOOK:point=s.behavior.corner.exits[m.seat]
					assert(m.at.distance_squared_to(point)<1.18)
					# Independently verify the exact obstacle between the actor
					# and the current focus. A corner uses its tucked position.
					var origin=s.behavior.spots[m.seat] if m.edge==s.behavior.Corner.LOOK else m.at
					var box=s.behavior.footprint[m.seat]
					assert(m.aim_at.is_finite())
					assert(box.intersects_segment(Vector3(origin.x,0.,origin.y),Vector3(m.aim_at.x,0.,m.aim_at.y))!=null)
					assert(s.behavior.normals[m.seat].dot(origin.direction_to(m.aim_at))<=-s.behavior.FRONT)
					types[s.behavior.source[m.seat]]=true
					sheltered+=1
				elif m.motion.y>=.76:ground+=1
				else:
					assert(m.tracking_step and m.at.distance_squared_to(m.prev)>.002)
					moving+=1
		s.events.clear()
		if s.winner>=0:break
	for u in s.units:arrivals+=u.spread.arrivals
	assert(s.winner>=0 and progress.size()>0 and arrivals>0)
	# The three attacking squads should spread out every time. Posted
	# defenders may keep their cover throughout the first encounter.
	for u in s.groups[0].slice(0,3):assert(reactions.has(u.id))
	for u in s.groups[1].slice(0,3):assert(posting.has(u.id))
	# Availability depends on orientation. Check every claimed location
	# instead of requiring more claims than prone events on this map.
	assert(types.size()>=4 and ground>0 and moving<sheltered and s.behavior.taken.size()<=67)
	print("Complete match, cover ",sheltered," prone ",ground," moving ",moving," open stationary 0, scatter arrivals ",arrivals," squads entered ",progress.size()," PASS")

func _initialize():
	idle(false)
	idle(true)
	guard()
	hold_in_contact()
	open_guard()
	match_log(194407)
	match_log(194413)
	quit()
