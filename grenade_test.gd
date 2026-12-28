extends SceneTree
var Patrol=load(get_script().resource_path.get_base_dir().path_join("encounter_fixture.gd"))
const Sim=preload("res://src/simulation.gd")
const Bomb=Sim.Grenades
const Org=Sim.Roster

func isolate(s,team:int,p:Vector2):
	var u=s.spawn(team,Org.INF,p,0)
	s.groups[team].append(u)
	for i in u.people.size():
		var m=u.people[i]
		m.lost=i>0
		m.at=p
		m.prev=p
		m.slot=Vector2.ZERO
	u.pos=p
	s.refresh_numbers()
	s.contact_system.prepare(s)
	return u

func decisions(team):
	var s=Sim.new()
	s.tick=50
	var a=isolate(s,team,Vector2(-12,-96))
	var b=isolate(s,1-team,Vector2(12,-96))
	var m=a.people[0]
	var ally=a.people[1]
	var enemy=b.people[0]
	m.heading=m.at.angle_to_point(enemy.at)
	var g=s.grenades
	Sim.Coordination.survey(s)
	assert(m.rival==enemy.identity and m.grenades==2)
	g.consider(s,a,m)
	assert(m.cast!=null and m.grenades==2)
	# Another member cannot reserve an already claimed destination.
	assert(not g.clear_zone(s,a,ally,m.cast.expected))
	ally.at=m.cast.expected
	ally.prev=ally.at
	ally.lost=false
	s.tick+=Bomb.WINDUP
	g.wind(s,a,m)
	assert(m.cast==null and g.live.is_empty() and m.grenades==2)
	ally.lost=true
	s.tick+=35
	g.consider(s,a,m)
	assert(m.cast!=null)
	s.apply_pressure(a,m,.05,false)
	assert(m.cast==null and m.grenades==2)
	s.tick+=34
	g.consider(s,a,m)
	assert(m.cast!=null)
	s.tick+=Bomb.WINDUP
	g.wind(s,a,m)
	assert(g.live.size()==1 and m.grenades==1 and m.threw==s.tick)
	var air=g.live.front()
	var pos=air.position
	var stock=m.ammo
	s.contact_system.advance(s,a)
	assert(m.fired!=s.tick and m.ammo==stock)
	assert(Sim.Formation.apply(s,team,[m.identity],Sim.Formation.SEPARATE).size()==1)
	assert(m.grenades==1 and g.live[0].position==pos)
	assert(Sim.Formation.apply(s,team,[m.identity],Sim.Formation.RETURN).size()==1)
	assert(m.grenades==1)
	m.lost=true
	enemy.at=Vector2(40,-96)
	for i in Bomb.FUSE:
		assert(g.bursts==0)
		s.tick+=1
		g.advance(s)
	assert(g.live.is_empty() and g.bursts==1 and g.rebounds>0 and enemy.hp==1.)
	assert(air.flat().distance_squared_to(air.expected)<.00001)
	m.lost=false
	enemy.at=b.pos
	Sim.Coordination.survey(s)
	s.tick+=220
	g.consider(s,a,m)
	assert(m.cast!=null)
	s.tick+=Bomb.WINDUP
	g.wind(s,a,m)
	assert(g.thrown[team]==2 and g.thrown[1-team]==0 and m.grenades==0)
	g.live.clear()
	s.tick+=220
	g.consider(s,a,m)
	assert(m.cast==null and g.live.is_empty())
	print("Reservation, late ally, interruption, regroup, finite stock, delayed blast at actual landing PASS")

