extends SceneTree
## Exercise the same hand-off, drag, movement and treatment code as a
## running skirmish. The two sides use mirrored positions in an empty strip.
const S=preload("res://src/simulation.gd")
const R=S.Relief
const E=R.Evac
const START=Vector2(0.,-86.)
const G=S.Grenades

func case_for(team:int):
	var s=S.new()
	s.tick=80
	s.grenades.tiles.clear()
	s.behavior.bins.clear()
	var rear=Vector2.LEFT if team==0 else Vector2.RIGHT
	var host=s.spawn(team,S.Roster.INF,START,0)
	var aid=s.spawn(team,S.Roster.AID,START+rear*2.,3)
	for u in [host,aid]:
		s.groups[team].append(u)
		for i in u.people.size():u.people[i].lost=i>0
	var p=host.people[0]
	p.at=START
	p.prev=START
	p.down=1.
	p.hp=.0
	p.wounded=16.
	p.notice_origin=START-rear*32.
	p.hit_tick=s.tick
	p.notice_until=s.tick+30
	S.Injury.open_wound(p)
	var medic=aid.people[0]
	medic.at=START+rear*1.7
	medic.prev=medic.at
	s.refresh_numbers()
	s.contact_system.prepare(s)
	return [s,aid,host,p,medic,rear]

func wall(f,back:float,offset:float,material=G.STONE):
	var s=f[0]
	var rear:Vector2=f[5]
	var mid=START+rear*back+Vector2.DOWN*offset
	var rect=Rect2(mid-Vector2(.38,2.1),Vector2(.76,4.2))
	s.grenades.add(rect,1.19,material)
	var unique={}
	for slide in [-1.1,.0,1.1]:
		s.behavior.add(s,mid+rear*1.45+Vector2.DOWN*slide,"墙后",unique,rear,rect)

func pickup(f):
	var s=f[0]
	assert(s.relief.pick(s,f[1],f[2],f[3]))
	return s.relief.jobs[0]

func advance(f,j):
	var s=f[0]
	var p=f[3]
	var m=f[4]
	var old=p.at
	var prev=m.at
	s.tick+=1
	p.attended=false
	p.treated=false
	s.relief.update(s,j)
	s.follow(f[1],m,m.number)
	s.follow(f[2],p,p.number)
	s.recover(f[2])
	s.relief.finish(s)
	s.events.clear()
	if p.dragged:
		assert(not p.attended and not p.treated and p.bleeding and p.hp==.0)
		assert(old.distance_to(p.at)<=.187 and prev.distance_to(m.at)<.241)
		assert(E.clear(s,p.at,m.at))
	if j.phase==R.SET_DOWN or j.delivered:
		assert(E.sheltered(s,p.at,j.source) and (p.at-START).dot(f[5])>=E.MIN_DEPTH)
		assert(E.screened(s,m.at,j.source,.82))
		assert(p.at.distance_to(j.destination)<.02)

func rejected_sites(side):
	var f=case_for(side)
	var s=f[0]
	# A hedge, a friendly-facing wall on the enemy side and unshielded
	# retreat space cannot be used to report a successful evacuation.
	wall(f,2.1,4.,G.LEAVES)
	wall(f,-5.,-4.)
	var j=pickup(f)
	assert(j.searching and not j.drag and not j.destination.is_finite())
	for i in 14:
		advance(f,j)
		assert(j.phase==R.MEET and f[3].at==START and not f[3].treated)
	assert(s.relief.secured[side]==0 and f[3].bleeding)
	# A usable rear wall becomes available. No need for another order.
	wall(f,10.,3.7)
	for i in 164:
		advance(f,j)
		if j.delivered:break
	assert(j.delivered and s.relief.secured[side]==1 and j.phase==R.TEND)
	assert(j.destination.distance_to(START)>10. and E.sheltered(s,j.destination,j.source))
	advance(f,j)
	assert(f[3].treated and f[3].bandage==1 and f[3].bleeding)

func occupied_stop(side):
	var f=case_for(side)
	var s=f[0]
	wall(f,4.,4.2)
	wall(f,11.,-5.)
	var j=pickup(f)
	assert(j.drag and j.drag.shield==E.SOLID)
	var initial=j.destination
	var substitute=f[2].people[1]
	for i in 60:
		advance(f,j)
		if j.phase==R.PULL and j.drag.walked>.74:break
	assert(j.phase==R.PULL)
	substitute.lost=false
	substitute.at=initial
	var changed=false
	for i in 180:
		advance(f,j)
		if j.destination!=initial:changed=true
		if not j.delivered:assert(f[3].dragged)
		else:break
	assert(changed and j.delivered and f[3].at.distance_squared_to(initial)>=1.17)
	assert(s.relief.secured[side]==1 and s.relief.pulls[side]==1)

