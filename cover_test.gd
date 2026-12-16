extends SceneTree
const Sim=preload("res://src/simulation.gd")
const Cover=preload("res://src/cover_corner.gd")

# Match the intersecting street walls. The near wall runs parallel to
# the view. A farther wall crosses the view. A third faces away.
func perpendicular_walls():
	var s=Sim.new()
	var p=Vector2(-40.,-96.)
	var u=s.spawn(0,0,p,1)
	var m=u.people[0]
	for peer in u.people:peer.lost=peer!=m
	m.at=p
	m.prev=p
	s.refresh_numbers()
	s.contact_system.prepare(s)
	s.behavior=preload("res://src/behavior.gd").new()
	var b=s.behavior
	var direction=p+Vector2(0.,42.)
	var across=p+Vector2(43.,.0)
	var front=p+Vector2(-3.,3.)
	var away=p+Vector2(3.,1.)
	b.add(s,p,"石墙旁",{},Vector2.LEFT,Rect2(p+Vector2(.8,-3.),Vector2(.7,6.)))
	b.add(s,front,"石墙旁",{},Vector2.UP,Rect2(front+Vector2(-2.,.8),Vector2(4.,.7)))
	b.add(s,away,"石墙旁",{},Vector2.DOWN,Rect2(away+Vector2(-.8,-1.4),Vector2(1.6,.6)))
	b.corner.index_slots(b)
	assert(b.spots.size()==3)
	assert(not b.screens(0,p,direction) and b.screens(1,front,direction) and not b.screens(2,away,direction))
	assert(not b.screens(1,front,front+Vector2(0.,.3)))
	assert(not b.screens(1,front+Vector2(2.4,0.),direction))
	u.contact=true
	for mode in 4:
		m.aim_at=direction
		m.shelter_until=-1
		var reaction=direction if mode==3 else Vector2.INF
		if mode==3:m.aim_at=across
		b.choose(s,u,m,p,mode==1,reaction,mode==2)
		assert(m.seat==1)
		b.release(m)
	# If the only usable wall is taken, leave side and rear slots free.
	b.taken[1]=true
	m.aim_at=direction
	b.choose(s,u,m,p)
	assert(m.seat==-1)
	b.taken.clear()
	b.choose(s,u,m,p)
	m.at=front
	m.prev=front
	m.settled=true
	m.aim_at=across
	assert(not Sim.Default.can_act(s,u,m,.0))
	b.reconsider(s,u)
	assert(m.seat==1)
	m.aim_at=direction
	s.tick+=1
	b.reconsider(s,u)
	assert(m.seat==1 and m.exposed_since<0)
	m.aim_at=across
	for i in 4:
		s.tick+=1
		b.reconsider(s,u)
	assert(m.seat==-1 and b.taken.is_empty())
	b.adjust(s,u,m,m.at,0)
	assert(m.seat==0 and not m.settled)
	print("Crossed walls, finite endpoints, rear, occupancy, brief look and persistent direction change PASS")

func geometry():
	var s=Sim.new()
	var b=s.behavior
	var count=0
	var m=Sim.Trooper.new()
	for i in b.corner.exits:
		var root=b.spots[i]
		var tip=b.corner.exits[i]
		assert(s.valid(root) and s.valid(tip) and s.sight.clear(root,tip))
		var towards=-b.normals[i]
		if not b.corner.usable(s,b,i,towards):continue
		count+=1
		assert(not s.sight.clear(root,root+towards*9.))
		assert(not b.corner.usable(s,b,i,-towards))
		b.corner.reserve(i,1)
		for j in b.corner.conflicts[i]:assert(b.corner.reserved.has(j))
		b.corner.reserve(i,-1)
		assert(b.corner.reserved.is_empty())
	assert(count>0)
	for i in b.bounds:
		if b.source[i]!="石墙旁":continue
		m.seat=i
		m.at=b.spots[i]
		m.settled=true
		m.barrier=1
		m.rise=.0
		var far_side=m.at-b.normals[i]*6.
		assert(not Cover.can_show(m) and Cover.screened(s,m,far_side))
		assert(not Cover.screened(s,m,m.at+b.normals[i]*6.))
		m.rise=1.
		assert(Cover.can_show(m) and not Cover.screened(s,m,far_side))
		print("Directional cover and ",count," usable corner paths PASS")
		return
	assert(false,"No roadside wall found")

