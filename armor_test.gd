extends SceneTree
const Match=preload("res://src/simulation.gd")
const Armor=preload("res://src/armor.gd")
# Check presence without tying the outcome to the lifetime of a specific
# vehicle in the subsequent 500-person match. Use the actual capture logic.
func check_presence():
	var s=Match.new()
	s.start(Match.LAB,500,0,1802)
	var car=s.fleet.car(0,2)
	s.capture()
	assert(s.heads[0][1]==0 and s.heads[1][1]==0 and s.owner[1]==-1)
	s.fleet.order(s,car,"move",Vector2(-2,1))
	for i in 129:s.capture()
	assert(s.heads[0][1]==Armor.WEIGHT[car.kind] and s.heads[1][1]==0)
	assert(s.owner[1]==0 and s.score[0]>0)
	s.fleet.armor.take_out(s,car,true)
	s.capture()
	assert(s.heads[0][1]==0)

func _initialize():
	check_presence()
	var s=Match.new()
	s.start(2,500,0,1802)
	var army=s.fleet.armor
	assert(s.fleet.cars.size()==12 and army.roster.size()==8)
	assert(s.troops==[250,250])
	var car=s.fleet.car(0,2)
	var partner=s.fleet.car(0,3)
	var tank=s.fleet.car(1,4)
	var heavy=s.fleet.car(1,5)
	for v in s.fleet.cars:
		assert(v==s.fleet.car(v.team,v.kind))
		assert(s.valid(v.body))
		if v.kind>=2:
			assert(v.active and v.hp==Armor.INTEGRITY[v.kind])
		v.auto=false
	s.fleet.order(s,car,"move",Vector2(-2,1))
	army.take_out(s,heavy,true)
	assert(army.ready_count(1)==3 and army.losses[1]==0)
	army.activate(s,heavy,heavy.base)
	assert(army.ready_count(1)==4)
	s.fleet.order(s,partner,"move",Vector2(-54.,4.))
	var u=s.units[4]
	s.move([u],Vector2(-54.,-2.))
	u.morale=24.
	s.editing=false
	s.command(s.units,"hold")
	for i in 129:
		s.step()
		if i==0:assert(s.heads[0][1]==Armor.WEIGHT[car.kind] and s.control[1]>0)
		if not car.active:assert(s.heads[0][1]==0)
	# The vehicle can leave play before the center is fully claimed.
	assert(s.control[1]>0)
	if car.active:assert(s.owner[1]==0 and s.score[0]>0)
	assert(army.assists[0]>0 and u.inspired>0)
	assert(not army.assign(tank,u))
	assert(army.assign(partner,u))
	for i in 21:s.step()
	assert(partner.escort==u)
	s.fleet.order(s,partner,"auto")
	assert(partner.escort==null)
	s.fleet.order(s,tank,"move",Vector2(7.,0.))
	for i in 230:s.step()
	assert(army.contests.min()>0 and car.hp<Armor.INTEGRITY[2])
	if car.active:car.hp=.01
	for i in 55:s.step()
	assert(not car.active and car.disabled and car.hp==0.)
	# Several vehicles can now be lost in the same engagement.
	var casualties=army.roster.filter(func(v):return v.team==0 and v.disabled)
	assert(army.losses[0]==casualties.size() and casualties.has(car))
	assert(not army.replace_car(s,car).is_empty())
	var b=Match.new()
	b.start(0,300,0,793)
	var x=b.fleet.car(0,2)
	b.fleet.armor.take_out(b,x)
	assert(not b.fleet.armor.replace_car(b,x).is_empty())
	assert(b.build(0,1,Vector2(-122.,-28.))=="")
	for i in 83:b.step()
	var cost=b.supplies[0]
	assert(b.fleet.armor.replace_car(b,x).is_empty())
	assert(not b.fleet.armor.replace_car(b,x).is_empty())
	assert(b.supplies[0]==cost-Armor.SUPPLY[x.kind])
	for i in 181:b.step()
	assert(b.fleet.armor.reinforcements[0]==1 and x.active)
	print("ARMOR PASS. Sandbox, presence, aura, follow, loss, supply, replacement.")
	quit()
