extends SceneTree
## The player, tactical orders and victory condition must follow the
## deployment role. Equipment and the ownership sign stay with the faction.
const Sim=preload("res://src/simulation.gd")
const Pine=Sim.Pine
const US=Sim.Roster.US
const DE=1-US

func deployment(with_support:bool):
	var s=Sim.new(Sim.PINE)
	s.start(194407,Sim.Opening.DISTANCE,with_support)
	assert(s.attacker==DE and s.side==DE and s.defender==US)
	assert(s.owner[0]==US and s.control[0]==1. and s.heads[US][0]>0)
	assert(s.squad_count(US)==3 and s.squad_count(DE)==6)
	assert(s.initial==([44,62] if with_support else [38,56]))
	assert(s.medics(US).pos.x>0 and s.medics(DE).pos.x<s.groups[DE][0].pos.x)
	var seen={}
	for i in s.squad_count(US):
		var u=s.groups[US][i]
		assert(u.people.size()==12 and u.mission.defending and cos(u.facing)<-.99)
		assert(u.people[0].kit==Sim.Roster.US_COMPACT)
		assert(u.people[4].kit==(Sim.Roster.US_SUPPORT if i==1 else Sim.Roster.AUTO))
		for m in u.people:
			assert(m.settled and m.cover and u.mission.contains(m.at))
			assert(s.valid(m.at) and not seen.has(m.at))
			seen[m.at]=true
			assert(is_equal_approx(s.site.ground(m.at),-Pine.DEPTH))
			assert(s.walls.room_for_feet(m.at))
	assert(seen.size()==36 and s.behavior.garrison.size()==36)
	for path in Pine.LINKS:
		for j in range(1,path.size()):
			var a=Vector2(path[j-1][0],path[j-1][1])
			var b=Vector2(path[j][0],path[j][1])
			for n in 17:
				var p=a.lerp(b,n/16.)
				assert(s.valid(p) and is_equal_approx(s.site.ground(p),-Pine.DEPTH))
	var west=Sim.Opening.western_limit(s)
	for i in s.squad_count(DE):
		var u=s.groups[DE][i]
		assert(u.people.size()==9 and cos(u.facing)>.99 and u.platoon==i/3)
		assert(u.people[0].kit==Sim.Roster.COMPACT and u.people[2].kit==Sim.Roster.SUPPORT)
		assert(s.Default.attacking(u) and u.mission.approach!=null)
		for m in u.people:assert(m.at.x<=west-Sim.Opening.DISTANCE+.1)
	assert(s.opening and not s.opening.detected(s))
	if with_support:
		assert(s.support.posts.size()==4 and s.support.armor.size()==2)
		for c in s.support.posts:
			assert(c.unit.packing==(c.team==DE))
			assert((c.at.x<west)==(c.team==DE))
		for v in s.support.armor:
			assert((v.at.x<west)==(v.team==DE))
			assert((v.goal.x>v.at.x)==(v.team==DE))
	return s

func objective():
	var s=Sim.new(Sim.PINE)
	s.start()
	assert(s.opening==null and s.groups[DE][0].mission and s.groups[US][1].mission.defending)
	# Isolate bodies that can count towards the flag. One defender alone
	# cannot win by accumulating 20 s of time on his own position.
	for k in 210:s.capture()
	s.finish_if_ready()
	assert(s.winner<0 and s.score[DE]==0.)
	for u in s.groups[US]:
		u.pos=Vector2(60,0)
		for m in u.people:m.at=u.pos
	var attacker=s.groups[DE][0]
	attacker.pos=Vector2.ZERO
	attacker.people[0].at=attacker.pos
	for k in 155:s.capture()
	var held=s.score[DE]
	assert(s.owner[0]==DE and held>0. and held<Sim.HOLD_TIME)
	var guard=s.groups[US][1]
	guard.pos=Vector2.ZERO
	guard.people[0].at=guard.pos
	s.capture()
	assert(s.score[DE]==held)
	attacker.people[0].at=Vector2(-42,0)
	s.capture()
	assert(s.score[DE]==.0)
	attacker.people[0].at=Vector2.ZERO
	guard.people[0].at=Vector2(42,0)
	for k in ceili(Sim.HOLD_TIME/Sim.STEP)-1:s.capture()
	s.finish_if_ready()
	assert(s.winner<0)
	s.capture()
	s.finish_if_ready()
	assert(s.winner==DE and s.ended_by=="德军占领主壕")
	s=Sim.new(Sim.PINE)
	s.start()
	s.age=Sim.FIGHT_TIME
	s.finish_if_ready()
	assert(s.winner==US and s.ended_by=="德军未能按时占领主壕")

func _initialize():
	for field in [Sim.VILLAGE,Sim.RIDGE,Sim.COAST]:
		var old=Sim.new(field)
		old.start(194407,Sim.Opening.DISTANCE,true)
		assert(old.attacker==US and old.owner[0]==DE and old.behavior.garrison.size()==27)
	objective()
	deployment(true)
	var s=deployment(false)
	var first=-1
	for i in 260:
		s.step()
		for ev in s.events:
			if ev[0]=="shot" and first<0:first=s.tick
		s.events.clear()
	assert(s.attack_tick>1 and first>=s.attack_tick)
	assert(s.contact_system.rounds[US]>0 and s.contact_system.rounds[DE]>0)
	print("Pine Line PASS   contact ",s.attack_tick,"   first shot ",first,"   rounds ",s.contact_system.rounds)
	quit()
