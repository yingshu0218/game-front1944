extends SceneTree
const Match=preload("res://src/simulation.gd")
const Duel=preload("res://src/duel.gd")
const Tank=preload("res://src/tank.gd")
var s
var d
func setup():
	s=Match.new()
	s.start(2,300,0,1944)
	d=Duel.new()
	d.setup(s,0)
func advance(n):
	for k in n:
		s.tick+=1
		s.contact_system.prepare(s)
		s.fleet.armor.step(s)
func _initialize():
	setup()
	assert(s.troops==[12,9] and s.fleet.mobile.size()==2)
	var both=false
	var wrecks=0
	var blooms=0
	for i in 490:
		d.advance(s)
		for e in s.events:
			if e[0]=="wreck":wrecks+=1
			if e[0]=="tank_bloom":blooms+=1
			if e[0]!="vehicle_shot":continue
			var main=e[7]=="main"
			assert(main or e[7]=="mount")
			assert(s.contact_system.legal(s,e[1],e[2],Tank.MAIN_SPAN if main else Tank.SECOND_SPAN))
			assert((main and e[10]>0) or (not main and e[10]==0))
		s.events.clear()
		for car in d.cars:
			var a=car.dual
			if s.tick==18:assert(a.rounds==1 and a.pending.size()==1)
			if s.tick<=22:assert(car.hp==155 and a.impacts==0)
			if s.tick==23:assert(a.impacts==1 and car.hp<155.)
			if a.secondary>=0 and a.primary==-4:both=true
		if d.result>=0:break
	assert(both and d.result>=0 and wrecks>0 and wrecks==s.fleet.armor.losses[0]+s.fleet.armor.losses[1])
	for car in d.cars:
		assert(car.dual.pulses>=10 and car.dual.rounds>=3)
		print(car.display()," main=",car.dual.rounds," mount=",car.dual.pulses," hits=",car.dual.impacts)
	assert(blooms==d.cars[0].dual.rounds+d.cars[1].dual.rounds)
	var stop=s.tick
	d.advance(s)
	assert(stop==s.tick)
	setup()
	s.units.clear()
	var v=d.cars[0]
	var rival=d.cars[1]
	v.body=Vector2(-66.,-95.)
	rival.body=Vector2(66.1,-95.)
	v.cool=.0
	rival.cool=99.
	assert(s.sight.clear(v.body,rival.body))
	advance(8)
	assert(v.dual.rounds==0 and not v.contact)
	rival.body.x=66.
	advance(1)
	assert(v.dual.rounds==1 and v.contact)
	advance(4)
	assert(rival.hp==155.)
	advance(1)
	assert(rival.hp>120. and rival.hp<140.)
	s.fleet.armor.take_out(s,rival,true)
	v.cool=99.
	var u=s.spawn(1,0,Vector2(18.1,-95.),1)
	for i in u.people.size():
		var m=u.people[i]
		m.lost=i!=0
		m.at=u.pos
	s.refresh_numbers()
	advance(10)
	assert(v.dual.pulses==0)
	u.pos.x=18.
	u.people[0].at=u.pos
	advance(1)
	assert(v.dual.pulses==1 and v.dual.left>0)
	v.cool=0.
	advance(1)
	assert(v.dual.rounds==2 and v.dual.pulses==2)
	s.sight.add(Rect2(-5.,-98.,2.,6.))
	advance(43)
	assert(not v.contact and v.dual.left==0 and v.dual.pulses==2 and v.dual.rounds==2)
	assert(v.dual.impacts==1 and v.dual.pending.is_empty())
	print("TANK PASS. Dual events, deferred impact, cutoffs, interrupted visibility, loss and finish at ",stop)
	quit()
