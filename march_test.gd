extends SceneTree
## Play the actual opening with the live map, combatants and match clock.
const Sim=preload("res://src/simulation.gd")
const Org=Sim.Roster

func width(u)->float:
	var high=-INF
	var low=INF
	for m in u.people:
		high=maxf(high,m.at.y)
		low=minf(low,m.at.y)
	return high-low

func opening(scenario:int,seed_value:int):
	var s=Sim.new(scenario)
	s.start(seed_value,Sim.Opening.DISTANCE)
	if scenario==Sim.RIDGE:
		# Supply exactly the same decorative trunk positions as the live view.
		var forest=preload("res://src/ridge_mesh.gd").new()
		forest.build(s).free()
		s.opening.index_trees(s,forest.forest_feet)
	var hedges=[]
	for row in s.land.shelter:
		var size=Vector2(row[2],row[3])
		hedges.append(Rect2(Vector2(row[0],row[1])-size*.5,size).grow(.35))
	var attackers=s.groups[Org.US]
	var defenders=s.groups[1]
	var start={}
	var anchors=[]
	var narrow=[]
	var distance={}
	for u in attackers:
		anchors.append(u.pos)
		narrow.append(width(u))
		assert(is_equal_approx(s.site.ATTACK[u.lane].x-u.pos.x,28.))
		for m in u.people:
			assert(s.valid(m.at))
			start[m.identity]=m.at
			distance[m.identity]=.0
	for u in defenders:
		for m in u.people:start[m.identity]=m.at
	assert(start.size()==(103 if scenario==Sim.COAST else 67))
	print(s.site.TITLE," deployment, rear group and original defenders PASS")
	var remaining=28.
	var shortest_gap=INF
	while s.opening and s.tick<230:
		var trunks=s.opening.trees
		s.step()
		assert(s.age==.0 and s.score[0]==.0 and s.contact_system.rounds==[0,0])
		assert(s.troops==s.initial and s.winner<0 and s.reflex.landings==0)
		if s.opening:
			assert(s.opening.remaining<=remaining)
			remaining=s.opening.remaining
		for u in attackers:
			assert(s.valid(u.pos))
			for m in u.people:
				assert(m.at.x>=m.prev.x-.01 and m.at.distance_to(m.prev)<.42)
				assert(s.valid(m.at) and m.ammo==Sim.Gear.CAPACITY[m.kit])
				for tree in trunks[u.id]:assert(m.at.distance_squared_to(tree)>=.52*.52)
				for hedge in hedges:assert(not hedge.has_point(m.at))
				distance[m.identity]+=m.at.distance_to(m.prev)
				for peer in u.people:
					if peer.identity<m.identity:shortest_gap=minf(shortest_gap,m.at.distance_to(peer.at))
			if u.kind==Org.INF:
				assert(u.pos.x>s.medics(0).pos.x and u.pos.distance_to(s.medics(0).pos)>=8.)
				if scenario!=Sim.COAST:assert(u.pos.x-s.medics(0).pos.x>=8.)
		for u in defenders:
			for m in u.people:
				assert(m.at==start[m.identity])
				if u.kind==Org.INF:assert(m.settled and m.seat>=0 and s.behavior.taken.has(m.seat))
		if s.tick==60:
			for u in attackers:
				for m in u.people:
					assert(distance[m.identity]>7. and m.walking.x>.5)
					if u.kind==Org.INF:
						assert(m.motion.z>.75 and m.motion.x>.2 and m.motion.y<.03)
						assert(m.walking.y<.18 and distance[m.identity]<11.)
		s.events.clear()
	assert(not s.opening and s.attack_tick==s.tick and s.tick>=190 and s.tick<=210)
	assert(shortest_gap>.82 and distance.values().min()>23.)
	for u in attackers:
		assert(u.pos==s.site.ATTACK[u.lane] and is_equal_approx(u.pos.distance_to(anchors[u.lane]),28.))
		if u.kind==Org.AID:continue
		assert(u.mission!=null and u.mission.center==s.POSTS[0] and not u.path.is_empty())
		assert(width(u)>narrow[u.lane]+6.)
	print(s.site.TITLE," ",s.tick," ticks, minimum gap ",shortest_gap," m, walked ",distance.values().min(),"–",distance.values().max()," m, deployment PASS")
	var shots=[0,0]
	var first=-1
	for t in 80:
		s.step()
		assert(is_equal_approx(s.age,(t+1)*s.STEP))
		for e in s.events:
			if e[0]!="shot":continue
			if first<0:first=s.tick
			assert(e[1].distance_to(e[2])<=Sim.Gear.REACH[e[7]]+.001)
			shots[e[3]]+=1
		s.events.clear()
	assert(shots.min()>0 and first>s.attack_tick and s.reflex.landings>0)
	print(s.site.TITLE," first shot ",first*s.STEP," s, rounds ",shots," and full battle clock PASS")

func interrupt():
	var s=Sim.new()
	s.start(194410,Sim.Opening.DISTANCE)
	for i in 33:s.step()
	var u=s.groups[0][1]
	var at=u.visible_center(1.)
	assert(not s.set_objective([u],Vector2.INF) and s.opening!=null)
	assert(not s.set_objective([u],at,1) and s.opening!=null)
	assert(s.set_objective([u],at,0,false,true)==1 and not s.opening)
	assert(u.visible_center(1.)==at and u.mission.defending and u.mission.center.is_equal_approx(at))
	for i in 10:s.step()
	assert(u.mission.defending and s.age==1. and s.groups[0][2].mission.center==s.POSTS[0])
	print("Rejected clicks preserve the march, valid defence overrides the automatic attack PASS")
	s=Sim.new(Sim.RIDGE)
	s.start(194407,Sim.Opening.DISTANCE)
	for i in 24:s.step()
	u=s.groups[0][0]
	var actor=u.people[3]
	at=actor.at
	var party=Sim.Formation.apply(s,0,[actor.identity],Sim.Formation.GROUP)
	assert(not s.opening and party.size()==1 and party[0].people[0]==actor and actor.at==at)
	assert(s.stand_by(party[0],0) and not party[0].mission and s.troops==s.initial)
	print("Detach and cancel from actual marching coordinates PASS")

func _initialize():
	assert(Sim.Gear.REACH==[168.,176.,124.,104.,160.,204.,100.,196.,0.])
	opening(Sim.VILLAGE,194407)
	opening(Sim.RIDGE,194410)
	opening(Sim.COAST,194407)
	interrupt()
	quit()