# A blocked path to the crew needs a second, walkable route. Neither end
# of the bed may overlap a solid cell. No new gameplay scene is created.
func diversion():
	for side in 2:
		var s=Sim.new()
		s.start()
		var team=s.groups[side][3]
		var host=s.groups[side][1]
		var patient=host.people[0]
		patient.at=Vector2(0.,-96.)
		patient.wounded=16.
		patient.hp=0.
		var sign0=1. if side else -1.
		team.pos=patient.at+Vector2(10.*sign0,0.)
		for i in 2:team.people[i].at=team.pos+Vector2(0.,1.-i*2.)
		s.grid.set_point_solid(s.cell(patient.at+Vector2(6.*sign0,0.)))
		assert(s.relief.pick(s,team,host,patient))
		var j=s.relief.jobs[0]
		assert(j.bed and j.crew.size()==2 and absf(j.axis.y)>.1)
		assert(s.relief.open_span(s,j.center,j.destination,j.axis))
		s.relief.end_job(s,j)
	print("Both medical groups can divert around blocked cells PASS")

func encounter():
	var s=Sim.new()
	s.start()
	var b=s.behavior
	var phases=[0,0,0,0,0]
	var actions=[0,0,0]
	var corner=[0,0]
	var signals=0
	var response=0
	var transfers=0
	var to_cover=0
	var covered_teams={}
	var count=0
	for t in 2400:
		s.step()
		var seats={}
		for u in s.units:
			for i in u.people.size():
				var m=u.people[i]
				if m.seat>=0:
					assert(not seats.has(m.seat) and b.taken.has(m.seat))
					assert(not b.corner.reserved.has(m.seat))
					seats[m.seat]=true
				if m.lost or m.wounded>0. or u.kind!=Sim.Roster.INF:continue
				if m.relay_role==Sim.Relay.TRAVEL:
					transfers+=1
					if m.seat>=0:
						# A reservation must screen its original focus. A new
						# focus can trigger a handoff during subsequent ticks.
						var place=b.spots[m.seat]
						var focus=m.shelter_focus
						assert(focus.is_finite() and b.screens(m.seat,place,focus))
						assert(m.relay_point==place)
						covered_teams[u.team]=true
						to_cover+=1
				if m.cue.y>.55:signals+=1
				if m.cue.z>.35 and m.cue_peer>=0:
					var peer=u.people[m.cue_peer]
					if peer.cue_start==m.cue_start and peer.cue_peer==i and peer.cue.y>.2:response+=1
				phases[m.edge]+=1
				if m.edge!=Cover.FREE:
					assert(b.corner.exits.has(m.seat))
					assert(s.sight.clear(m.at,b.spots[m.seat]))
				if m.fired!=s.tick:continue
				assert(Cover.can_show(m))
				actions[m.barrier]+=1
				if m.edge==Cover.LOOK:
					corner[u.team]+=1
					assert(absf(m.peek)>.74)
		assert(seats.size()==b.taken.size())
		for event in s.events:
			if event[0]!="shot":continue
			count+=1
			assert(s.sight.clear(event[1],event[2]))
		s.events.clear()
		if s.winner>=0:break
	assert(s.winner>=0 and phases.min()>0 and b.corner.returns>0)
	assert(corner.min()>0 and actions.min()>0)
	# Keep the village handoff check as well as the individual geometry check.
	assert(signals>0 and response>0 and transfers>0 and to_cover*4>transfers)
	assert(covered_teams.size()==2)
	print("Live encounter. Visible events ",count," corner shots ",corner," low/tree ",actions.slice(1)," returns ",b.corner.returns," paired frames ",response," reserved travel ",to_cover,"/",transfers," PASS")

func _initialize():
	perpendicular_walls()
	geometry()
	diversion()
	encounter()
	quit()
