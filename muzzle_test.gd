extends SceneTree
## No camera, demo map or changes to the playing field are needed for the
## range checks. Use an empty lane along the edge of the existing ridge.
const Sim=preload("res://src/simulation.gd")
const Arms=preload("res://src/battle_support.gd")
const Steel=Arms.Steel
const Ranks=preload("res://src/ranks.gd")
const Gear=Sim.Gear
const Landing=Arms.Landing

func tank(x,team:int,p:Vector2,yaw:float):
	var v=Arms.Armor.new()
	v.team=team
	v.at=p
	v.before=p
	v.goal=p
	v.angle=yaw
	v.head=yaw
	v.mount=yaw
	x.armor.append(v)
	return v

func reach():
	for side in 2:
		var s=Sim.new(Sim.RIDGE)
		s.rng.seed=386+side
		var x=Arms.new()
		var a=Vector2(-127.,-86.)
		var b=Vector2(127.,-82.)
		var v=tank(x,side,a,.45)
		var target=tank(x,1-side,b,PI)
		v.goal=a+Vector2(37.,4.)
		assert(v.at.distance_to(target.at)>Gear.REACH.max())
		for i in 12:
			s.tick+=1
			x.drive(s,v)
			if x.rounds:break
		assert(v.reserve==21 and x.rounds.size()==1 and v.at==a)
		var shell=x.rounds.front()
		var mouth=Steel.turret(v,s.site.ground(a),.0)*Steel.barrel(v.pitch,.0)*Steel.gun_tip(side)
		assert(shell.point(.0).is_equal_approx(mouth) and s.events.back()[8]==Arms.flat(mouth))
		assert(s.air.trails[0].at.is_equal_approx(mouth))
		for i in shell.duration:
			s.tick+=1
			x.advance(s)
			x.drive(s,v)
		assert(x.rounds.is_empty() and x.impacts[Arms.GUN]==1 and target.hp<1. and v.hp==1.)
		assert(v.travel==.0 and x.fire_count[Arms.GUN]==1)
		print(v.team," tank, ",a.distance_to(b)," m, launch ",mouth," impact on opposing hull PASS")

func screening():
	for kind in 4:
		var s=Sim.new(Sim.RIDGE)
		var x=Arms.new()
		var a=Vector2(-100.,-90.)
		var v=tank(x,0,a,.0)
		var b=tank(x,1,a+Vector2(214.,.0),PI)
		match kind:
			0:
				assert(Steel.OPTICS==320. and Steel.MAIN_SPAN==288.)
				b.at.x=a.x+Steel.OPTICS+1.
				assert(not v.orders.observe(s,x,v).is_finite() and not v.orders.main_point.is_finite())
				b.at.x=a.x+Steel.MAIN_SPAN+1.
				assert(v.orders.observe(s,x,v).is_finite() and not v.orders.main_point.is_finite())
			1:s.grenades.add(Rect2(-30.,-92.,1.,4.),4.3,s.Grenades.HOUSE)
			# A gun can be masked even if the optic looks over the cap.
			2:s.grenades.add(Rect2(a.x+1.5,a.y-3.,.4,6.),2.93,s.Grenades.STONE)
			3:
				s.air.burst(s,Arms.p3(s,a+Vector2(67.,.0),.1),Arms.GUN,0)
				s.tick=15
				s.air.advance(s,x.wind)
		for step in 6:
			s.tick+=1
			x.drive(s,v)
		assert(x.rounds.is_empty() and v.reserve==22)
	print("Beyond range, building, obstructed barrel and smoke suppress firing PASS")

