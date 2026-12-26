extends SceneTree
var game
var capture=""
func _initialize():run.call_deferred()
func press(code):
	var e=InputEventKey.new()
	e.keycode=code
	e.pressed=true
	game._input(e)
func rect(key)->Rect2:
	for entry in game.ui.regions:
		if entry[1]==key:return entry[0]
	return Rect2()
func click(p):
	var e=InputEventMouseButton.new()
	e.position=p
	e.pressed=true
	e.button_index=MOUSE_BUTTON_LEFT
	game._input(e)
func draw(label=""):
	game.ui.queue_redraw()
	await process_frame
	await process_frame
	if capture=="" or label=="":return
	await RenderingServer.frame_post_draw
	var img=root.get_texture().get_image()
	assert(img.save_jpg(capture+"/"+label+".jpg",.97)==OK)
func run():
	if OS.get_cmdline_user_args().size():capture=OS.get_cmdline_user_args()[0]
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.silence()
	game.sound=false
	press(KEY_3)
	press(KEY_ENTER)
	press(KEY_SPACE)
	game._process(.1)
	var v=game.f.vision
	var s=game.s
	var total=s.initial[0]+s.initial[1]
	var veil=game.veil
	var bodies=game.f.ranks.contacts
	var seed0=s.rng.state
	var unit=game.unit()
	var enemy=s.groups[1][0].people[2]
	assert(game.paused and v.enabled and not v.outline and veil.visible)
	await draw("on")
	var button=rect("fog")
	assert(button.size.x>=100 and not button.intersects(rect("vision")))
	assert(game.ui.pick(button.get_center())=="fog")
	var own=v.contacts.duplicate()
	var known=v.mask().get_data()
	var before=bodies.visible_instance_count
	assert(not v.sees(1,enemy) and before<total)
	click(button.get_center())
	assert(not v.enabled and not veil.visible and v.sees(1,enemy))
	assert(bodies.visible_instance_count==total and v.contacts==own)
	for j in 10:game._process(.25)
	await draw("off")
	assert(rect("fog")==button and v.mask().get_data()==known)
	click(game.f.surface_project(enemy.at,.8))
	assert(game.team==0 and game.unit()==unit)
	press(KEY_M)
	assert(v.enabled and veil.visible and not v.sees(1,enemy))
	assert(bodies.visible_instance_count==before and known==v.mask().get_data())
	assert(s.rng.state==seed0 and s.tick==0 and game.paused)
	print("Click, shortcut and paused restoration ",before," / ",total," / ",bodies.visible_instance_count," PASS")
	press(KEY_M)
	press(KEY_Y)
	assert(v.outline and not v.enabled and veil.visible and veil.picking)
	assert(not veil.shader.get_shader_parameter("fog_active"))
	press(KEY_PERIOD)
	assert(not v.enabled and s.tick==1 and v.tick==1 and v.count<s.initial[1])
	await draw("edge")
	press(KEY_X)
	game._process(.1)
	assert(v.observer_id==game.f.actor.identity and not v.enabled)
	press(KEY_M)
	assert(v.enabled and v.outline and veil.shader.get_shader_parameter("fog_active"))
	press(KEY_Y)
	assert(not v.outline and v.enabled and veil.visible)
	press(KEY_HOME)
	press(KEY_F3)
	game._process(.1)
	assert(v.squad_id==game.unit().id)
	press(KEY_M)
	press(KEY_TAB)
	game._process(.1)
	assert(v.team==1 and not v.enabled and not veil.visible)
	press(KEY_K)
	assert(game.following==s.support.own(1)[0] and v.squad_id==game.following.unit.id)
	press(KEY_K)
	assert(game.following==s.support.own(1)[1])
	press(KEY_K)
	assert(game.following==s.support.own(1)[0])
	press(KEY_HOME)
	press(KEY_F9)
	await draw()
	assert(not rect("fog").has_area())
	press(KEY_F9)
	press(KEY_R)
	press(KEY_ENTER)
	assert(not v.enabled and not v.fog and game.s.tick==0)
	press(KEY_ESCAPE)
	press(KEY_ENTER)
	press(KEY_2)
	press(KEY_ENTER)
	assert(game.s.scenario==1 and not v.enabled)
	game._process(.1)
	assert(not v.enabled and game.s.tick==1)
	press(KEY_M)
	assert(v.enabled and veil.visible)
	print("Independent range, observer, squad, side, restart and fresh map PASS")
	game.silence()
	game.queue_free()
	# Allow the audio mixer to retire the menu voice before SceneTree exits.
	await create_timer(.35).timeout
	quit()
