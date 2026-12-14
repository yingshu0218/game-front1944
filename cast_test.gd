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
	if "--street" in path:
		assert(game.street and game.s.tick==67 and game.street.current==(6 if "--cast7" in path else 7))
		assert(not game.paused and not game.cast_wait)
		key(KEY_ESCAPE)
		print("Direct entry PASS")
	key(KEY_0)
	await snap("roster")
	key(KEY_0)
	var ref=[]
	for k in [6,7]:
		var kit=3 if k==6 else 5
		var label="MP 40 冲锋枪" if k==6 else "MG 42 班用机枪"
		game.street_run=0
		game.open_street()
		game.audio_gesture=true
		game.start_cast_view(k)
		var d=game.street
		var f=game.f
		var mix0=game.field_audio
		assert(d.current==k and d.side==1 and d.slot==(0 if k==6 else 2))
		assert(game.Roster.KIT[kit]==label and f.actor==d.actor() and f.actor.kit==kit)
		assert(d.speed==0 and not d.auto_view and not d.wide)
		assert(game.cast_wait and game.paused and game.s.tick==67)
		for j in 18:game._process(.1)
		assert(mix0.followed_pulses==0 and game.s.tick==67)
		await snap("intro"+str(k+1))
		if k==6:key(KEY_SPACE)
		else:
			var click=InputEventMouseButton.new()
			click.pressed=true
			click.button_index=MOUSE_BUTTON_LEFT
			game._input(click)
		assert(not game.paused and not game.audio_gesture and not game.cast_wait)
		var heard={}
		var prev=null
		var history=[]
		for j in 40:
			var before=mix0.followed_pulses
			game._process(.1)
			history.append([game.s.tick,game.s.rng.state,game.s.troops.duplicate()])
			if d.actor().fired==game.s.tick:
				assert(mix0.last_pulse==game.s.tick and mix0.followed_pulses==before+1)
				var clip=mix0.last_front.stream
				assert(clip in mix0.bank[kit] and clip!=prev)
				assert(mix0.last_front.playing and mix0.last_front.bus=="Field_2")
				heard[clip]=true
				prev=clip
			else:assert(mix0.followed_pulses==before)
			if j==14:
				assert(f.ranks.props[kit+8].visible_instance_count>=1)
				d.frame=.81
				game.street_view(true,0.)
				f.sync(d.frame)
				await snap("card"+str(k+1))
				game.clean=true
				d.close_scale=2.21 if k==6 else 2.46
				game.street_view(true,0.)
				f.sync(d.frame)
				await snap("hero"+str(k+1))
				game.clean=false
				d.frame=.0
		assert(heard.size()==5 and mix0.followed_pulses==(20 if k==6 else 30))
		print(label," PASS foreground ",mix0.followed_pulses," voices ",heard.size())
		if ref.is_empty():ref=history
		else:assert(history==ref)
		key(KEY_SPACE)
		key(KEY_8 if k==6 else KEY_7)
		assert(game.s.tick==107 and d.current==13-k and game.paused)
		key(KEY_0)
		if k==7:await snap("list")
		key(KEY_0)
		key(KEY_B)
		assert(d.wide)
		if k==7:await snap("square")
		key(KEY_ESCAPE)
		assert(game.menu and not game.cast_wait)
	game.silence()
	await create_timer(.48).timeout
	game.queue_free()
	await process_frame
	print("CAST PASS names, actors, gestures, live mix, camera cut, short match invariance")
	quit()
