extends SceneTree
var g
func _initialize():run.call_deferred()
func key(code):
	var event=InputEventKey.new()
	event.pressed=true
	event.keycode=code
	g._input(event)
func run():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	if "--crossing" in OS.get_cmdline_user_args():
		assert(g.street and g.street.crossing)
		key(KEY_ESCAPE)
	assert(g.menu)
	g.player=0
	g.audio_gesture=true
	g.open_street(true)
	assert(g.paused and g.cast_wait and g.street.crossing)
	g._process(.1)
	assert(g.s.tick==0)
	key(KEY_SPACE)
	assert(not g.cast_wait and not g.paused)
	for t in 20:g._process(.1)
	assert(g.s.tick==20 and g.street.squads[0].relay.active and g.s.contact_system.rounds[0]>0)
	assert(g.f.actor==g.street.actor() and g.street.squads[0].relay.steps>=1)
	key(KEY_SPACE)
	var at=g.street.actor().at
	g._process(.1)
	assert(at==g.street.actor().at and g.s.tick==20)
	key(KEY_PERIOD)
	assert(g.s.tick==20 and g.paused and absf(g.street.frame-1./3.)<.001)
	key(KEY_T)
	assert(g.street.speed==1)
	key(KEY_B)
	assert(g.street.wide)
	key(KEY_TAB)
	assert(not g.street.wide)
	var pixels=g.f.pixel_view
	key(KEY_F10)
	assert(g.f.pixel_view!=pixels)
	key(KEY_F10)
	key(KEY_R)
	assert(g.s.tick==0 and g.street.crossing)
	key(KEY_ESCAPE)
	key(KEY_B)
	assert(not g.street.crossing)
	key(KEY_ESCAPE)
	key(KEY_F)
	assert(g.street.crossing and g.s.tick==0)
	key(KEY_ESCAPE)
	assert(g.menu)
	g.silence()
	await create_timer(.48).timeout
	g.queue_free()
	await process_frame
	print("Crossing entry, gesture, pause, slow, switch, retry, pixel & original scene PASS")
	quit()
