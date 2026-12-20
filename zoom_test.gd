extends SceneTree
var game

func _initialize():
	run.call_deferred()

func wheel(button,factor=1.,fine=false,pressed=true):
	var event=InputEventMouseButton.new()
	event.button_index=button
	event.factor=factor
	event.shift_pressed=fine
	event.pressed=pressed
	event.position=Vector2(320.,240.)
	game._input(event)

func run():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.sound=false
	var f=game.f
	var initial=f.target_zoom
	wheel(MOUSE_BUTTON_WHEEL_UP)
	assert(f.target_zoom==initial)
	game.handle("play")
	game.handle("pause")
	var state=game.s.rng.state
	for view in ["wide","squad","person"]:
		game.handle(view)
		f.zoom=f.target_zoom
		var start=f.zoom
		wheel(MOUSE_BUTTON_WHEEL_UP)
		assert(is_equal_approx(f.target_zoom,start/1.06) and f.zoom==start)
		wheel(MOUSE_BUTTON_WHEEL_UP,1.,false,false)
		assert(is_equal_approx(f.target_zoom,start/1.06))
		game._process(.016)
		assert(f.zoom<start and f.zoom>f.target_zoom)
		wheel(MOUSE_BUTTON_WHEEL_DOWN)
		assert(is_equal_approx(f.target_zoom,start))
		wheel(MOUSE_BUTTON_WHEEL_UP,1.,true)
		assert(is_equal_approx(f.target_zoom,start/1.015))
		wheel(MOUSE_BUTTON_WHEEL_DOWN,1.,true)
		wheel(MOUSE_BUTTON_WHEEL_UP,.25)
		assert(is_equal_approx(f.target_zoom,start/pow(1.06,.25)))
		wheel(MOUSE_BUTTON_WHEEL_DOWN,.25)
		wheel(MOUSE_BUTTON_WHEEL_UP,120.)
		assert(is_equal_approx(f.target_zoom,start/1.06))
		wheel(MOUSE_BUTTON_WHEEL_DOWN,0.)
		assert(is_equal_approx(f.target_zoom,start))
		for n in 80:f.scroll_zoom(-1,1.,false,1000)
		assert(is_equal_approx(f.target_zoom,start/pow(1.06,2.)))
		for n in 100:f.scroll_zoom(-1,1.,false,1000+n)
		assert(f.target_zoom>start*.8)
		var stop=f.target_zoom
		for n in 5:game._process(.2)
		assert(f.target_zoom==stop and is_equal_approx(f.zoom,stop))
		f.scroll_zoom(1,1.,false,1100)
		assert(f.target_zoom>stop)
		print(view," 1 notch ",start," -> ",start/1.06,", 180 pulses in 100 ms -> ",stop)
	var person=f.actor
	for lens in [1,2]:
		game.handle("lens")
		var near=f.target_zoom
		wheel(MOUSE_BUTTON_WHEEL_UP)
		assert(f.lens==lens and is_equal_approx(f.target_zoom,near/1.06))
		wheel(MOUSE_BUTTON_WHEEL_DOWN)
		assert(f.lens==lens and is_equal_approx(f.target_zoom,near) and f.actor==person)
	game.handle("lens")
	for n in 160:f.scroll_zoom(-1,1.,false,2000+n*100)
	assert(f.target_zoom==2.75)
	for n in 160:f.scroll_zoom(1,1.,false,19000+n*100)
	assert(f.target_zoom==maxf(116.,186./game.get_viewport().get_visible_rect().size.aspect()))
	assert(game.s.tick==0 and game.s.rng.state==state and game.paused)
	print("Wheel zoom, fractional and fine input, burst limit, lenses and pause PASS")
	game.silence()
	game.queue_free()
	await process_frame
	quit()
