extends SceneTree
## Scene checks independent of rendering, audio device and saved preferences.
func _initialize():
	run.call_deferred()

func run():
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	# With the dummy audio driver give playback one mix cycle before advancing
	# the simulation in large batches on a single thread.
	await wait_audio(150)
	game.menu=false
	game.mode=1
	game.count=500
	game.player=0
	game.entry_seed=194407
	game.common_reset()
	var s=game.s
	var f=game.f
	f.set_season(false)
	f.reset(s)
	var old=f.focus
	var rng_state=s.rng.state
	var profiles=[Vector3.RIGHT,Vector3.UP,Vector3.BACK]
	for k in 3:
		game.tour()
		f.set_weather(k)
		for j in 28:game._process(.1)
		assert(game.paused and s.tick==0 and f.effect_time==0. and f.skies.timer==0.)
		assert(f.focus==game.VISITS[k][0])
		assert(f.skies.weights==profiles[k])
		if k==1:assert(game.rain_bed.volume_db>-15.)
		else:assert(game.rain_bed.volume_db<-49.)
		assert(game.hearth.stream.loop and game.rain_bed.stream.loop)
	game.tour()
	for j in 16:game._process(.1)
	assert(f.focus==old and f.scenic.is_empty())
	var clear=s.troops.duplicate()
	f.set_weather(1,true)
	f.quality(false)
	for i in 12:f.hit(f.focus,true)
	f.simulate_fx(.064)
	var fx=f.aftermath
	assert(fx.active.size()==fx.MAX_CLODS and fx.debris.visible_instance_count==fx.MAX_CLODS)
	assert(f.skies.glow.w>0.)
	for j in 62:f.simulate_fx(.1)
	assert(fx.active.is_empty() and fx.debris.visible_instance_count==0)
	assert(f.puffs.is_empty() and f.skies.glow.w==0.)
	assert(s.troops==clear and s.rng.state==rng_state and s.tick==0)
	f.quality(true)
	f.hit(f.focus,true)
	assert(fx.active.size()==19)
	f.reset(s)
	assert(fx.active.is_empty() and f.effect_time==0. and f.skies.weights==Vector3.UP)
	var other=load("res://src/simulation.gd").new()
	other.start(game.mode,game.count,game.player,game.entry_seed)
	game.paused=false
	for i in 72:
		if i%13==0:f.set_weather((i/13)%3)
		game._process(.1)
		other.step()
		other.events.clear()
	assert(other.tick==s.tick and s.rng.state==other.rng.state and s.score==other.score)
	for i in s.units.size():
		var lhs=s.units[i]
		var rhs=other.units[i]
		assert(lhs.pos==rhs.pos and lhs.alive==rhs.alive and lhs.morale==rhs.morale)
		for j in lhs.people.size():assert(lhs.people[j].at==rhs.people[j].at)
	print("PASS weather, tour, frozen simulation, audio levels, debris bounds, cleanup, 500 soldiers and deterministic positions for 72 ticks")
	# Return from the long batch of manual frames before stopping the players.
	await process_frame
	game.silence()
	await wait_audio(550)
	game.queue_free()
	await process_frame
	await process_frame
	quit()

func wait_audio(interval_ms:int):
	# A long test frame can consume a SceneTreeTimer immediately. The dummy
	# mixer advances on its own wall clock, independently of simulation time.
	var until=Time.get_ticks_msec()+interval_ms
	while Time.get_ticks_msec()<until:
		await process_frame
