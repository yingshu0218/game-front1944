extends SceneTree
## A medic must be beside the patient throughout a dressing. Test the
## simulation and terrain samples independently of camera, frame and RNG.
const Sim=preload("res://src/simulation.gd")
const Injury=Sim.Injury
const Aid=Sim.Relief
const FX=preload("res://src/fire_trails.gd")
const Ranks=preload("res://src/ranks.gd")
const START=Vector2(0,-96)
var fx=FX.new()

func _initialize():run.call_deferred()

func team():
	var s=Sim.new()
	s.tick=100
	var host=s.spawn(0,Sim.Roster.INF,START,0)
	var unit=s.spawn(0,Sim.Roster.AID,START+Vector2.LEFT,3)
	for u in [host,unit]:
		u.auto=true
		s.groups[0].append(u)
		for i in u.people.size():u.people[i].lost=i>0
		u.people[0].at=u.pos
		u.people[0].prev=u.pos
	s.refresh_numbers()
	s.contact_system.prepare(s)
	return [s,unit,host,host.people[0],unit.people[0]]

func dressing():
	var f=team()
	var s=f[0]
	var u=f[1]
	var host=f[2]
	var p=f[3]
	var medic=f[4]
	p.hit_tick=66
	p.hp=.0
	p.down=1.
	p.wounded=16.
	Injury.open_wound(p)
	s.refresh_numbers()
	assert(s.relief.pick(s,u,host,p))
	var j=s.relief.jobs[0]
	medic.at=medic.job_spot
	s.relief.phase(s,j,Aid.TEND)
	# A regular helper can attend and a dressing can be interrupted.
	p.attended=true
	fx.bleed(p,s.tick,s.STEP)
	var id=p.identity
	assert(p.bleeding and fx.pools.has(id) and p.bandage==0)
	var pool=fx.pools[id]
	var slot=pool.slot
	var anchor=fx.marks.get_instance_transform(slot)
	var original=pool.cue()
	if DisplayServer.get_name()!="headless":assert(fx.marks.get_instance_custom_data(slot).a<.0)
	for i in 7:
		s.tick+=1
		s.relief.update(s,j)
		fx.bleed(p,s.tick,s.STEP)
		assert(p.bleeding and p.treated and p.bandage==i+1)
		Injury.dress(p,j.id,s.tick)
		assert(p.bandage==i+1)
	assert(fx.pools.has(id) and original.a<.0)
	medic.at=START-Vector2(5.,0.)
	s.tick+=1
	s.relief.update(s,j)
	assert(j.phase==Aid.MEET and p.bleeding and p.bandage==0)
	medic.at=medic.job_spot
	s.tick+=1
	s.relief.update(s,j)
	assert(j.phase==Aid.TEND and p.bleeding)
	for i in Injury.DRESS_TICKS:
		s.tick+=1
		s.relief.update(s,j)
		fx.bleed(p,s.tick,s.STEP)
		if i<Injury.DRESS_TICKS-1:assert(p.bleeding and fx.pools.has(id))
	assert(not p.bleeding and p.bandaged_at==s.tick and not fx.pools.has(id))
	assert(Injury.blood_status(p)=="已止血")
	var closed=pool.cue()
	assert(is_equal_approx(closed.a,s.tick*s.STEP-original.g))
	if DisplayServer.get_name()!="headless":assert(absf(fx.marks.get_instance_custom_data(slot).a-closed.a)<.004)
	for i in 70:
		s.tick+=1
		p.at+=Vector2.RIGHT*.16
		fx.bleed(p,s.tick,s.STEP)
	assert(fx.next_drop==0 and fx.next_mark==1)
	assert(closed==pool.cue() and anchor==fx.marks.get_instance_transform(slot))
	p.wounded=.0
	s.relief.finish(s)
	assert(p.bandaged_at>=0 and not p.bleeding)
	p.hp=.78
	s.apply_pressure(host,p,.12,false)
	assert(p.bleeding and p.bandage==0 and p.bandaged_at<0)
	fx.reset()
	print("Continuous dressing, interruption, frozen footprint and re-injury PASS")

