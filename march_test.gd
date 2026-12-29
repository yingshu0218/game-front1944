extends SceneTree
## No scene script, deployment line or elapsed time may release fire.
const Sim=preload("res://src/simulation.gd")
const Org=Sim.Roster
const Gear=Sim.Gear

# A real rifleman at each end of an unobstructed strip. Keep the attacker
# still between steps so elapsed time and actual weapon reach vary separately.
func pair(kit:int,range_m:float):
	var s=Sim.new()
	s.rng.seed=707
	s.behavior.bins.clear() # Keep the guard on the measuring line during this isolated check.
	for side in 2:
		var u=s.spawn(side,Org.INF,Vector2(-106.+side*range_m,-96.),0)
		u.auto=false
		u.waiting=side==0
		u.people.resize(1)
		var m=u.people[0]
		m.at=u.pos
		m.prev=m.at
		m.slot=Vector2.ZERO
		m.next_scan=0
		m.heading=PI*side
		if side:
			Gear.equip(m,kit)
			m.decision.scout=true # Isolate weapon reach from the shorter unalerted view.
	s.opening=Sim.Opening.new()
	s.refresh_numbers()
	s.contact_system.prepare(s)
	return s

func advance(s,dx:float):
	var u=s.units[0]
	u.pos.x+=dx
	u.people[0].at=u.pos
	u.people[0].prev=u.pos

func boundary(kit:int,delay:int):
	var reach=Gear.REACH[kit]
	var s=pair(kit,reach+31.)
	var guard=s.units[1].people[0]
	# Walk past the entire former 28 m line. The last metre still matters.
	for i in 30:
		advance(s,1.)
		s.step()
		assert(s.opening and s.age==.0 and s.score[1]==.0 and s.contact_system.rounds==[0,0])
	for i in delay:
		s.step()
		assert(s.opening and s.age==.0 and s.score[1]==.0 and s.contact_system.rounds==[0,0])
	advance(s,1.)
	s.step()
	assert(not s.opening and s.attack_tick==31+delay and s.age==.0)
	assert(guard.mark==s.units[0].people[0].identity and guard.ammo==Gear.CAPACITY[kit])
	for i in 24:
		s.step()
		if guard.exchanges:break
	assert(guard.exchanges>0 and is_equal_approx(guard.last_span,reach))
	assert(is_equal_approx(s.age,(s.tick-s.attack_tick)*s.STEP))
	print(Org.KIT[kit]," at ",reach," m, contact ",s.attack_tick," first round ",s.tick," PASS")

func sight_margin():
	var s=pair(Org.LONG,150.)
	var guard=s.units[1].people[0]
	var runner=s.units[0].people[0]
	guard.decision.scout=false
	assert(Sim.Mind.in_view(guard,guard.at,runner.at))
	assert(Sim.Mind.radius(guard)==158. and Gear.REACH[guard.kit]>150.)
	assert(is_equal_approx(Gear.effective_reach(guard),142.2))
	assert(not s.opening.detected(s))
	guard.settled=true
	assert(s.opening.detected(s))
	guard.stride=1.
	assert(not s.opening.detected(s))
	guard.stride=.0
	guard.pressure.value=65.
	assert(Sim.Mind.in_view(guard,guard.at,runner.at) and not s.opening.detected(s))
	print("Personal sight, stance, movement and pressure constrain first contact PASS")

func sight():
	var s=pair(Org.COMPACT,Gear.REACH[Org.COMPACT]-6.)
	s.sight.add(Rect2(-62.,-97.,1.,2.))
	for i in 38:s.step()
	assert(s.opening and s.age==.0 and s.score[1]==.0 and s.contact_system.rounds==[0,0])
	# Reappear past the end of the obstruction without crossing a trigger.
	var u=s.units[0]
	u.pos.y+=6.
	u.people[0].at=u.pos
	s.step()
	assert(not s.opening and s.attack_tick==39)
	s=pair(Org.LONG,123.)
	var guard=s.units[1].people[0]
	guard.heading=.0
	assert(not s.opening.detected(s))
	guard.heading=PI
	guard.wounded=8.
	assert(not s.opening.detected(s))
	guard.wounded=.0
	guard.ammo=0
	assert(not s.opening.detected(s))
	guard.ammo=5
	s.sight.smoke.append({"at":Vector2(-51.,-96.),"radius":4.})
	assert(not s.opening.detected(s))
	s.sight.smoke.clear()
	var state=s.rng.state
	assert(s.opening.detected(s) and guard.mark==-1 and not guard.aim_at.is_finite() and s.rng.state==state)
	print("Occlusion, smoke, facing, casualty, ammo and private acquisition PASS")

