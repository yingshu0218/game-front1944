extends SceneTree
const Sim=preload("res://src/simulation.gd")
const Cover=preload("res://src/cover_corner.gd")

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
					if m.seat>=0:to_cover+=1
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
	assert(signals>0 and response>0 and transfers>0 and to_cover*4>transfers)
	print("Live encounter. Visible events ",count," corner shots ",corner," low/tree ",actions.slice(1)," returns ",b.corner.returns," paired frames ",response," reserved travel ",to_cover,"/",transfers," PASS")

func _initialize():
	geometry()
	diversion()
	encounter()
	quit()