func surfaces():
	var s=Sim.new()
	var g=s.grenades
	# Isolate the bounce and transmission probes from the village layout.
	for site in [Vector3i(14,-4,0),Vector3i(-14,4,1)]:
		var size=Sim.Road.SIZE
		g.add(Rect2(Vector2(site.x,site.y)-size*.5,size),1.198 if site.z==0 else 1.074,Bomb.STONE if site.z==0 else Bomb.TIMBER)
	var u=isolate(s,0,Vector2(13.,-4.))
	var m=u.people[0]
	var item=Bomb.Flight.new()
	item.team=0
	item.position=Vector3(12.91,.56,-4.)
	item.velocity=Vector3(12.,.0,.0)
	g.fly(s,item)
	assert(item.velocity.x<0. and item.position.x<13.46 and item.bumps>0)
	assert(s.events.back()[3]==Bomb.STONE)
	# A high trajectory at the same spot clears the cap stones.
	item.position=Vector3(12.91,2.1,-4.)
	item.velocity=Vector3(20.,.0,.0)
	g.fly(s,item)
	assert(item.position.x>14.54 and item.velocity.x>0.)
	# High walls completely screen a point. Lower stone and timber
	# attenuate only on the far side, regardless of cover assignment.
	item.position=Vector3(13.,.12,-4.)
	m.at=Vector2(15.,-4.)
	var stone=g.transmission(s,item,m)
	m.at=Vector2(13.,-2.)
	var open=g.transmission(s,item,m)
	item.position=Vector3(-15.,.12,4.)
	m.at=Vector2(-13.,4.)
	var wood=g.transmission(s,item,m)
	assert(0.<stone and stone<wood and wood<open and open==1.)
	item.position=Vector3(-1.,.12,-13.)
	m.at=Vector2(17.,-13.)
	assert(g.transmission(s,item,m)==0.)
	item.position=Vector3(13.,.12,-4.)
	m.at=Vector2(15.,-4.)
	var other=isolate(s,1,Vector2(13.,-2.)).people[0]
	var ally=u.people[1]
	ally.at=Vector2(13.,-6.)
	ally.lost=false
	# A same-side unit arriving after release is not immune. A soldier
	# on the other side of a wall is protected even without a seat.
	g.explode(s,item)
	assert(m.hp>.7 and m.hp<1. and (other.lost or other.wounded>0.) and (ally.lost or ally.wounded>0.))
	assert(s.events.back()[0]=="blast" and s.events.back()[4]==3)
	print("Wall rebound, clear arc, house block, exposed vs cover, friendly effects PASS")

func encounter(seed_value:int,crossing=false)->bool:
	var s=Sim.new()
	if crossing:Patrol.crossing(s,seed_value)
	else:s.start(seed_value)
	var stock={}
	for u in s.units:
		for m in u.people:
			stock[m.identity]=0 if u.kind==Org.AID else Bomb.STOCK
			assert(m.grenades==stock[m.identity])
	var released={}
	var landed=0
	var saw_warning=false
	# Cover-to-cover approaches may bring the last contacts into throwing
	# range late in the fight. Check the same stocks and fuses until the
	# actual battle deadline, victory, or a sustained exchange.
	for i in ceili(Sim.FIGHT_TIME/Sim.STEP):
		s.step()
		for event in s.events:
			if event[0]=="toss":
				var actor=s.contact_system.actors[event[2]]
				assert(actor.fired!=s.tick and not actor.refilling and actor.cast==null)
				stock[actor.identity]-=1
				assert(stock[actor.identity]>=0 and actor.grenades==stock[actor.identity])
				released[actor.identity]=s.tick
			elif event[0]=="blast":
				assert(s.tick-released[event[5]]==Bomb.FUSE)
				landed+=1
		for g in s.grenades.live:
			if g.warned:saw_warning=true
		for u in s.units:
			for m in u.people:
				assert(m.grenades==stock[m.identity])
				if m.cast:assert(m.fired!=s.tick and m.grenades>0 and not m.refilling)
		s.events.clear()
		if s.winner>=0 or (landed>=7 and s.grenades.thrown.min()>0):break
	assert(landed+s.grenades.live.size()==s.grenades.thrown[0]+s.grenades.thrown[1])
	# Rifle fire can keep the two lines outside throwing range for most
	# of the battle. Verify even a lone blast, then exercise the same
	# seed with both sides moving until we have a sustained exchange.
	if not crossing and s.winner>=0 and landed<2 and s.grenades.live.is_empty():
		if landed==1:assert(saw_warning)
		print("Defended approach ",seed_value," ended with ",landed," blasts. Checking the same seed with both sides advancing.")
		return encounter(seed_value,true)
	assert(saw_warning and landed>=2)
	print("Unscripted encounter ",seed_value," throws ",s.grenades.thrown," bursts ",landed," PASS")
	return s.grenades.thrown.min()>0

func _initialize():
	for kit in Org.BAG:
		assert(Sim.Contact.hit_score(kit,.85,10.)>Sim.Contact.hit_score(kit,.85,23.))
		assert(Sim.Contact.hit_score(kit,.85,23.)>Sim.Contact.hit_score(kit,.85,58.))
		assert(Sim.Contact.contact_loss(kit,10.,.9,.45)>Sim.Contact.contact_loss(kit,46.,.9,.45))
	for team in 2:decisions(team)
	surfaces()
	# A casualty during windup can legitimately prevent a whole side
	# from throwing in one battle. Require a real two-sided exchange
	# in this series as well as checking every fuse and inventory above.
	var exchanged=false
	for seed_value in [194407,194408,194409]:
		if encounter(seed_value):exchanged=true
	assert(exchanged)
	quit()