func moving():
	var f=team()
	var s=f[0]
	var p=f[3]
	var flight=Sim.Contact.Landing.Flight.new()
	flight.duration=.24
	flight.lead=.04
	s.apply_pressure(f[2],p,.18,false,.47,false,.0,false,flight)
	assert(p.bleeding and p.hp>.0 and p.wounded==.0)
	var rng=s.rng.state
	var row=PackedByteArray()
	row.resize(Ranks.ROW_BYTES)
	Injury.write_wound(row,0,p,101.)
	assert(row[100]==0)
	Injury.write_wound(row,0,p,103.)
	assert(row[100]>0 and row[101]>0 and row[102]==0)
	for tick in range(101,135):
		p.prev=p.at
		p.at+=Vector2.RIGHT*.24
		fx.bleed(p,tick,s.STEP)
	assert(fx.next_drop>=4 and fx.pools.is_empty())
	p.wounded=16.
	p.down=1.
	p.prev=p.at
	fx.bleed(p,135,s.STEP)
	assert(fx.pools.has(p.identity))
	var initial=fx.pools[p.identity]
	var count=fx.next_drop
	p.dragged=true
	for tick in range(136,163):
		p.prev=p.at
		p.at+=Vector2.RIGHT*.154
		fx.bleed(p,tick,s.STEP)
	assert(p.bleeding and fx.next_drop>count and not fx.pools.has(p.identity))
	assert(initial.supplied>.0)
	p.dragged=false
	p.on_bed=true
	count=fx.next_drop
	fx.bleed(p,163,s.STEP)
	assert(p.bleeding and fx.next_drop==count)
	p.on_bed=false
	p.prev=p.at
	fx.bleed(p,164,s.STEP)
	assert(fx.pools.has(p.identity) and fx.pools[p.identity].slot!=initial.slot)
	s.tick=165
	fx.bleeding_step(s)
	var total=[fx.next_mark,fx.next_drop]
	fx.bleeding_step(s)
	assert(total==[fx.next_mark,fx.next_drop] and rng==s.rng.state)
	p.lost=true
	Injury.expire(p)
	fx.bleed(p,166,s.STEP)
	assert(fx.pools.is_empty())
	fx.reset()
	assert(fx.slot_owner.is_empty() and fx.trails.is_empty() and fx.next_drop==0 and fx.next_mark==0)
	print("Delayed hit, mobile drops, drag, transfer, re-ground, loss and reset PASS")

func mobile():
	var f=team()
	var s=f[0]
	var p=f[3]
	var medic=f[4]
	p.hit_tick=40
	Injury.open_wound(p)
	s.relief.dress_nearby(s,f[1])
	assert(s.relief.jobs.size()==1)
	var j=s.relief.jobs[0]
	assert(j.mobile and p.job==j.id and p.bleeding)
	medic.at=medic.job_spot
	for i in Injury.DRESS_TICKS+1:
		s.tick+=1
		s.relief.update(s,j)
		s.relief.finish(s)
	assert(not p.bleeding and p.job==0 and medic.job==0 and s.relief.jobs.is_empty())
	Injury.open_wound(p)
	s.relief.dress_nearby(s,f[1])
	assert(s.relief.jobs.size()==1)
	s.injuries[0]=1
	s.relief.update(s,s.relief.jobs[0])
	assert(s.relief.jobs.is_empty() and p.job==0 and p.bleeding)
	print("Nearby medic treats walking wounded, priority to casualties PASS")

func encounter():
	var s=Sim.new()
	s.start()
	var partial=0
	var dressed=0
	# A medic may still be approaching at the old fixed cutoff.
	# Observe the first full dressing, including its intermediate ticks.
	for i in 600:
		s.step()
		fx.bleeding_step(s)
		for u in s.units:
			for m in u.people:
				if m.bandage>0 and m.bandage<Injury.DRESS_TICKS:
					assert(m.bleeding and m.treated and m.attended and m.assigned_medic)
					partial+=1
				if m.bandaged_at==s.tick:
					dressed+=1
					assert(not m.bleeding and not fx.pools.has(m.identity))
		s.events.clear()
		if dressed>0 or s.winner>=0:break
	assert(partial>0 and dressed>0)
	print("First encounter, active dressing ticks ",partial," completions ",dressed," PASS")

func run():
	root.add_child(fx)
	dressing()
	moving()
	mobile()
	encounter()
	fx.free()
	quit()