func rooftop():
	var s=Sim.new(Sim.RIDGE)
	var x=Arms.new()
	var a=Vector2(-101.,-89.)
	var v=tank(x,0,a,.17)
	v.reserve=0
	v.goal=Vector2(-80.,-89.)
	var u=s.spawn(1,Sim.Roster.INF,Vector2(40.,-80.),1)
	for i in u.people.size():
		u.people[i].lost=i>0
	var target=u.people[0]
	target.at=u.pos
	target.prev=u.pos
	s.refresh_numbers()
	s.contact_system.prepare(s)
	for j in 30:
		s.tick+=1
		x.drive(s,v)
		if x.fire_count[0]:break
	assert(x.fire_count[0]==1 and v.mg==419 and x.rounds.is_empty())
	assert(v.at.distance_to(target.at)<=Steel.SECOND_SPAN)
	var e=s.events.back()
	var ring=Steel.turret(v,s.site.ground(v.at),.0)
	var tip=ring*Steel.mount_frame(v.mount-v.head,v.mg_pitch)*Steel.MG_TIP
	assert(e[7]=="mount" and tip.distance_to(Vector3(e[8].x,e[9],e[8].y))<.001)
	assert(absf(v.mount-v.head)>.0001 and v.travel>.0)
	print("Independent moving pintle entered range at ",v.at.distance_to(target.at)," m, sloping trajectory PASS")

func mortar_report():
	var s=Sim.new(Sim.RIDGE)
	var x=Arms.new()
	var c=Arms.Crew.new()
	c.kind=Arms.MORTAR
	c.at=Vector2(-100.,-90.)
	c.unit=s.spawn(0,Sim.Roster.ENG,c.at,1,3)
	c.unit.station=c.kind
	for m in c.unit.people:
		m.at=c.at
		m.heading=.0
	c.unit.people.back().decision.scout=true
	c.reserve=3
	s.tick=20
	c.received=s.tick
	c.report=c.at+Vector2(Arms.MORTAR_REACH+1.,0.)
	x.operate(s,c)
	assert(c.reserve==3 and x.rounds.is_empty())
	c.report=c.at+Vector2(140.,0.)
	var observer=c.unit.people.back()
	observer.pressure.value=58.
	assert(Sim.Mind.radius(observer)>140. and Gear.effective_reach(observer,Arms.MORTAR_REACH)<140.)
	x.operate(s,c)
	assert(c.reserve==3 and x.rounds.is_empty())
	observer.pressure.value=.0
	x.operate(s,c)
	assert(c.reserve==2 and x.rounds.size()==1)
	print("Fresh mortar reports respect observer and tube limits PASS")

func people():
	var s=Sim.new(Sim.RIDGE)
	var u=s.spawn(0,Sim.Roster.INF,Vector2(-96.,-86.),0)
	var m=u.people[0]
	var bytes=PackedByteArray()
	bytes.resize(Ranks.ROW_BYTES)
	m.at=u.pos
	m.heading=.42
	m.aim_at=m.at+Vector2.from_angle(m.heading)*98.
	var id=Gear.build_id(m)
	var wide=Gear.width(id)
	var high=Gear.height(id)
	for kit in 8:
		Gear.equip(m,kit)
		for slot in [kit,kit+8]:
			var mesh=load("res://assets/company/prop_%d.res"%slot)
			var uv=mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
			var lip=-1.
			for coord in uv:
				if roundi(coord.x)==24:lip=coord.y
			assert(absf(lip-Gear.BARREL[kit])<.001)
		for pose in [.0,1.,2.58]:
			var start=Landing.muzzle(s,m,m.at,98.,pose)
			m.fired=s.tick
			m.fired_from=start
			m.fired_at=m.aim_at
			m.series_step=1
			var p=m.at-Vector2(.028,.013)
			var facing=m.heading-.04
			Ranks.write_bore(bytes,0,s,m,p,facing,.0,wide,high,1.,Gear.delay(kit,1)*10.)
			assert(bytes[125]==255)
			var q=p+Vector2(bytes[128],bytes[130]-127).rotated(facing)*(.01*wide)
			var visible=Vector3(q.x,bytes[129]*high*.01,q.y)
			assert(visible.distance_to(start)<.012)
			assert(absf(bytes[131]*.005-Gear.BARREL[kit])<.003)
	print("Eight props at both detail levels, 24 stance sockets and sub-tick interpolation PASS")

func _initialize():
	reach()
	screening()
	rooftop()
	mortar_report()
	people()
	quit()
