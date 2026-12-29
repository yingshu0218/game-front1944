extends SceneTree
## Audio is downstream from the simulation. Probe the real browser bridge
## arguments, including propagation, instead of simulating another battle.
const S=preload("res://src/simulation.gd")
const Mix=preload("res://src/field_audio.gd")
const Support=preload("res://src/battle_support.gd")
const A=Mix.Acoustics
class Probe:
	var events=[]
	var motors=[]
	func play(layer,cap,key,gain,rate,pan,delay,gun,period,step):
		events.append([layer,key.get_file(),gain,rate,pan,delay,gun,period,step,cap])
		return true
	func engine(_key,level,rate,side):motors.append(Vector3(level,rate,side))
	func filter(_amp,_hz):pass
	func pause(_value):pass
	func reset():pass
	func mute(_value):pass
	func take(stem):
		for e in events:
			if e[1].begins_with(stem):return e
		return []
class View:
	var focus=Vector2(18.,0.)
	var zoom=6.
	var yaw=.0
	var head=Vector3(0.,1.5,0.)
	var actor=null
	func listener():return head

func _initialize():check.call_deferred()

func line(mix,sim,view,probe):
	var point=Vector2(12.,.0)
	sim.events=[["shot",point,Vector2.ZERO,0,0,false,11,0,1,31]]
	mix.sync_clock(1.,1.)
	mix.render(view,sim,true)
	var direct=probe.take("report_")
	assert(not direct.is_empty() and direct[4]>.9 and absf(direct[5]-12./343.)<.0001)
	assert(probe.take("film_press").size()>0)
	probe.events.clear()
	sim.sight.add(Rect2(5.,-2.,2.,4.),.27)
	mix.set_site(sim)
	view.yaw=PI
	mix.render(view,sim,true)
	var screened=probe.take("far_")
	assert(not screened.is_empty() and screened[2]<direct[2]*.6 and screened[4]<-.5)
	assert(screened[5]>direct[5] and probe.take("film_press").is_empty())
	assert(mix.field.reflection.x>3.)
	sim.events.clear()
	probe.events.clear()

func guns(mix,view,probe):
	view.head=Vector3(0.,1.5,28.)
	view.yaw=.0
	mix.field.listen(view)
	var p=Vector2(25.,28.)
	for kind in ["mortar","main","mount"]:
		probe.events.clear()
		mix.armor_mix(view,["vehicle_shot",Vector2(120.,28.),Vector2.ZERO,0,4,false,11,kind,p])
		var e=probe.take({"mortar":"mortar","main":"steel","mount":"report_"}[kind])
		assert(e.size()>0 and e[4]>.9 and absf(e[5]-25./343.)<.0001)
	probe.events.clear()
	mix.armor_mix(view,["tank_bloom",Vector2(-6.,28.),true,1,0,Support.GUN,10,1.,A.Surface.MASONRY])
	var hit=probe.take("bloom")
	var chips=probe.take("gravel")
	var late=probe.take("valley")
	assert(hit[0]==5 and hit[4]<0 and late[4]>0)
	assert(late[5]>hit[5] and chips[5]>late[5] and mix.pressure>.5)
	probe.events.clear()
	mix.armor_mix(view,["tank_bloom",Vector2(-275.,28.),false,1,0,Support.MORTAR,10,1.,A.Surface.SAND])
	assert(probe.take("valley")[5]>.78 and probe.take("gravel").is_empty() and probe.take("bloom").is_empty())

func moving(mix,sim,view,probe):
	sim.support=Support.new()
	var v=Support.Armor.new()
	v.at=Vector2(6.,28.)
	sim.support.armor.append(v)
	var round0=Support.Round.new()
	round0.duration=29
	round0.born=0
	round0.kind=Support.MORTAR
	round0.pos=Vector3(-8.,18.,28.)
	sim.support.rounds.append(round0)
	probe.events.clear()
	for t in range(20,29):
		sim.tick=t
		if t==21:v.speed=3.9
		mix.sync_clock((t-1)*.1,1.)
		mix.render(view,sim,true)
	assert(probe.events.size()==1 and probe.take("dive")[4]<0)
	assert(probe.motors.size()==9)
	assert(probe.motors[-1].x>probe.motors[0].x and probe.motors[-1].y>probe.motors[0].y and probe.motors[-1].z>0)
	mix.pause(true)
	mix.sync_clock(2.8,1.)
	mix.render(view,sim,true)
	assert(probe.motors.size()==9 and probe.events.size()==1)
	mix.pause(false)
	v.hp=.0
	sim.support.rounds.clear()
	for i in 18:
		mix.sync_clock(3.+i*.1,1.)
		mix.render(view,sim,true)
	assert(probe.motors[-1].x==.0)
	mix.mute(true)
	mix.render(view,sim,true)
	assert(probe.events.size()==1)
	mix.mute(false)
	mix.stop()
	assert(mix.field.heard.is_empty() and mix.field.gain==.0 and mix.pressure==.0)

func check():
	var sim=S.new()
	# Use only the rotated screen added by line(), independent of a map.
	sim.sight=preload("res://src/sight.gd").new()
	var rng_before=sim.rng.state
	var host=Node.new()
	root.add_child(host)
	var mix=Mix.new()
	mix.setup(host)
	var probe=Probe.new()
	mix.web=probe
	mix.set_site(sim)
	var view=View.new()
	line(mix,sim,view,probe)
	guns(mix,view,probe)
	moving(mix,sim,view,probe)
	mix.web=null
	mix.sync_clock(2.,1.)
	mix.armor_mix(view,["tank_bloom",Vector2(100.,28.),true,0,0,3,20,1.,0])
	assert(mix.arrivals.size()==2)
	mix.pause(true)
	mix.advance(2.35,true)
	assert(mix.arrivals.size()==2)
	mix.pause(false)
	mix.advance(2.31,true)
	assert(mix.arrivals.size()==1)
	# Let the native audio thread acquire the scheduled voice before stopping.
	await create_timer(.12).timeout
	mix.stop()
	assert(mix.arrivals.is_empty() and sim.rng.state==rng_before)
	host.queue_free()
	await create_timer(.55).timeout
	print("Acoustic occlusion, pan, arrival, tracked drive, incoming shell and reset PASS")
	quit()