func physical_screen(side):
	var f=case_for(side)
	var s=f[0]
	wall(f,7.,.0)
	var j=pickup(f)
	assert(j.drag and j.drag.points.size()>=4)
	var leader_first=false
	for i in 158:
		advance(f,j)
		if j.phase==R.PULL and E.screened(s,f[4].at,j.source,.82) and not E.sheltered(s,f[3].at,j.source):
			leader_first=true
			assert(f[3].dragged and not j.delivered)
		if j.delivered:break
	assert(leader_first and j.delivered)

func blocked(side):
	var f=case_for(side)
	var s=f[0]
	wall(f,7.,.0)
	var j=pickup(f)
	for i in 60:
		advance(f,j)
		if j.phase==R.PULL and j.drag.walked>.6:break
	assert(j.phase==R.PULL)
	var old=f[3].at
	# A temporary blockage longer than the former four-step timeout.
	var geometry=s.grenades.tiles
	s.grenades.tiles={}
	for i in 12:
		advance(f,j)
		assert(j.phase==R.PULL and f[3].dragged and not j.delivered)
	assert(s.relief.secured[side]==0 and f[3].at.distance_to(old)<1.35)
	s.grenades.tiles=geometry
	for i in 140:
		advance(f,j)
		if j.delivered:break
	assert(j.delivered and s.relief.secured[side]==1)

func expired_flank(side):
	var f=case_for(side)
	var s=f[0]
	var host=f[2]
	var medic=f[4]
	host.people[1].lost=false
	host.people[1].at=START-f[5]*5.
	s.refresh_numbers()
	wall(f,7.,.0)
	var j=pickup(f)
	for i in 60:
		advance(f,j)
		if j.phase==R.PULL:break
	assert(j.phase==R.PULL)
	var incoming=j.source
	medic.notice_origin=START+f[5]*7.+Vector2.DOWN*16.
	medic.notice_until=s.tick+18
	host.link.other=incoming
	while s.tick<medic.notice_until-1:
		advance(f,j)
		assert(j.source==medic.notice_origin and j.phase==R.PULL and f[3].dragged)
	# Losing the local warning alone cannot turn exposed ground into cover.
	host.link.other=Vector2.INF
	for i in 23:
		advance(f,j)
		assert(j.source==medic.notice_origin and f[3].dragged and not j.delivered)
	host.link.other=incoming
	for i in 164:
		advance(f,j)
		if j.delivered:break
	assert(j.delivered and j.source==incoming and s.relief.pulls[side]==1)
	assert(s.relief.secured[side]==1)

func long_route(side):
	var f=case_for(side)
	var s=f[0]
	# No nearer cover exists on the approach. The route and subsequent
	# treatment take longer than the old 184-tick rescue time limit.
	wall(f,36.,3.8)
	var j=pickup(f)
	assert(j.drag and j.drag.length>35.)
	var began=-1
	for i in 305:
		advance(f,j)
		if j.phase==R.PULL and began<0:began=s.tick
		if j.delivered:break
	assert(began>0 and s.tick-began>184 and j.delivered)
	assert(not f[3].dragged and f[3].bleeding and s.relief.secured[side]==1)
	for i in S.Injury.DRESS_TICKS:advance(f,j)
	assert(not f[3].bleeding and f[3].treated)

func flank(side):
	var f=case_for(side)
	var s=f[0]
	# An active friendly line still defines the rear under flanking fire.
	f[2].people[1].lost=false
	f[2].people[1].at=START+f[5]*9.
	s.refresh_numbers()
	var source=START+Vector2.DOWN*26.
	var rear=E.rear_axis(s,f[2],START,source)
	assert(rear.dot(f[5])>.8)
	var route=E.new()
	route.pickup=START
	route.rear=rear
	assert(not route.behind(START+Vector2.UP*7.))
	assert(route.behind(START+f[5]*8.+Vector2.UP*3.))

func loaded_start(side):
	var f=case_for(side)
	var s=f[0]
	var axis=f[5]
	var grip=START+axis*E.GAP
	assert(E.start_clear(s,START,grip))
	# A narrow obstruction just beyond the helper is missed at rest.
	# Turning to an unobstructed bearing remains possible.
	var lip=grip+axis*.07
	s.grenades.add(Rect2(lip-Vector2(.025,.29),Vector2(.05,.58)),1.2,G.STONE)
	assert(E.clear(s,START,grip))
	assert(not E.start_clear(s,START,grip))
	assert(E.start_clear(s,START,START+axis.rotated(.94)*E.GAP))
	print("Loaded pair can reject a blocked first step and turn PASS ",side)

func _initialize():
	for side in 2:
		loaded_start(side)
		flank(side)
		expired_flank(side)
		long_route(side)
		rejected_sites(side)
		occupied_stop(side)
		physical_screen(side)
		blocked(side)
	print("Rear shelters, occupancy changes, turns, patient-first check and blocked route recovery PASS")
	quit()
