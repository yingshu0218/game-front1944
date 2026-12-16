extends SceneTree
var game
func _initialize():
	run.call_deferred()
func press(code):
	var event=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	game._input(event)
func click(name):
	game.ui.regions.clear()
	game.ui.queue_redraw()
	await process_frame
	await process_frame
	for pair in game.ui.regions:
		if pair[1]!=name:continue
		var e=InputEventMouseButton.new()
		e.position=pair[0].get_center()
		e.pressed=true
		e.button_index=MOUSE_BUTTON_LEFT
		game._input(e)
		return
	assert(false,"Button not found: "+name)
func run():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.sound=false
	for key in [KEY_C,KEY_F,KEY_Y,KEY_B,KEY_9,KEY_J,KEY_X,KEY_F3,KEY_F4,KEY_1]:
		press(key)
		game._process(.1)
	assert(game.menu and game.s.tick==0 and game.s.units.size()==8)
	await click("play")
	assert(not game.menu and not game.paused and game.ui.regions.size()==2)
	for i in 47:game._process(.1)
	assert(game.s.tick==47)
	press(KEY_SPACE)
	for i in 3:game._process(.22)
	assert(game.paused and game.s.tick==47)
	press(KEY_PERIOD)
	assert(game.paused and game.s.tick==48 and game.f.saved_alpha==1.)
	press(KEY_SPACE)
	game._process(.016)
	assert(game.s.tick==48 and game.f.saved_alpha==1.)
	press(KEY_SPACE)
	await click("slot2")
	press(KEY_F3)
	assert(game.view==game.SQUAD and game.f.track_unit==game.s.groups[0][2])
	press(KEY_X)
	var actor=game.f.actor
	press(KEY_BRACKETRIGHT)
	assert(game.individual and game.f.actor!=actor)
	press(KEY_TAB)
	assert(game.team==1 and game.f.actor in game.s.groups[1][2].people)
	press(KEY_F4)
	assert(game.view==game.CARE)
	press(KEY_HOME)
	press(KEY_4)
	game.assign(Vector2(31,22))
	assert(game.unit().mission==null)
	press(KEY_1)
	var untouched=game.s.groups[0][0].mission
	game.assign(Vector2(31,22))
	assert(game.unit().mission.center==Vector2(31,22))
	assert(game.s.groups[0][0].mission==untouched)
	press(KEY_B)
	assert(game.unit().mission.post==0)
	press(KEY_R)
	game._process(.1)
	assert(game.confirm=="restart" and game.s.tick==48)
	press(KEY_ESCAPE)
	assert(game.confirm=="" and game.paused)
	await click("restart")
	await click("yes")
	assert(game.s.tick==0 and game.runner==game.SEED and not game.paused and game.team==0)
	press(KEY_T)
	assert(game.speed==3)
	press(KEY_F9)
	assert(game.clean)
	press(KEY_ESCAPE)
	assert(not game.clean)
	var checked=false
	var found=false
	for i in 2400:
		game.s.step()
		if not checked and game.s.tick==137:
			var now=game.s.tick
			var rng=game.s.rng.state
			var missions=game.s.groups[0].map(func(u):return u.mission)
			press(KEY_Z)
			assert(game.individual and game.f.actor.action.mode>0)
			var previous=game.f.actor
			press(KEY_Z)
			assert(game.f.actor!=previous and game.f.actor.action.mode>0)
			assert(game.f.actor==game.unit().people[game.person] and game.team==0)
			assert(now==game.s.tick and rng==game.s.rng.state)
			assert(missions==game.s.groups[0].map(func(u):return u.mission))
			press(KEY_HOME)
			checked=true
		if not found and game.s.groups[0].any(func(u):return u.people.any(func(m):return m.edge==game.s.behavior.Corner.OUT)):
			var current=game.s.tick
			var state=game.s.rng.state
			var orders=game.s.groups[0].map(func(u):return u.mission)
			press(KEY_C)
			assert(game.individual and game.team==0 and game.f.actor.edge!=0)
			assert(game.f.actor==game.unit().people[game.person])
			var subject=game.f.actor
			press(KEY_C)
			assert(game.f.actor!=subject and game.team==0)
			press(KEY_HOME)
			assert(game.view==game.WIDE and game.s.tick==current and game.s.rng.state==state)
			assert(game.s.groups[0].map(func(u):return u.mission)==orders)
			found=true
		game.s.events.clear()
		if game.s.winner>=0:break
	assert(game.s.winner>=0 and found and checked)
	await click("new")
	assert(game.runner==game.SEED+1 and game.s.tick==0 and game.s.units.size()==8)
	await click("home")
	await click("yes")
	assert(game.menu and game.s.tick==0 and game.s.units.size()==8)
	press(KEY_ENTER)
	assert(not game.menu and game.runner==game.SEED)
	print("Single menu, buttons, time, follow, targets, replay and restart PASS")
	game.silence()
	await create_timer(.32).timeout
	game.queue_free()
	await process_frame
	quit()
