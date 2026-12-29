extends SceneTree
## Exercise the deployed tank controller directly, without camera or HUD.
const Sim=preload("res://src/simulation.gd")
const Arms=preload("res://src/battle_support.gd")
const Order=Arms.Command
const ORIGIN=Vector2(-114.,-86.)

func tank(x,team:int,p:Vector2):
	var v=Arms.Armor.new()
	v.team=team
	v.at=p
	v.goal=p+Vector2.RIGHT*(66. if team==0 else -66.)
	v.angle=PI*team
	v.mount=v.angle
	v.head=v.angle
	x.armor.append(v)
	return v

func soldier(s,team:int,p:Vector2):
	var u=s.spawn(team,Sim.Roster.INF,p,0)
	for i in u.people.size():u.people[i].lost=i!=0
	u.people[0].at=p
	u.people[0].prev=p
	s.refresh_numbers()
	s.contact_system.prepare(s)
	return u.people[0]

func step(s,x,v):
	s.tick+=1
	s.reflex.begin(s)
	var first=s.events.size()
	x.drive(s,v)
	s.reflex.collect(s,first)
	assert(v.at.distance_to(v.before)<.45 and x.room(s,v,v.at,v.angle))
	assert(absf(angle_difference(v.last_angle,v.angle))<.05)

func blocked():
	for tall in [false,true]:
		var s=Sim.new(Sim.RIDGE)
		var x=Arms.new()
		var v=tank(x,0,ORIGIN)
		var enemy=tank(x,1,Vector2(100.,ORIGIN.y))
		v.reload_at=9
		step(s,x,v)
		assert(v.orders.main_kind==Order.ARMOR)
		# The lower obstruction blocks only the tube. The taller one
		# hides the target entirely after the first observation.
		s.grenades.add(Rect2(-71.,-88.,1.,4.),4.5 if tall else 2.69,s.Grenades.HOUSE)
		var moved=false
		for j in 110:
			step(s,x,v)
			if v.orders.changing:moved=true
			if not x.rounds.is_empty():break
			assert(v.reserve==22)
		assert(moved and x.rounds.size()==1 and absf(v.at.y-ORIGIN.y)>2.)
		assert(x.visible(s,x.rounds[0].start,x.p3(s,enemy.at,2.04)))
		assert(x.rounds[0].finish.distance_to(x.p3(s,enemy.at,2.04))<.57)
		var firing_point=v.at
		for j in 24:step(s,x,v)
		assert(firing_point.distance_to(v.at)<.3 and not v.orders.changing and v.reserve==21)
		print("Occlusion ",tall," displaced ",snappedf(firing_point.distance_to(ORIGIN),.1)," m, reacquired on step ",v.last," and held through reload PASS")

func memory():
	var s=Sim.new(Sim.RIDGE)
	var x=Arms.new()
	var v=tank(x,0,ORIGIN)
	var enemy=tank(x,1,Vector2(89.,-86.))
	v.reload_at=6
	step(s,x,v)
	var seen=v.orders.contact
	var cloud=Arms.Air.Cloud.new()
	cloud.at=Vector2(-40.,-86.)
	cloud.radius=7.
	s.sight.smoke.append(cloud)
	enemy.at.y+=8.
	for j in 8:
		step(s,x,v)
		assert(v.at==ORIGIN and v.orders.contact==seen and not v.orders.main_point.is_finite())
	assert(v.reserve==22 and not v.orders.changing)
	s.sight.smoke.clear()
	for j in 4:step(s,x,v)
	assert(v.at==ORIGIN and x.rounds.size()==1 and absf(x.rounds[0].finish.z-enemy.at.y)<.57)
	print("Brief smoke, stale contact, no tracking or shots until reacquired PASS")

func weapons():
	var s=Sim.new(Sim.RIDGE)
	s.rng.seed=447
	var x=Arms.new()
	var v=tank(x,0,ORIGIN)
	var b=tank(x,1,Vector2(92.,-86.))
	var m=soldier(s,1,Vector2(-28.,-70.))
	var first=-1
	for j in 15:
		step(s,x,v)
		if v.secondary==s.tick and first<0:first=s.tick
	assert(v.reserve==21 and x.rounds[0].finish.distance_to(x.p3(s,b.at,2.04))<.57)
	assert(first>0 and v.mg<=416 and absf(angle_difference(v.mount,v.head))>.08)
	assert(s.reflex.landings>0 and m.pressure.value>.0)
	assert(v.at==ORIGIN and v.reload_at>s.tick)
	print("Simultaneous armor strike and separate roof burst, ",420-v.mg," rounds, suppression ",snappedf(m.pressure.value,.1)," PASS")

