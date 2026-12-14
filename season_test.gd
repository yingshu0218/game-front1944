extends SceneTree
# Confirm that weather and seasonal dressing never advance or reseed a match.
const Match=preload("res://src/simulation.gd")
func _initialize():
	run.call_deferred()

func run():
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	await wait_audio(150)
	game.mode=1
	game.menu=false
	game.entry_seed=194407
	game.count=500
	game.player=0
	game.common_reset()
	var s=game.s
	var f=game.f
	f.reset(s)
	var other=Match.new()
	other.start(1,500,0,194407)
	var original=s.rng.state
	var canopies=0
	for batch in f.season.get_children():
		canopies+=batch.multimesh.instance_count
		assert(batch.multimesh.mesh.get_surface_count()>=1)
	assert(canopies==f.season.planted and canopies>=198)
	var group=s.units[4]
	game.chosen=[group]
	game.handle("track")
	game.handle("lens")
	var tracked=f.actor
	assert(tracked and f.lens==1)
	var clock=f.skies.timer
	for profile in 2:
		f.quality(bool(profile))
		for k in 3:
			for snow in [true,false]:
				f.set_season(snow)
				f.set_weather(k,true)
				for i in 12:game._process(.1)
				assert(f.skies.timer==clock and game.paused and s.tick==0)
				assert(f.season.visible==snow and f.season.orchard.visible!=snow)
				assert(f.skies.winter==snow and f.actor==tracked and f.lens==1)
				assert(f.ranks.mist_on==snow and f.ranks.vapour_node.visible==snow)
				assert(f.skies.title()==(f.skies.COLD[k] if snow else f.skies.NAMES[k]))
				for material in [f.soil_mat,f.skies.storm,f.tracks.material,f.ranks.mat,f.ranks.shadow,f.meadow.shader,f.fleet_view.track_material,f.aftermath.flash_mat]:
					assert(material.get_shader_parameter("winter")==float(snow))
				for rig in f.fleet_view.rigs:
					assert(rig.paint.get_shader_parameter("winter")==float(snow))
					assert(rig.base_shadow.get_shader_parameter("winter")==float(snow))
				if snow:assert(game.rain_bed.volume_db<-49.)
				assert(original==s.rng.state)
	print("PASS two seasons x three sky settings x two quality levels. Paused subject, materials, rain mix, trees ",canopies)
	var fx=f.aftermath
	for j in 17:f.hit(f.focus,true)
	assert(fx.flash_batch.visible_instance_count==fx.LIMIT)
	var old_phase=fx.phase
	game._process(.1)
	assert(fx.phase==old_phase)
	for j in 32:f.simulate_fx(.1)
	assert(fx.flash_batch.visible_instance_count==0)
	game.handle("track")
	game.paused=false
	for i in 84:
		if i%7==0:
			f.set_season(i%14==0)
			f.set_weather((i/7)%3)
		game._process(.1)
		other.step()
		other.events.clear()
	assert(s.tick==other.tick and s.rng.state==other.rng.state and s.score==other.score)
	for n in s.units.size():
		for j in s.units[n].people.size():assert(s.units[n].people[j].at==other.units[n].people[j].at)
	for j in s.fleet.cars.size():assert(s.fleet.cars[j].body==other.fleet.cars[j].body)
	print("PASS particle limits, pause and cleanup. 500 people and 12 vehicles match unrendered baseline at tick ",s.tick)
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
