extends SceneTree
const Match=preload("res://src/simulation.gd")
const Street=preload("res://src/street.gd")
const Relay=Match.Relay

func street_run(team:int,seed0:int,watch:bool):
	var s=Match.new()
	s.start(Match.LAB,300,team,seed0)
	var d=Street.new()
	d.setup(s,team,true)
	var concurrent=[0,0]
	var contacts=0
	var snapshot=[]
	var cut=0
	for tick in 185:
		if watch and d.direct(s):cut+=1
		d.advance(s)
		assert(d.separation()>=Street.EDGE*2.)
		for u in d.squads:
			var still=false
			var advances=false
			var mobile=0
			for i in u.people.size():
				var m=u.people[i]
				var speed=m.at.distance_to(m.prev)
				if m.lost or m.wounded>0. or m.hand!=0:continue
				if m.relay_role==Relay.TRAVEL and speed>.065:
					advances=true
					assert(m.fired!=s.tick)
					if m.right_plant.w>=0. or m.left_plant.w>=0.:contacts+=1
				if m.fired!=s.tick:continue
				snapshot.append([s.tick,u.team,i,m.at,m.relay_role,u.relay.handoffs])
				if speed>.065:
					assert(m.lift>=.95 and m.aim_at.is_finite())
					assert(absf(angle_difference(m.heading,(m.aim_at-m.at).angle()))<.18)
					mobile+=1
				elif speed<.025 and m.relay_role==Relay.SUPPORT:still=true
			assert(mobile<=1)
			if still and advances:concurrent[u.team]+=1
		s.events.clear()
	print("Crossing ",seed0," overlapping movement and support ",concurrent," planted feet ",contacts," camera cuts ",cut)
	assert(concurrent.min()>4 and contacts>20)
	for u in d.squads:assert(u.relay.handoffs>=2)
	if watch:assert(cut>=3)
	return snapshot

func manual():
	var s=Match.new()
	s.start(Match.LAB,300,0,781)
	var d=Street.new()
	d.setup(s,0,true)
	for i in 18:
		d.advance(s)
		s.events.clear()
	var u=d.squads[0]
	var before=u.pos
	assert(d.steer(s,Vector2(-37.,3.5)))
	for m in u.people:assert(m.mark==-1 and m.watching==-1 and m.beat_until<0)
	assert(not u.relay.active)
	for m in u.people:assert(m.relay_role==Relay.FREE)
	for i in 30:
		d.advance(s)
		s.events.clear()
	assert(before.distance_to(u.pos)>2.)
	s.command([u],"back")
	for i in 14:
		d.advance(s)
		for m in u.people:
			assert(not m.tracking_step and m.fired!=s.tick)
		s.events.clear()
	print("Route priority and interrupt PASS")

func _initialize():
	assert(street_run(0,781,true)==street_run(0,781,false))
	street_run(1,1820,true)
	manual()
	print("Moving encounters PASS")
	quit()
