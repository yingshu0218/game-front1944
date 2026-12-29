extends SceneTree
## Exercise the actual single-player terrain, garrison, shots and walking
## code. Isolate navigation in the grade check to separate it from attrition.
const Sim=preload("res://src/simulation.gd")
const Site=Sim.Coast
const H=Site.HEIGHT
var errors=0

func check(condition:bool,message:String):
	if condition:return
	printerr("FAIL ",message)
	errors+=1

func defense(s):
	var dug=0
	var bags=0
	for u in s.groups[1].slice(0,3):
		for m in u.people:
			check(m.settled and s.valid(m.at) and u.mission.contains(m.at),"position "+str(m.identity))
			check(is_equal_approx(Site.ground(m.at),H-Site.DEPTH),"trench elevation "+str(m.at))
			check(s.behavior.screens(m.seat,m.at,m.at+Vector2.LEFT*32.),"exposed post")
			if s.behavior.source[m.seat]=="机枪碉堡":dug+=1
			elif s.behavior.source[m.seat]==Sim.Works.TRENCH:bags+=1
			check(s.walls.by_slot[m.seat].base==H,"support elevation")
	check(dug==6 and bags==21,"bunker crews and bag posts")
	for i in 2:
		var m=s.groups[1][2*i].people[2]
		check(m.kit==Sim.Roster.SUPPORT and s.behavior.source[m.seat]=="机枪碉堡","gunner")
		var a=Vector3(m.at.x,H+.92,m.at.y)
		var b=a+Vector3.LEFT*4.
		check(s.grenades.obstruction(a,b)==null,"slit closed")
		for offset in [-.54,.75]:
			var d=Vector3.UP*offset
			var hit=s.grenades.obstruction(a+d,b+d)
			check(hit!=null and hit[2]==Sim.Grenades.STONE,"concrete face")
		check(s.grenades.obstruction(a+Vector3.UP*3.,a)!=null,"roof collision")
		check(not s.sight.clear(m.at,m.at+Vector2.DOWN*7.),"side exit")
		check(s.sight.clear(m.at,m.at+Vector2.RIGHT*7.),"rear exit")
	for z in [-46,0,44]:
		var edge=Site.SEA_LIMIT+Site.inlet(z)
		check(not s.valid(Vector2(edge-4.,z)) and s.valid(Vector2(edge+4.,z)),"water boundary")
	check(Site.ground(Vector2(-34.,0.))<.2 and Site.ground(Vector2(16.,0.))==H,"two levels")
	print("Bunkers, open ports, roof and high parapets ",dug,"/",bags)

func trench_walk(s):
	# Flood only the depressed walkable cells. No crossing the open top.
	var pool={Vector2i(-6,-24):true}
	var queue=[Vector2i(-6,-24)]
	for pos in queue:
		for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.UP]:
			var p=pos+d
			if pool.has(p) or Site.trench(p)>-.29 or not s.valid(Vector2(p)):continue
			if not s.sight.clear(pos,p):continue
			pool[p]=true
			queue.append(p)
	for u in s.groups[1].slice(0,3):
		for m in u.people:
			check(pool.has(Vector2i(m.at.round())),"disconnected "+str(m.at))
	print("Continuous sunken route ",pool.size()," navigable samples")

func climb(j):
	var s=Sim.new(Sim.COAST)
	var p=Vector2(Site.FOOT,Site.lane_z(j,Site.FOOT))
	var q=Vector2(Site.CREST,Site.lane_z(j,Site.CREST))
	var route=s.grid.get_point_path(s.cell(p),s.cell(Vector2.ZERO))
	check(route.size()>4,"pass to flag")
	var u=s.spawn(0,0,p,j)
	u.people.resize(1)
	u.alive=1
	var m=u.people[0]
	m.slot=Vector2.ZERO
	m.home_slot=m.slot
	m.at=p
	m.prev=p
	s.groups[0].append(u)
	s.contact_system.prepare(s)
	s.set_objective([u],q,0,true)
	for i in 140:
		s.tick+=1
		u.mission.plan(s,u)
		s.spacing.prepare(s)
		s.march(u)
		s.move_people()
		check(s.valid(m.at) and absf(Site.ground(m.at)-Site.ground(m.prev))<.29,"jump "+str(m.at))
		if m.at.x> -26. and m.at.x< -12.:
			check(Site.lane(s.world(s.cell(m.at)))==j,"left pass")
		if m.at.distance_to(q)<1.15:break
	check(m.at.distance_to(q)<1.15 and Site.ground(m.at)>4.2,"ascent "+str(j))
	print("Climb ",j," steps ",s.tick," height ",Site.ground(m.at))

func fire(s):
	var guns=[0,0]
	var pitch_seen=[false,false]
	var low=0
	var trace=0
	for t in 325:
		s.step()
		for e in s.events:
			if e[0]!="shot" or e[3]!=1:continue
			var m=s.contact_system.actors[e[9]]
			if m.home==3 or m.seat<0 or not m.settled:continue
			var src=s.behavior.source[m.seat]
			if src not in [Sim.Works.TRENCH,"机枪碉堡"]:continue
			var path=e[12]
			if path.end.x>Site.FOOT or path.muzzle.y<H+.69 or path.muzzle.y-path.end.y<1.:continue
			if src==Sim.Works.TRENCH:low+=1
			elif m.kit==Sim.Roster.SUPPORT and m.home in [0,2]:
				guns[m.home/2]+=1
				if m.sight_pitch<-.02:pitch_seen[m.home/2]=true
				check(path.muzzle.y<H+Site.SLIT,"muzzle above opening")
			trace+=1
		s.events.clear()
		if guns.min()>=3 and low>=12:break
	check(guns.min()>0 and low>0,"real shots descending from both guns and parapets")
	check(not false in pitch_seen,"gun pose follows downward aim")
	print("Downhill fire at ",s.tick," bunker MGs ",guns," sandbags ",low," total ",trace)

func _initialize():
	var s=Sim.new(Sim.COAST)
	s.start(194407,Sim.Opening.DISTANCE)
	for u in s.groups[0]:
		for m in u.people:
			check(s.valid(m.at),"landing area "+str(m.at))
	check(s.initial==[74,29] and s.units.size()==11,"roster")
	defense(s)
	trench_walk(s)
	for j in 3:climb(j)
	for y in [-42,-26,-16,8,18,24,44]:
		check(not s.valid(Vector2(-18,y)),"cliff traversal")
	# Use a ground-only ray at the base of a steep face, clear of buildings.
	var foot=Vector2(-23.,-16.)
	var back=Vector2(-3.,-16.)
	check(not Site.clear_ground(foot,back),"view through ridge")
	var hit=s.grenades.obstruction(Vector3(-23.,1.1,-16.),Vector3(-10.,H-.2,-16.))
	check(hit!=null and hit[2]==Sim.Grenades.EARTH,"shot through cliff")
	fire(s)
	print("Coastal field validation ","PASS" if not errors else "FAIL")
	quit(1 if errors else 0)
