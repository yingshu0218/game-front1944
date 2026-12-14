extends SceneTree
# Exercise each entry from the same clock, including the web-only user gesture.
var game
var out=""
func _initialize():
	if "stills" in OS.get_cmdline_user_args():out=OS.get_cmdline_user_args()[-1]
	run.call_deferred()
func key(code):
	var e=InputEventKey.new()
	e.pressed=true
	e.keycode=code
	game._input(e)
func snap(label):
	if out=="":return
	game.ui.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_webp(out+"/"+label+".webp",true,.966)
func run():
	game=load('res://main.tscn').instantiate()
	root.add_child(game)
	game.set_process(false)
	game.f.set_season(true)
	game.f.set_weather(0,true)
	game.f.quality(false)
	game.f.set_pixel_view(false)
	game.sound=true
	AudioServer.set_bus_mute(0,false)
	var path=OS.get_cmdline_user_args()
	if "--armor" in path:
		assert(game.duel and game.s.tick==0 and game.duel.side==int("--axis" in path))
		assert(not game.paused)
		key(KEY_ESCAPE)
		print("Direct armor entry PASS")
	assert(game.menu)
	game.player=0
	await snap("home")
	game.audio_gesture=true
	key(KEY_J)
	assert(game.duel and not game.paused and not game.menu)
	key(KEY_ESCAPE)
	game.audio_gesture=true
	game.open_duel(0)
	var d=game.duel
	assert(d and d.waiting and game.paused and not game.menu)
	await snap("intro")
	game._process(.15)
	assert(game.s.tick==0)
	key(KEY_SPACE)
	assert(not game.paused and not d.waiting)
	for k in 18:game._process(.1)
	game.accumulator=.069
	for n in 2:
		if n==1:key(KEY_2)
		assert(d.side==n and not game.clean and game.f.track_unit==d.cars[n])
		game.duel_view(true,.0)
		var rig=game.f.fleet_view.rigs[4+n*6]
		assert(rig.roof and rig.sliding.position.x<-.001 and game.f.bursts.counts[2]>0)
		await snap("card%d"%n)
		key(KEY_F9)
		assert(game.clean)
		d.distance=6.48
		game.duel_view(true,0.)
		await snap("hero%d"%n)
		key(KEY_F9)
	key(KEY_TAB)
	assert(d.side==0)
	game.accumulator=.0
	for k in 23:game._process(.1)
	print("events ",game.field_audio.armor_counts)
	assert(game.field_audio.armor_counts.min()>0 and game.s.tick==41)
	key(KEY_B)
	assert(d.broad and game.f.track_unit==null)
	await snap("wide")
	key(KEY_SPACE)
	game._process(.18)
	assert(game.paused and game.s.tick==41)
	key(KEY_T)
	key(KEY_SPACE)
	game._process(.2)
	assert(game.s.tick==42)
	key(KEY_T)
	game._process(.2)
	assert(game.s.tick==42)
	key(KEY_T)
	key(KEY_ENTER)
	assert(d.automatic and not d.broad)
	for k in 57:game._process(.1)
	assert(d.side==1)
	key(KEY_1)
	assert(d.side==0 and not d.automatic)
	for k in 385:
		game._process(.1)
		if d.result>=0:break
	assert(d.result>=0 and game.paused and not game.clean)
	await snap("end")
	key(KEY_R)
	assert(game.duel!=d and game.s.tick==0 and game.duel_session==1)
	key(KEY_ESCAPE)
	assert(game.menu and not game.duel)
	for team in 2:
		game.player=team
		game.mode=1
		game.count=500
		game.menu=false
		game.common_reset()
		game.f.reset(game.s)
		key(KEY_O)
		assert(game.car==game.s.fleet.car(team,4) and game.car.dual)
		key(KEY_X)
		assert(game.f.track_unit==game.car)
		game._process(.1)
		await snap("army%d"%team)
		game.home()
		game.handle("trial")
		key(KEY_5)
		assert(game.trial and game.car.kind==4 and game.car.team==team)
		game._process(.1)
		await snap("trial%d"%team)
		key(KEY_ESCAPE)
		assert(game.menu and game.trial==null)
	print("DUEL UI PASS. Start gate, views, timing, audio, FX, end, reset, follow and test drive.")
	game.silence()
	await create_timer(.48).timeout
	game.queue_free()
	await process_frame
	quit()
