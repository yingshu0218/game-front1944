extends SceneTree
const Match=preload("res://src/simulation.gd")
func _initialize():
	var s=Match.new()
	s.start(1,300,0,85)
	var truck=s.fleet.car(0,0)
	var ambulance=s.fleet.car(0,1)
	var u=s.units[1]
	var origin=u.pos
	var goal=Vector2(38.,-46.)
	var n=s.troops.duplicate()
	s.command(s.units,"hold")
	for v in s.fleet.cars:s.fleet.order(s,v,"hold")
	assert(s.fleet.book(s,u,goal)=="")
	assert(s.fleet.book(s,s.units[2],goal)!="")
	s.command([u],"hold")
	assert(truck.unit==null and not u.waiting)
	assert(s.fleet.book(s,u,goal)=="")
	var boarded=false
	var frames=0
	for i in 400:
		s.step()
		if u.aboard:
			if not boarded:print("Boarded ",s.age, " from ", origin)
			boarded=true
			frames+=1
			assert(u.pos==truck.pos)
			assert(s.troops==n)
		assert(s.valid(truck.pos))
		if s.fleet.trips[0]>0:break
	print("arrival: ",u.pos," expected ",goal," delta ",u.pos.distance_to(goal), " time ",s.age)
	assert(boarded and frames>4 and not u.aboard and u.pos.distance_to(goal)<6)
	assert(s.fleet.carried[0]==u.people.size())
	assert(u.auto==false)
	# The drop-off can trigger additional calls elsewhere on the map.
	# In that situation either a nearby teammate or the ambulance can help.
	var injured=s.units[2]
	var m=injured.people[0]
	m.wounded=16.
	m.hp=0.
	s.refresh_numbers()
	s.fleet.order(s,ambulance,"auto")
	for i in 140:
		s.step()
		if m.wounded==0:break
	assert(not m.lost and m.wounded==0. and s.rescued[0]>0)
	# Exercise the ambulance separately, with one request and no competing calls.
	s=Match.new()
	s.start(2,300,0,85)
	s.units.clear()
	for v in s.fleet.cars:
		if v.kind>=2:s.fleet.armor.take_out(s,v,true)
		else:v.auto=false
	s.editing=false
	ambulance=s.fleet.car(0,1)
	injured=s.spawn(0,0,Vector2(-70.,44.),2)
	s.spawn(1,0,Vector2(92.,-63.),0)
	for squad in s.units:squad.auto=false
	m=injured.people[0]
	m.wounded=16.
	m.hp=0.
	s.refresh_numbers()
	var dist=ambulance.body.distance_to(m.at)
	assert(dist>Match.Fleet.TREAT_RADIUS*2.)
	s.fleet.order(s,ambulance,"auto")
	for i in 140:
		s.step()
		if m.wounded==0.:break
	print("rescue=",s.fleet.treated," at ",ambulance.pos," for ",m.at)
	assert(ambulance.body.distance_to(m.at)<=Match.Fleet.TREAT_RADIUS)
	assert(s.fleet.treated[0]==1 and not m.lost and m.wounded==0.)
	s=Match.new()
	s.start(1,400,0,19)
	for i in 1400:
		s.step()
		if i%250==0:print("AUTO ",s.age, " trips ",s.fleet.trips," aid ",s.fleet.treated, " changes ",s.shifts)
		for v in s.fleet.cars:assert(s.valid(v.pos))
	assert(s.fleet.trips.min()>=1)
	assert(s.shifts.max()>0)
	print("FLEET PASS")
	quit()
