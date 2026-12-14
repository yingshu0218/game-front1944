extends SceneTree
# Headless tests or optional rendered snapshots. Test the same controls as play.
var game
var f
var ui
var capture=false
var output=""
func _initialize():
	capture="photos" in OS.get_cmdline_user_args()
	if capture:output=OS.get_cmdline_user_args()[-1]
	run.call_deferred()

func key(k):
	var e=InputEventKey.new()
	e.pressed=true
	e.keycode=k
	game.keyboard(e)

func show(label):
	if not capture:return
	ui.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output+label+".png")
	print("CAPTURE ",label)

func hit(id):
	if not capture:
		game.handle(id)
		return
	ui.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	for r in ui.regions:
		if r[1]!=id:continue
		var m=InputEventMouseButton.new()
		m.button_index=MOUSE_BUTTON_LEFT
		m.pressed=true
		m.position=r[0].get_center()
		assert(ui.where(m.position)==id)
		game._input(m)
		m.pressed=false
		game._input(m)
		return
	assert(false,"Control missing "+id)

func run():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	f=game.f
	ui=game.ui
	game.set_process(false)
	game.sound=false
	game.mode=1
	game.count=500
	game.player=0
	f.set_season(true)
	f.set_weather(0,true)
	f.quality(false)
	var until=Time.get_ticks_msec()+150
	while Time.get_ticks_msec()<until:await process_frame
	await show("landing11")
	await hit("rehearse")
	assert(game.drill and game.individual and f.actor==game.drill.actor and not game.menu)
	for k in 17:game._process(.1)
	await show("preview11")
	await hit("drill_play")
	assert(game.paused)
	var tick=game.s.tick
	var alpha=game.drill_frame
	var phase=f.actor.visible_stride(alpha)
	var pose=f.ranks.pixels.duplicate()
	for i in 12:game._process(.08)
	assert(game.s.tick==tick and is_equal_approx(alpha,game.drill_frame))
	assert(f.actor.visible_stride(alpha)==phase and f.ranks.pixels==pose)
	await hit("drill_step")
	assert(game.paused and is_equal_approx(game.drill_frame,1./3.))
	key(KEY_PERIOD)
	key(KEY_PERIOD)
	assert(game.s.tick==tick+1 and game.drill_frame<.0000001)
	key(KEY_T)
	await hit("drill_slow")
	assert(game.drill_speed==2)
	key(KEY_SPACE)
	for i in 8:game._process(.05)
	assert(game.s.tick==tick+2)
	key(KEY_SPACE)
	print("PASS pause, single steps, and quarter speed")
	var saved=[]
	for k in 5:
		await hit("drill_cut"+str(k))
		assert(game.drill.section==k and game.paused)
		assert(game.s.tick==game.drill.BEATS[k]+1)
		saved.append(f.actor.visible_at(.0))
		for j in [17,11,17,9,6][k]:game.show_drill(.1,.1)
		await show("beat%d-11"%k)
	for i in [3,0,4,1,2]:
		key(KEY_1+i)
		assert(f.actor.visible_at(.0)==saved[i])
	key(KEY_4)
	await hit("drill_right")
	for k in 7:game._process(.1)
	assert(f.yaw>.75)
	await show("side11")
	# Reset the shot, then check a full loop.
	await hit("drill_view")
	assert(is_equal_approx(f.target_yaw,.335))
	key(KEY_F9)
	assert(game.clean)
	key(KEY_ESCAPE)
	assert(not game.clean and game.drill)
	key(KEY_1)
	key(KEY_T)
	assert(game.drill_speed==0)
	key(KEY_SPACE)
	for k in game.drill.LENGTH:game._process(.1)
	assert(game.s.tick==1 and game.drill and f.actor)
	print("PASS drill loop, five chapters, seek, orbit and restore")
	await hit("drill_exit")
	assert(game.menu and not game.drill and not f.rehearsing)
	assert(game.mode==1 and game.count==500 and game.player==0)
	key(KEY_X)
	assert(game.drill)
	key(KEY_X)
	assert(game.menu and not game.drill)
	game.menu=false
	game.common_reset()
	f.reset(game.s)
	assert(game.s.troops==[250,250] and not f.rehearsing)
	print("PASS menu settings, second entry, return to 500 people")
	game.silence()
	var finish=Time.get_ticks_msec()+650
	while Time.get_ticks_msec()<finish:await process_frame
	game.queue_free()
	await process_frame
	await process_frame
	quit()
