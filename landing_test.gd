extends SceneTree
const Sim=preload("res://src/simulation.gd")
const Landing=preload("res://src/shot_landing.gd")

func _initialize():
	var s=Sim.new()
	s.start(Sim.FIELD,300,0,8721)
	var start=Vector2(-44.,-96.)
	var aim=Vector2(35.,-96.)
	var where=[]
	var blocked=0
	var original_state=s.rng.state
	for i in 360:
		var e=Landing.sample(s,start,aim,.14,(i+.3)/360.,31,1.02)
		assert(e==Landing.sample(s,start,aim,.14,(i+.3)/360.,31,1.02))
		if e.w==Landing.ACTOR:assert(Vector2(e.x,e.z).distance_to(aim)<.26)
		else:where.append(Vector2(e.x,e.z))
	assert(s.rng.state==original_state)
	assert(where.any(func(p):return p.y<aim.y-1.) and where.any(func(p):return p.y>aim.y+1.))
	assert(where.any(func(p):return p.x<aim.x-1.) and where.any(func(p):return p.x>aim.x+1.))
	var wall=Rect2(22.,-95.7,2.,6.)
	s.sight.add(wall)
	assert(s.sight.clear(start,aim))
	for i in 160:
		var sample=Landing.sample(s,start,aim,.0,(i+.3)/160.,71,1.15)
		assert(sample.w!=Landing.ACTOR)
		if sample.w==Landing.WALL:
			blocked+=1
			assert(sample.x<=wall.end.x+.001 and sample.x>=wall.position.x-.001 and sample.y>.2)
	assert(blocked>25)
	print("Spread on both sides, depth variation, repeatability and ",blocked," wall landings PASS")

	# Isolate two actors and collect genuine game events. A miss cannot
	# change the other actor's health even when the camera is absent.
	var misses=0
	var hits=0
	var points={}
	for seed0 in range(701,711):
		s=Sim.new()
		s.start(Sim.FIELD,300,0,seed0)
		for v in s.fleet.cars:
			if v.kind>=2:s.fleet.armor.take_out(s,v,true)
			v.auto=false
		s.units.clear()
		var a=s.spawn(0,0,start,0)
		var b=s.spawn(1,2,aim,0)
		for u in s.units:
			u.auto=false
			for i in u.people.size():
				var m=u.people[i]
				m.lost=i!=0
				m.slot=Vector2.ZERO
				m.at=u.pos
				m.prev=m.at
		s.refresh_numbers()
		for t in 1100:
			var before=b.people[0].hp
			s.step()
			for e in s.events:
				if e[0]!="shot":continue
				var p=e[11]
				assert((p.w==Landing.ACTOR)==e[5])
				if not e[5]:
					misses+=1
					assert(before==b.people[0].hp)
					assert(e[2].distance_to(Vector2(p.x,p.z))>.3)
					points[Vector2(p.x,p.z)]=true
				else:
					assert(b.people[0].hp<before)
					hits+=1
			s.events.clear()
			if s.winner>=0:break
	assert(points.size()==misses and misses>30 and hits>=5)
	print(misses," distinct misses without damage and ",hits," hit events with damage PASS")
	quit()
