extends SceneTree
var g
func _initialize():run.call_deferred()

func draw_hud():
	g.ui.queue_redraw()
	await process_frame
	await process_frame

func button(id:String)->Vector2:
	for entry in g.ui.regions:
		if entry[1]==id:return entry[0].get_center()
	assert(false,"Button not found "+id)
	return Vector2.ZERO

func click(p:Vector2,right=false,shift=false):
	var ev=InputEventMouseButton.new()
	ev.position=p
	ev.button_index=MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT
	ev.shift_pressed=shift
	ev.pressed=true
	g._input(ev)
	ev.pressed=false
	g._input(ev)

func start(mode:int):
	g.mode=mode
	g.player=0
	g.count=300
	g.menu=false
	g.entry_seed=194407
	g.common_reset()
	g.f.reset(g.s)
	g.chosen=[g.s.units[1]]
	g._process(.1)
	await draw_hud()

func run():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.sound=false
	await start(1)
	var u=g.chosen[0]
	click(button("post1"),true)
	assert(u.mission and u.mission.post==1 and u.auto)
	click(button("objective"))
	assert(g.targeting)
	click(button("post0"))
	assert(u.mission.post==0 and not g.targeting)
	click(g.ui.radar_point(Vector2(18.,60.)),true)
	assert(u.mission.post==2)
	click(g.ui.radar_point(Vector2(-90.,36.)),true)
	assert(u.mission.post==-1 and u.mission.center.distance_to(Vector2(-90.,36.))<.01)
	click(g.ui.radar_point(Vector2(-88.,10.)),true,true)
	assert(not u.mission and not u.auto)
	click(button("move"))
	click(g.ui.radar_point(Vector2(-65.,-12.)))
	assert(not u.mission and not u.auto and not g.moving)
	click(button("post1"),true)
	g.watch_contact()
	g.handle("pause")
	var resolved=0
	var seen=0
	for frame in 190:
		g._process(.1)
		var actor=g.f.track_unit
		if actor:assert(actor==u)
		if actor==u and u.relay.active:seen+=1
		for ray in g.f.bursts.rays:
			if ray[14]==0 and ray[2]==g.s.tick:
				assert(is_equal_approx(ray[1].y,.09))
				resolved+=1
	assert(resolved>0 and seen>0)
	g.handle("pause")
	var step=g.s.tick
	g._process(.1)
	assert(u.mission.post==1 and step==g.s.tick)
	print("Click, retarget, radar, move, pause, locked F3 follow and ",resolved," ground endpoints PASS")
	g.end_watch()
	await start(2)
	u=g.chosen[0]
	click(g.ui.radar_point(Vector2(-100.,0.)),true)
	assert(not u.mission and u.pos.distance_to(Vector2(-100.,0.))<4.)
	click(button("objective"))
	click(button("post2"))
	assert(u.mission and u.mission.post==2 and u.path.is_empty())
	g.launch_lab()
	for i in 16:g._process(.1)
	assert(u.mission.post==2 and not u.path.is_empty() and not g.s.editing)
	g.handle("watch")
	assert(not u.mission and u.auto)
	print("Deployment, queued mission, launch and release PASS")
	g.silence()
	await create_timer(.45).timeout
	g.queue_free()
	await process_frame
	quit()