func safety():
	var s=Sim.new(Sim.RIDGE)
	var x=Arms.new()
	var v=tank(x,0,ORIGIN)
	var b=tank(x,1,Vector2(20.,-86.))
	var guard=soldier(s,0,b.at+Vector2.UP*8.)
	var friendly=soldier(s,0,Vector2(-12.,-68.))
	for j in 14:step(s,x,v)
	assert(x.rounds.is_empty())
	var m=soldier(s,1,Vector2(-12.,-86.))
	friendly.at=m.at-Vector2.RIGHT*3.
	for j in 10:step(s,x,v)
	assert(v.mg==420 and v.reserve==22)
	friendly.at.y+=18.
	guard.at.y-=15.
	for j in 4:step(s,x,v)
	assert(v.reserve==21 and v.mg<420)
	print("Friend in blast area, friend crossing gun lane, safe resumption PASS")

func beach():
	var s=Sim.new(Sim.COAST)
	s.start(194407,.0,true)
	var x=s.support
	var v=x.armor[0]
	assert(x.bays.size()==2)
	v.orders.observe(s,x,v)
	assert(v.orders.main_kind!=Order.PORT)
	var m=s.groups[1][0].people[2]
	m.rise=1.
	m.fired=0
	m.motion.x=.3
	var w=s.walls.by_slot[m.seat]
	var p=x.p3(s,Vector2(-44.,-5.),1.4)
	var foot=soldier(s,1,x.flat(p))
	foot.fired=0
	v.orders.observe(s,x,v)
	assert(v.orders.main_kind==Order.PORT and x.flat(v.orders.main_point).distance_to(w.at)<.1)
	var b=tank(x,1,Vector2(-39.,-27.))
	v.orders.observe(s,x,v)
	assert(v.orders.main_kind==Order.ARMOR and v.orders.mg_id>=0)
	b.hp=.0
	for j in 14:
		step(s,x,v)
		if x.rounds:break
	assert(v.reserve==21 and x.flat(x.rounds[0].finish).distance_to(w.at)<2.65)
	print("Hidden garrison ignored, visible armor > manned port > exposed infantry PASS")

func support_line():
	var s=Sim.new(Sim.RIDGE)
	var x=Arms.new()
	var v=tank(x,0,ORIGIN)
	var line=[]
	for i in 3:
		var p=ORIGIN+Vector2(93. if i==0 else 30.,(i-1)*7.)
		var m=soldier(s,0,p)
		var u=s.contact_system.owners[m.identity]
		line.append(m)
		s.groups[0].append(u)
	s.set_objective(s.groups[0],Vector2(71.,-86.),0,true)
	for j in 30:step(s,x,v)
	assert(v.at==ORIGIN)
	for i in [1,2]:line[i].at.x+=35.
	for j in 125:step(s,x,v)
	assert(v.at.x>ORIGIN.x+10. and line[1].at.x-v.at.x>Order.SCREEN and v.speed==.0)
	print("No chase after lone scout, support followed two squads, rear gap ",snappedf(line[1].at.x-v.at.x,.1)," m PASS")

# A start outside the enemy gun envelope can also put the objective
# farther away than our own range plus any single lateral search.
func distant_assault():
	var s=Sim.new(Sim.PINE)
	s.start(194407,Sim.Opening.DISTANCE,true)
	var x=s.support
	var v=x.armor[s.attacker]
	var start=v.at
	var reserve=v.reserve
	assert(start.distance_to(s.POSTS[0])>Arms.Steel.MAIN_SPAN+24.)
	for i in 2:
		var u=s.groups[s.attacker][i]
		for m in u.people:m.at.x+=84.
		for n in 35:step(s,x,v)
		if i==0:assert(v.at==start)
	assert(v.at.x>start.x+4. and v.orders.advancing and not v.orders.changing)
	assert(v.reserve==reserve and v.orders.main_kind==Order.NONE)
	print("Distant objective followed the infantry screen without premature fire PASS")

func _initialize():
	distant_assault()
	blocked()
	memory()
	weapons()
	safety()
	beach()
	support_line()
	quit()
