extends SceneTree
const Study=preload("res://src/field_study.gd")
var game
func _initialize():run.call_deferred()
func key(code):
	var e=InputEventKey.new()
	e.pressed=true
	e.keycode=code
	game._input(e)
func run():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	var path=OS.get_cmdline_user_args()
	if "--response" in path:
		assert(game.drill and game.drill.section==(8 if "--aid" in path else 0))
		key(KEY_ESCAPE)
	assert(game.menu)
	game.audio_gesture=true
	game.open_study()
	assert(game.paused and game.drill.waiting)
	game._process(.1)
	assert(game.s.tick==1)
	key(KEY_SPACE)
	assert(not game.paused and not game.drill.waiting)
	assert(game.f.ranks.poses.get_width()==15)
	for i in 9:
		key(KEY_1+i)
		assert(game.drill.section==i and game.s.tick==1)
		var d=game.drill
		assert(game.f.actor==d.actor and game.f.ranks.companion==d.friend)
		for t in d.CUES[i]+12:game._process(.1)
		assert(d.actor.down==1. and d.actor.collapse==d.FORMS[i])
	key(KEY_SPACE)
	var time=game.s.tick
	key(KEY_PERIOD)
	assert(game.paused and absf(game.drill_frame-1./3.)<.001 and time==game.s.tick)
	key(KEY_T)
	assert(game.drill_speed==1)
	key(KEY_R)
	assert(game.s.tick==1 and game.drill.section==8 and game.paused)
	key(KEY_F9)
	assert(game.clean)
	key(KEY_F9)
	var compact=game.f.pixel_view
	key(KEY_F10)
	assert(game.f.pixel_view!=compact)
	key(KEY_F10)
	key(KEY_SPACE)
	for t in 174:game._process(.1)
	assert(game.drill.actor.rise_tick>=0 and game.drill.actor.down==.0)
	for t in 24:game._process(.1)
	assert(game.drill.section==0)
	key(KEY_ESCAPE)
	assert(game.menu and not game.drill)
	key(KEY_Y)
	assert(game.drill and game.drill.section==0)
	key(KEY_ESCAPE)
	key(KEY_X)
	assert(game.drill and not (game.drill is Study))
	key(KEY_ESCAPE)
	game.silence()
	await create_timer(.48).timeout
	game.queue_free()
	await process_frame
	print("Study navigation, gesture, replay, frame advance, pixel mode & loop PASS")
	quit()