func heavy_contact():
	var s=Sim.new(Sim.RIDGE)
	s.start(194407,Sim.Opening.DISTANCE,true)
	for u in s.groups[1]:u.waiting=true
	for u in s.groups[0]:
		if u.kind==Org.INF:u.aboard=true
	# The stationary US crews and a medic are not the moving line.
	assert(not s.opening.detected(s))
	var team=s.groups[0][0]
	team.aboard=false
	var hmg=s.support.posts[2]
	assert(hmg.kind==s.support.HMG and hmg.team==1)
	var tank=s.support.armor[1]
	tank.hp=.0
	for m in team.people:
		m.at=Vector2(-74.,-31.)
		m.prev=m.at
	s.contact_system.prepare(s)
	assert(s.opening.detected(s))
	hmg.unit.waiting=true
	assert(not s.opening.detected(s))
	tank.hp=1.
	assert(s.opening.detected(s))
	tank.reserve=0
	tank.mg=0
	assert(not s.opening.detected(s))
	print("Defensive crew and armor optics, no rear-team trigger PASS")

func opening(scenario:int,seed_value:int,reinforced:bool):
	var s=Sim.new(scenario)
	s.start(seed_value,Sim.Opening.DISTANCE,reinforced)
	if scenario==Sim.RIDGE:
		var forest=preload("res://src/ridge_mesh.gd").new()
		forest.build(s).free()
		s.opening.index_trees(s,forest.forest_feet)
	var attackers=s.groups[Org.US].slice(0,s.squad_count(0))
	var defenders=s.groups[1].slice(0,s.squad_count(1))
	var start={}
	for u in attackers:
		assert(s.site.ATTACK[u.lane].x-u.pos.x>=Sim.Opening.DISTANCE)
		assert(u.mission and u.mission.center==s.POSTS[0] and not u.path.is_empty())
		for m in u.people:
			assert(s.valid(m.at))
			start[m.identity]=m.at
	for u in defenders:
		for m in u.people:assert(m.settled and m.seat>=0 and s.behavior.taken.has(m.seat))
	assert(s.medics(0).kind==Org.AID and s.medics(0).mission==null)
	assert(s.opening and not s.opening.detected(s))
	var limit=s.opening.western_limit(s)
	var line=limit-Sim.Opening.DISTANCE
	var posts={}
	for u in s.units:
		if u.team!=Org.US:continue
		for m in u.people:
			assert(s.valid(m.at) and s.world(s.cell(m.at)).distance_to(m.at)<1.42)
			assert(m.at.x<=line)
			for guard in defenders:
				for target in guard.people:
					assert(m.at.distance_to(target.at)>Gear.REACH[target.kit])
	if reinforced:
		for c in s.support.posts:
			if c.team==Org.US:
				assert(c.at.x<line and c.unit.packing and not c.unit.path.is_empty())
				posts[c]=c.at
		for v in s.support.armor:
			if v.team==Org.US:assert(v.at.x<line and s.valid(v.at))
		assert(posts.size()==2)
	var first=-1
	var first_rest=-1
	var runners={}
	var groups={}
	var crossings=0
	var protected={}
	var shots=[0,0]
	var speed=.0
	for i in 440:
		var approach=s.opening
		s.step()
		if s.opening:
			assert(s.attack_tick==0 and s.age==.0 and s.score[1]==.0 and s.contact_system.rounds==[0,0])
			if s.support:assert(s.support.fire_count==[0,0,0,0])
		else:
			if approach:assert(s.attack_tick==s.tick and approach.detected(s))
			assert(is_equal_approx(s.age,(s.tick-s.attack_tick)*Sim.STEP))
		for e in s.events:
			if e[0] not in ["shot","vehicle_shot"]:continue
			assert(not s.opening)
			if e[0]=="shot":assert(e[1].distance_to(e[2])<=Gear.REACH[e[7]]+.001)
			if first<0:first=s.tick
			shots[e[3]]+=1
		s.events.clear()
		var places={}
		for u in attackers:
			var fast=0
			for m in u.people:
				if not Sim.Coordination.standing(m):continue
				# A real vault may cross a solid navigation cell above the cap.
				if m.vault:
					assert(m.vault in s.walls.lanes and m.vault.top>0. and s.valid(m.vault.end))
					assert(Geometry2D.get_closest_point_to_segment(m.at,m.vault.start,m.vault.end).distance_to(m.at)<.05)
				else:assert(s.valid(m.at))
				if m.seat>=0:
					assert(s.behavior.taken.has(m.seat) and not places.has(m.seat))
					places[m.seat]=true
					if Sim.Default.covered(s,m):
						protected[m.identity]=true
						if first_rest<0:first_rest=s.tick
				var step=m.at-m.prev
				if s.tick<=15 and m.movement.gait==m.movement.RUSH and step.length()>.34 and step.dot(start[m.identity].direction_to(s.POSTS[0]))>.15:
					groups[u.id]=true
					runners[m.identity]=true
					fast+=1
					speed+=step.length()/s.STEP
					crossings+=1
			if s.tick<=15:assert(fast<u.people.size()*3/4)
		if first>0 and s.tick>=first+25 and (reinforced or shots.min()>0):break
	assert(s.attack_tick>1 and first>=s.attack_tick)
	assert(first_rest>0 and first_rest<s.attack_tick)
	if reinforced:
		for c in posts:assert(c.at.x>posts[c].x)
	else:assert(shots.min()>0 and s.reflex.landings>0)
	assert(groups.size()==attackers.size() and runners.size()>=attackers.size()*2)
	print(s.site.TITLE," support ",reinforced," contact ",s.attack_tick," first round ",first," first cover ",first_rest," runners ",runners.size()," moving mean ",snappedf(speed/crossings,.01)," sheltered ",protected.size()," PASS")

