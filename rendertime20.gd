extends SceneTree
# Repeated full / reduced / reduced / full on paused, identical frames.
var game
func _initialize():run.call_deferred()
func compare(label):
	var f=game.f
	var draws=[[],[]]
	var total=f.ranks.contacts.visible_instance_count
	var tick=game.s.tick
	var cam=f.camera.transform
	for i in [0,1,1,0]:
		f.set_pixel_view(bool(i))
		await process_frame
		for n in 4:await RenderingServer.frame_post_draw
		var clock=Time.get_ticks_usec()
		for q in 12:
			await RenderingServer.frame_post_draw
			var now=Time.get_ticks_usec()
			draws[i].append((now-clock)*.001)
			clock=now
		print("Rendered ",label," scale ",root.scaling_3d_scale," ticks ",game.s.tick," actors ",f.ranks.contacts.visible_instance_count," ms ",draws[i].slice(-12))
		assert(f.ranks.contacts.visible_instance_count==total and game.s.tick==tick and f.camera.transform==cam)
	for times in draws:times.sort()
	var normal=(draws[0][11]+draws[0][12])*.5
	var half=(draws[1][11]+draws[1][12])*.5
	print("RESULT ",label," ",total," median ms ",normal," to ",half," reduction ",snappedf(100.-100.*half/normal,.1),"% (24 samples each at ",root.size,")")
func run():
	game=load('res://main.tscn').instantiate()
	root.add_child(game)
	game.f.set_weather(0,true)
	game.f.set_season(true)
	game.f.quality(true)
	game.set_process(false)
	game.player=0
	game.handle("street")
	var d=game.street
	game.sound=false
	d.auto_view=false
	while game.s.tick<42:game._process(.1)
	d.observe(0,11)
	d.target=.27
	d.close_scale=2.56
	d.frame=.71
	game.street_view(true,0.)
	game.f.sync(d.frame)
	game.ui.queue_redraw()
	await compare("street")
	game.home()
	game.mode=1
	game.count=500
	game.entry_seed=194407
	game.menu=false
	game.common_reset()
	game.f.reset(game.s)
	game.f.zoom=169.
	game.f.target_zoom=169.
	game.f.yaw=0.
	game.f.target_yaw=0.
	game.f.focus=Vector2.ZERO
	game.f.set_view(0.)
	game.f.sync(.0)
	game.ui.queue_redraw()
	await compare("field")
	game.silence()
	await create_timer(.48).timeout
	game.queue_free()
	await process_frame
	quit()
