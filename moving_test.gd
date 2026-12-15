extends SceneTree
const Match=preload("res://src/simulation.gd")
const Street=preload("res://src/street.gd")
const Stride=preload("res://src/stride_action.gd")

func street_run(team:int,seed0:int,watch:bool):
	var s=Match.new()
	s.start(Match.LAB,300,team,seed0)
	var d=Street.new()
	d.setup(s,team,true)
	var moving=[0,0]
	var still=0
	var styles={}
	var carry=0
	var steps={}
	var contacts=0
	var snapshot=[]
	var resumed=0
	var cut=0
	for tick in 185:
		if watch and d.direct(s):cut+=1
		d.advance(s)
		assert(d.separation()>=Street.EDGE*2.)
		for u in d.squads:
			var on_beat=0
			for i in u.people.size():
				var m=u.people[i]
				var path=m.at-m.prev
				var speed=path.length()
				if m.lost or m.wounded>0. or m.hand!=0:continue
				if m.tracking_step:
					if m.beat_until>s.tick:on_beat+=1
					if m.move_style==Stride.PAUSE:
						assert(m.motion.x<.46)
						steps[m]=s.tick
					if speed>.065 and steps.has(m):
						if s.tick-steps[m]<11:resumed+=1
						steps.erase(m)
					if m.watching!=-1 and m.lift>.96 and speed>.06:carry+=1
					if m.move_style==Stride.CROSS and (m.right_plant.w>=0. or m.left_plant.w>=0.):contacts+=1
				if m.fired!=s.tick:continue
				snapshot.append([s.tick,u.team,i,m.at,m.move_style])
				if speed>.065 and m.tracking_step:
					assert(m.lift>=.95 and m.aim_at.is_finite())
					assert(absf(angle_difference(m.heading,(m.aim_at-m.at).angle()))<.18)
					moving[u.team]+=1
					styles[m.move_style]=true
				elif speed<.025:still+=1
			assert(on_beat<=1)
		s.events.clear()
	assert(moving.min()>12 and still>10 and carry>40 and resumed>2 and contacts>20)
	if seed0==781:
		for n in [Stride.WALK,Stride.GIVE,Stride.CROSS,Stride.LOW]:assert(styles.has(n))
	if watch:assert(cut>=3)
	print("crossing ",seed0," moving ",moving," held ",still," styles ",styles.keys()," carry ",carry," resumed ",resumed)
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
	var active=0
	for i in 25:
		d.advance(s)
		for m in u.people:
			if m.fired==s.tick and m.at.distance_squared_to(m.prev)>.0025:active+=1
			assert(m.beat_until<0)
		s.events.clear()
	assert(active>0 and before.distance_to(u.pos)>2.)
	s.command([u],"back")
	for i in 14:
		d.advance(s)
		for m in u.people:
			assert(not m.tracking_step and m.fired!=s.tick)
		s.events.clear()
	print("Route priority and interrupt PASS")

func large():
	var s=Match.new()
	s.start(1,500,0,194407)
	var progress=[0,0]
	var shifts={}
	var totals=[0,0]
	var pauses=0
	var bodies=0
	for t in 230:
		s.step()
		for u in s.units:
			if u.aboard:continue
			for m in u.people:
				if m.shift_goal.is_finite() and m.tracking_step:shifts[m]=true
				if m.move_style==Stride.PAUSE:pauses+=1
				if m.fired!=s.tick:continue
				totals[u.team]+=1
				if m.tracking_step and m.at.distance_squared_to(m.prev)>.004225:
					progress[u.team]+=1
					if m.wounded<=0. and not m.lost:
						assert(m.job==0 and not m.yielding and not u.waiting and m.motion.y<.25)
				else:bodies+=1
		s.events.clear()
	print("Field 500, moving ",progress," total ",totals," checked ",pauses," shifted ",shifts.size())
	assert(progress.min()>0 and bodies>0 and pauses>0 and shifts.size()>0)

func _initialize():
	assert(street_run(0,781,true)==street_run(0,781,false))
	street_run(1,1820,true)
	manual()
	large()
	print("Moving encounters PASS")
	quit()