func interrupt():
	var s=Sim.new()
	s.start(194410,Sim.Opening.DISTANCE)
	var u=s.groups[0][1]
	var at=u.visible_center(1.)
	var other=s.groups[0][0].mission
	assert(not s.set_objective([u],Vector2.INF) and s.opening)
	assert(not s.set_objective([u],at,1) and s.opening)
	assert(s.set_objective([u],at,0,false,true)==1 and s.opening)
	assert(u.visible_center(1.)==at and u.mission.defending and u.mission.approach==null)
	s.step()
	assert(s.opening and s.attack_tick==0 and u.mission.defending and s.groups[0][0].mission==other)
	s=Sim.new(Sim.RIDGE)
	s.start(194407,Sim.Opening.DISTANCE)
	u=s.groups[0][0]
	var actor=u.people[3]
	at=actor.at
	var party=Sim.Formation.apply(s,0,[actor.identity],Sim.Formation.GROUP)
	assert(s.opening and party.size()==1 and party[0].people[0]==actor and actor.at==at)
	assert(s.stand_by(party[0],0) and s.opening and not party[0].mission and s.troops==s.initial)
	print("New orders, detach and cancel preserve positions without starting combat PASS")

func _initialize():
	assert(Gear.REACH==[150.,158.,112.,94.,144.,183.,90.,176.,0.])
	boundary(Org.COMPACT,0)
	boundary(Org.COMPACT,230)
	boundary(Org.LONG,2)
	sight_margin()
	sight()
	heavy_contact()
	interrupt()
	for field in [Sim.VILLAGE,Sim.RIDGE,Sim.COAST]:
		for reinforced in [true,false]:opening(field,194407,reinforced)
	quit()
