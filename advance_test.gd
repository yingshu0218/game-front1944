extends SceneTree
## Exercise the production planner on both approach directions without
## adding a playable scene or depending on an encounter's random outcome.
const Sim=preload("res://src/simulation.gd")
const Behavior=preload("res://src/behavior.gd")
const Relay=Sim.Relay
const Link=Sim.Coordination

func field(team):
	var s=Sim.new()
	s.behavior=Behavior.new()
	var front=Vector2.RIGHT if team==0 else Vector2.LEFT
	var p=Vector2(-40.*front.x,-94.)
	var u=s.spawn(team,0,p,1)
	s.groups[team].append(u)
	u.people.resize(3)
	for i in 3:
		var m=u.people[i]
		m.at=p+Vector2.DOWN*3.*i
		m.prev=m.at
	s.refresh_numbers()
	s.contact_system.prepare(s)
	assert(s.set_objective([u],p+front*44.,team)==1)
	u.link.center=p
	u.contact=true
	u.last_focus=p+front*60.
	u.alert=300
	return [s,u,front,p]

func wall(b,s,p,front):
	var mid=p+front*1.2
	b.add(s,p,"石墙旁",{},-front,Rect2(mid-Vector2(.4,2.),Vector2(.8,4.)))

func nearest(side):
	var f=field(side)
	var s=f[0]
	var u=f[1]
	var front=f[2]
	var p=f[3]
	var m=u.people[0]
	var b=s.behavior
	b.add(s,p+front,"侧墙",{},Vector2.DOWN,Rect2(p-Vector2(2.,1.6),Vector2(4.,.5)))
	# A formation point and a more distant forward wall coincide.
	wall(b,s,p+front*8.,front)
	wall(b,s,p+front*3.+Vector2.UP*1.5,front)
	b.corner.index_slots(b)
	s.spacing.prepare(s)
	var far=b.spots[1]
	for mode in [Behavior.NORMAL,Behavior.MARCH,Behavior.OVERWATCH,Behavior.REJOIN]:
		u.aiming=2
		assert(b.find_cover(s,u,m,far,mode==Behavior.REJOIN,Vector2.INF,false,mode)==2)
	assert(b.find_cover(s,u,m,far,true)==2)
	assert(b.find_cover(s,u,m,far,false,Vector2.INF,true)==2)
	assert(b.taken.is_empty() and m.seat<0)
	b.taken[2]=true
	assert(b.find_cover(s,u,m,far)==1)
	b.taken.erase(2)
	u.contact=false
	u.alert=-1
	assert(b.adjust(s,u,m,p+front*5.,0)==b.spots[2])
	assert(m.seat==2 and not m.settled and not Sim.Default.can_act(s,u,m,.0))
	b.release(m)
	# A solid facade can be the nearest refuge but offers no firing
	# aperture. Keep it until a free shooting position is available.
	u.contact=true
	u.alert=300
	var blind=p+front*1.5
	b.add(s,blind,"建筑旁",{},-front,Rect2(blind+front*1.2-Vector2(.4,2.),Vector2(.8,4.)),true)
	b.corner.index_slots(b)
	assert(b.choose(s,u,m,p) and m.seat==3)
	m.settled=true
	m.at=blind
	b.taken[2]=true
	b.taken[1]=true
	assert(not b.choose(s,u,m,m.at,false,Vector2.INF,false,Behavior.OVERWATCH))
	assert(m.seat==3 and m.settled)
	b.taken.erase(2)
	assert(b.choose(s,u,m,m.at,false,Vector2.INF,false,Behavior.OVERWATCH))
	assert(m.seat==2 and not m.settled and not b.taken.has(3))

func handoff(side):
	var f=field(side)
	var s=f[0]
	var u=f[1]
	var front=f[2]
	var p=f[3]
	var b=s.behavior
	var r=u.relay
	var runner=u.people[0]
	var second=u.people[1]
	var guard=u.people[2]
	wall(b,s,p+front*4.,front)
	wall(b,s,second.at,front)
	wall(b,s,guard.at,front)
	b.corner.index_slots(b)
	s.spacing.prepare(s)
	for m in [second,guard]:
		assert(b.choose(s,u,m,m.at))
		m.settled=true
	var old=second.seat
	var support=guard.seat
	r.active=true
	r.moving_side=1
	for m in [runner,second,guard]:r.join(s,m,0 if m==guard else 1)
	r.start_step(s,u,false)
	assert(runner.relay_role==Relay.TRAVEL and runner.seat==0)
	assert(second.relay_role==Relay.SUPPORT and second.settled and second.seat==old)
	assert(guard.relay_role==Relay.SUPPORT and guard.settled and guard.seat==support)
	assert(b.taken.size()==3)
	assert(runner.relay_point==b.spots[0] and not Sim.Default.can_act(s,u,runner,.0))

func separate(side):
	var f=field(side)
	var s=f[0]
	var u=f[1]
	var front=f[2]
	var p=f[3]
	var b=s.behavior
	var v=s.spawn(side,0,p+Vector2.UP*8.,0)
	s.groups[side].append(v)
	v.people.resize(2)
	for i in 2:v.people[i].at=v.pos+Vector2.RIGHT*3.*i
	s.refresh_numbers()
	s.contact_system.prepare(s)
	assert(s.set_objective([v],u.mission.center,side)==1)
	var m=u.people[0]
	wall(b,s,p+front*4.,front)
	wall(b,s,p+front*7.+Vector2.DOWN*3.,front)
	b.corner.index_slots(b)
	s.spacing.prepare(s)
	assert(b.find_cover(s,u,m,m.at)==0)
	# The adjacent place is still empty but a different squad is
	# already approaching this short stretch of wall.
	s.spacing.claim(side,v.people[0].identity,b.spots[0]+Vector2.UP*2.4)
	assert(b.find_cover(s,u,m,m.at)==1)
	s.spacing.prepare(s)
	assert(b.find_cover(s,u,m,m.at)==0)
	# Reserve the same route. A second squad can use a parallel route
	# without changing any costs seen by medics or individual walkers.
	var q=p+front*44.
	var straight=s.grid.get_point_path(s.cell(p),s.cell(q))
	v.path=straight.duplicate()
	var alternate=u.mission.corridor(s,u,q,straight)
	assert(alternate.size()>0 and alternate[-1]==straight[-1])
	assert(alternate!=straight and s.grid.get_point_path(s.cell(p),s.cell(q))==straight)
	for point in alternate:assert(s.valid(point))
	u.path=straight
	v.link.center=p+front*12.
	v.link.permitted=true
	for t in 75:
		s.tick+=1
		assert(Link.occupied_approach(s,u,[u,v]))
	v.link.center+=Vector2.DOWN*18.
	assert(not Link.occupied_approach(s,u,[u,v]))
	v.link.center=p+front*12.
	v.link.permitted=false
	for t in 80:
		s.tick+=1
		assert(Link.occupied_approach(s,u,[u,v])==(t<49))
	v.link.blocked=true
	assert(Link.occupied_approach(s,u,[u,v]))
	v.link.blocked=false
	v.link.permitted=true
	assert(Link.occupied_approach(s,u,[u,v]))
	u.mission.direct=true
	assert(not Link.occupied_approach(s,u,[u,v]))
	assert(u.mission.corridor(s,u,q,straight)==straight)

func _initialize():
	for side in 2:
		nearest(side)
		handoff(side)
		separate(side)
	print("Nearest screen, limited cover handoff, route separation and shared passage PASS")
	quit()
