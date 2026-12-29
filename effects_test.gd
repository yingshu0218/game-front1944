extends SceneTree
## Isolate presentation from the simulation and check repeated frames,
## camera distance, pausing and resetting the current encounter.
const Sim=preload("res://src/simulation.gd")
const Mixer=preload("res://src/field_audio.gd")
const FX=preload("res://src/fire_trails.gd")
const Landing=Sim.Contact.Landing
class View:
	var focus:Vector2
	var actor=null
	var zoom=6.
	var yaw=.0
	var season={"winter":true}
	var ranks={"subject":null}
	var lite=false
	func point(p:Vector2,h:float):return Vector3(p.x,h,p.y)

func _initialize():run.call_deferred()

func run():
	var v=View.new()
	v.focus=Vector2(57.,3.)
	var fx=FX.new()
	root.add_child(fx)
	var mixer=Mixer.new()
	var audio=Node.new()
	root.add_child(audio)
	mixer.setup(audio)
	fx.striking.connect(mixer.strike)
	var s=Sim.new()
	s.start()
	var state=s.rng.state
	var shot=Landing.Flight.new()
	var at=v.focus
	shot.end=v.point(at,.0)
	shot.muzzle=v.point(at-Vector2.RIGHT*70.,1.19)
	shot.rise=shot.muzzle
	shot.shoulder=shot.end
	shot.duration=.22
	shot.surface=Landing.FLOOR
	var event=["shot",at-Vector2.RIGHT*70.,at,0,0,false,10,0,1,5,4,at,shot]
	fx.remember(event,true)
	fx.sync(v,1.26)
	assert(fx.next_scar==1)
	fx.reset()
	shot.end.y=1.
	shot.hit_weight=.9
	fx.mist(shot,.07,.4,false)
	assert(fx.clouds.visible_instance_count==0)
	shot.surface=Landing.ACTOR
	fx.mist(shot,.07,.4,false)
	assert(fx.clouds.visible_instance_count==3 and fx.chips.visible_instance_count>0)
	fx.reset()
	fx.mist(shot,.07,.4,true)
	assert(fx.clouds.visible_instance_count==2 and fx.chips.visible_instance_count==0)
	fx.reset()
	event[5]=true
	fx.remember(event,true)
	for i in 2:fx.sync(v,1.26)
	assert(fx.next_drop==1 and fx.next_scar==0)
	fx.sync(v,1.69)
	assert(fx.clouds.visible_instance_count==0 and fx.next_drop==1)
	await create_timer(.11).timeout
	mixer.stop()
	await create_timer(.31).timeout
	s.events.clear()
	s.events.append(event)
	mixer.render(v,s,true)
	assert(mixer.pending.size()==1 and mixer.variations.is_empty())
	# The remote muzzle is 70 m from the listener at t=0.9 s. Pause
	# just before the wave arrives, then cross its deadline while held.
	var arrival=.9+70./343.
	assert(is_equal_approx(mixer.pending[0][0],arrival))
	mixer.advance(arrival-.005,true)
	mixer.pause(true)
	mixer.advance(arrival+.005,true)
	assert(mixer.pending.size()==1)
	mixer.pause(false)
	mixer.advance(arrival+.005,true)
	assert(mixer.pending.is_empty() and mixer.variations.size()==1)
	mixer.render(v,s,true)
	mixer.advance(1.3,false)
	assert(mixer.pending.is_empty())
	event[1]=at+Vector2.LEFT*2.
	mixer.render(v,s,true)
	assert(mixer.last_weight==10 and mixer.last_tail==10)
	assert(mixer.channels[Mixer.VOICES].stream==Mixer.TAILS[0])
	mixer.thrown_sound(v,["blast",at,0,1,[],1,24])
	mixer.advance(2.55,true)
	assert(mixer.muffler.cutoff_hz<2300.)
	mixer.advance(3.7,true)
	assert(mixer.pressure==.0 and mixer.muffler.cutoff_hz>18000.)
	await create_timer(.11).timeout
	mixer.stop()
	await create_timer(.31).timeout
	assert(s.rng.state==state and mixer.variations.is_empty() and mixer.last_weight<0)
	print("Dry impacts, mist, directional audio, pause and restart PASS")
	fx.free()
	audio.free()
	quit()
