extends SceneTree
var game
func _initialize():
	run.call_deferred()
func press(code):
	var event=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	game._input(event)
func mouse_down(where,button,shift=false):
	var e=InputEventMouseButton.new()
	e.position=where
	e.pressed=true
	e.shift_pressed=shift
	e.button_index=button
	game._input(e)

func draw():
	game.ui.queue_redraw()
	await process_frame
	await process_frame

func run():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.sound=false
	press(KEY_ENTER)
	# The approach now precedes the first spoken attack order. Individual
	# actions must already be active without a bubble during the march.
	game.step_once()
	assert(game.s.opening)
	for u in game.s.units:
		assert(not u.orders.visible(game.s,u))
		for m in u.people:assert(m.decision.action!=game.s.Orders.Action.FREE)
	for n in 200:
		if not game.s.opening:break
		game.step_once()
	assert(not game.s.opening)
	for n in 11:game._process(.1)
	var state=game.s.rng.state
	var start=game.s.tick
	await draw()
	var ui=game.ui
	var id=game.s.groups[0][1].id
	assert(ui.calls.has(id))
	for a in ui.calls:
		var u=game.s.contact_system.by_id[a]
		var bubble=ui.calls[a]
		assert(u.orders.visible(game.s,u) and bubble[0]==u.people[u.lead].identity)
		assert(bubble[1]==u.orders.spoken and bubble[2].distance_to(game.f.helmet(u.people[u.lead]))<1.)
		for b in ui.calls:
			if a!=b:assert(not bubble[3].intersects(ui.calls[b][3]))
	press(KEY_1)
	mouse_down(ui.calls[id][3].get_center(),MOUSE_BUTTON_LEFT)
	assert(game.unit().id==id)
	press(KEY_F9)
	await draw()
	assert(ui.calls.is_empty())
	press(KEY_F9)
	await draw()
	assert(ui.calls.has(id) and game.s.tick==start and game.s.rng.state==state)
	print("Visible issuers, non-overlap, selection, clean view and read-only drawing PASS")
	game.silence()
	game.queue_free()
	await create_timer(.35).timeout
	quit()
