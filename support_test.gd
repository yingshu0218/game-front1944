extends SceneTree
const Sim=preload("res://src/simulation.gd")
const Arms=preload("res://src/battle_support.gd")
func _initialize():
	var s=Sim.new(Sim.RIDGE)
	s.start(194407,.0,true)
	var x=s.support
	var c=x.posts[0]
	var m=c.unit.people[0]
	var a=Vector2(-95.,-51.)
	var b=a+Vector2(20.,0.)
	var centre=a.lerp(b,.5)
	m.at=centre+Vector2(.68,0.)
	var far=c.unit.people[1]
	far.at=centre+Vector2(.0,Arms.RADIUS[Arms.MORTAR]+.2)
	x.detonate(s,Arms.p3(s,centre,.48),Arms.MORTAR,1)
	assert(m.lost or m.wounded>0. or m.hp<.3)
	assert(far.hp==1. and not far.lost and x.affected==1)
	c.unit.people[2].at=far.at+Vector2(1.31,0)
	x.operate(s,c)
	assert(c.gunner==1 and far.kit==s.Roster.US_SUPPORT)
	s.tick=11
	x.advance(s)
	assert(s.sight.clear(a,b) and not s.sight.observed(a,b))
	s.tick=58
	x.advance(s)
	assert(s.sight.smoke.is_empty() and s.sight.observed(a,b))
	print("Blast falloff, gun handoff and temporary obscuration PASS")
	var d=s.groups[1][0].people[0]
	var id=d.seat
	var p=s.walls.by_slot[id].at
	var l=Arms.p3(s,p-Vector2.RIGHT,.42)
	var r=l+Vector3.RIGHT*2.
	assert(not s.valid(p) and s.grenades.obstruction(l,r)!=null)
	x.lose_cover(s,p)
	assert(x.broken.has(p) and not s.walls.by_slot.has(id) and s.behavior.destroyed.has(id))
	assert(d.seat==-1 and not d.settled and not d.cover and not s.behavior.taken.has(id))
	assert(s.valid(p) and s.grenades.obstruction(l,r)==null)
	for list in s.behavior.bins.values():assert(id not in list)
	var box=x.stores.keys()[0]
	x.detonate(s,Arms.p3(s,box,.37),Arms.GUN,0)
	assert(x.broken.has(box) and x.cookoffs.size()==1)
	s.tick+=5
	x.advance(s)
	assert(x.impacts[Arms.WRECK]==0)
	s.tick+=1
	x.advance(s)
	assert(x.impacts[Arms.WRECK]==1 and x.cookoffs.is_empty())
	print("Vacated slots, open path, collision removal and delayed detonation PASS")
	var v=x.armor[0]
	x.detonate(s,Arms.p3(s,v.at,1.),Arms.GUN,1)
	assert(v.hp>0. and v.hp<.6)
	x.detonate(s,Arms.p3(s,v.at,1.),Arms.GUN,1)
	assert(v.hp==0. and v.destroyed==s.tick and x.impacts[Arms.WRECK]==2)
	var old=Sim.new(Sim.COAST)
	old.start()
	assert(old.initial==[74,29] and not old.support)
	for scene in [Sim.RIDGE,Sim.COAST,Sim.VILLAGE]:
		var match0=Sim.new(scene)
		# Start with weapons emplaced to test all ammunition accounts under fire.
		match0.start(194407,.0,true)
		var y=match0.support
		assert(match0.initial==([80,35] if scene==Sim.COAST else [44,35]) and y.posts.size()==4)
		assert(y.armor.size()==(1 if scene==Sim.COAST else 2))
		for i in match0.land.get("bunkers",[]):
			var bay=match0.site.SECTIONS[i]
			assert(not y.weak.has(Vector2(bay.x,bay.y)))
		for station in y.posts:
			for man in station.unit.people:
				assert(match0.valid(man.at))
				for peer in station.unit.people:
					if peer!=man:assert(man.at.distance_to(peer.at)>1.)
		var rounds=0
		var shells=0
		var main=0
		var mount=0
		var last=0
		for j in 395:
			match0.step()
			for e in match0.events:
				if e[0]=="shot" and match0.contact_system.owners[e[9]].station==1:rounds+=1
				if e[0]=="vehicle_shot":
					if e[7]=="main":main+=1
					if e[7]=="mount":mount+=1
					if e[7]=="mortar":shells+=1
			match0.events.clear()
			for vehicle in y.armor:
				assert(y.room(match0,vehicle,vehicle.at,vehicle.angle))
				assert(vehicle.at.distance_to(vehicle.before)<.45)
			if match0.winner>=0:break
			last=match0.tick
		assert(rounds>0 and main>0 and shells>0)
		assert([mount,rounds,shells,main]==y.fire_count)
		var stores=0
		var belts=0
		for post in y.posts:
			if post.kind==Arms.MORTAR:
				stores+=post.reserve
				continue
			var gunner=post.unit.people[post.gunner]
			var capacity=match0.Gear.CAPACITY[gunner.kit]
			belts+=capacity*((5 if post.team==0 else 8)-post.reserve)+capacity-gunner.ammo
		assert(rounds==belts)
		assert(stores+shells==29)
		for vehicle in y.armor:
			main-=22-vehicle.reserve
			mount-=420-vehicle.mg
		assert(main==0 and mount==0)
		print(match0.site.TITLE," ticks ",last," shots ",y.fire_count," impacts ",y.impacts," destroyed ",y.broken.size())
	print("Combined arms PASS")
	quit()
