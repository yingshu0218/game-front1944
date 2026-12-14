extends SceneTree
const Match=preload("res://src/simulation.gd")
const Trial=preload("res://src/test_drive.gd")

func _initialize():
	var s=Match.new()
	s.start(2,300,0)
	var t=Trial.new()
	var empty=.0
	var empty_time=.0
	for id in [0,6,1,2,3,4,5]:
		t.loaded=id==6
		t.setup(s,id%6,true)
		var v=t.car
		var m=v.drive
		var nose_up=.0
		var nose_down=.0
		for i in 168:
			var speed=v.speed
			t.advance(s)
			assert(s.valid(v.pos) and v.body==v.pos and not m.touched)
			assert(absf(v.speed-speed)<.56)
			nose_up=maxf(nose_up,m.bounce.z)
			nose_down=minf(nose_down,m.bounce.z)
		assert(nose_up>.006 and nose_down<-.006)
		assert(t.stage==5 and t.came_to_stop and t.distance>3. and v.speed<.001)
		if id==0:
			empty=t.distance
			empty_time=t.initial_time
		if id==6:
			assert(absf(t.start_kmh-28.8)<.01 and t.distance>empty+1. and t.initial_time>empty_time)
		print("Profile ",id,"  brake from %.2f km/h, %.2f m  start at %.1f s"%[t.start_kmh,t.distance,t.initial_time])
	for k in 6:
		t.setup(s,k,false)
		var v=t.car
		var p=v.pos
		for i in 12:t.advance(s,0.,1.)
		assert(v.pos==p)
		if k<4:
			assert(absf(v.angle)<.0001 and v.drive.steer>.5)
		else:
			assert(absf(v.angle)>.4 and absf(v.drive.spin)>.4)
		t.setup(s,k,false)
		for i in 31:t.advance(s,1.,0.)
		var cruising=v.speed
		assert(cruising>2.)
		for i in 7:t.advance(s,0.,0.)
		assert(v.speed<cruising and v.speed>cruising-.95)
		var saw_stop=false
		for i in 45:
			t.advance(s,-1.,0.)
			if v.speed==.0:saw_stop=true
			if v.drive.velocity<-.1:break
		assert(saw_stop and v.drive.velocity<-.1 and t.came_to_stop)
		var start=v.pos
		for i in 9:t.advance(s,-1.,.36)
		assert(v.pos.x<start.x and v.angle<.0 and not v.drive.touched)
		for i in 20:t.advance(s,0.,0.,true)
		assert(v.speed==0. and t.came_to_stop and t.distance>.0)
	print("Coasting, reversing, steering, pivoting, braking PASS")
	s=Match.new()
	s.start(2,300,0)
	s.editing=false
	var truck=s.fleet.car(0,0)
	for car in s.fleet.cars:
		car.auto=false
		car.active=car==truck
	s.fleet.order(s,truck,"move",Vector2(-34.,0.))
	for i in 25:s.fleet.step(s)
	assert(truck.speed>3.)
	var u=s.units[0]
	truck.unit=u
	truck.phase=s.fleet.DRIVE
	u.aboard=true
	s.fleet.order(s,truck,"hold")
	var p=truck.pos
	for i in 45:
		s.fleet.step(s)
		if truck.speed>.001:assert(u.aboard and u.pos==truck.pos)
	assert(not u.aboard and truck.speed==0. and truck.pos.distance_to(p)>1. and not truck.auto)
	print("Stop before disembarkation PASS")
	print("DRIVE PASS")
	quit()
