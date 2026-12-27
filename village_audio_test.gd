extends SceneTree
## Exercise the real ambient player and the shooter's map-relative reflections.
const Sim=preload("res://src/simulation.gd")

func _initialize():run.call_deferred()

func listen(g,distance:float,zoom:float):
	g.f.aftermath.near_fire=distance
	g.f.zoom=zoom
	for i in 28:g.mix_scene(.04)

func run():
	var g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.sound=true
	listen(g,0.,5.)
	assert(not g.hearth.playing)
	g.handle("play")
	var mix=g.field_audio
	var house=g.s.sight.hulls[0]
	var edge=house.point(house.center+Vector2(house.local.size.x*.5+1.,0.))
	assert(mix.near_wall(edge) and not mix.near_wall(Vector2(-92.,0.)))
	listen(g,.0,6.)
	assert(g.hearth.playing and g.hearth.stream.loop)
	var close=g.hearth.volume_linear
	assert(close>.1 and close<=.286)
	listen(g,15.,6.)
	assert(g.hearth.playing and g.hearth.volume_linear<.5*close)
	listen(g,1.,6.)
	g.f.aftermath.near_fire=80.
	g.mix_scene(.02)
	assert(g.hearth.volume_linear>close*.6 and g.hearth.volume_linear<close)
	listen(g,80.,6.)
	assert(not g.hearth.playing)
	listen(g,1.,85.)
	assert(not g.hearth.playing)
	listen(g,1.,6.)
	assert(g.hearth.playing)
	g.handle("pause")
	listen(g,1.,6.)
	assert(not g.hearth.playing)
	g.handle("pause")
	listen(g,1.,6.)
	assert(g.hearth.playing)
	for action in ["ridge","coast"]:
		g.handle("home")
		g.handle("yes")
		g.handle(action)
		g.handle("play")
		assert(g.s.scenario!=Sim.VILLAGE)
		listen(g,1.,6.)
		assert(not g.hearth.playing and not mix.near_wall(edge))
	assert(g.wind.playing)
	print("Village fire gain, camera cut, pause, return, map change and wall distance PASS")
	g.silence()
	g.queue_free()
	await create_timer(.2).timeout
	quit()
