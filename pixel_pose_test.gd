extends SceneTree
# Camera, viewport and fixed-step checks. No external test harness needed.
var game
const SETTINGS="user://settings.cfg"
func _initialize():run.call_deferred()

func key(k):
	var e=InputEventKey.new()
	e.pressed=true
	e.keycode=k
	game._input(e)

func render_check(width):
	var view=game.f
	var a=game.s.tick
	var cam=view.camera.transform
	var p=view.project(view.focus,1.)
	var rng=game.s.rng.state
	var ui_size=game.ui.size
	var previous=view.lite
	var sample=view.ranks.pixels.duplicate()
	key(KEY_F10)
	assert(view.pixel_view and root.scaling_3d_scale==.5)
	assert(root.scaling_3d_mode==Viewport.SCALING_3D_MODE_BILINEAR)
	assert(view.camera.transform==cam and p.is_equal_approx(view.project(view.focus,1.)))
	assert(view.lite==previous and game.ui.size==ui_size)
	assert(view.ranks.pixels==sample and game.s.tick==a and game.s.rng.state==rng)
	assert(view.ranks.compact==width and view.ranks.far_batches.size()==14)
	assert(view.ranks.distant.get_shader_parameter("pose_palette")==view.ranks.palette)
	for batch in view.ranks.far_batches:
		assert(batch.material_override==(view.ranks.distant if width else view.ranks.mat))
	game.handle("pixel_view")
	assert(not view.pixel_view and root.scaling_3d_scale==1. and not view.ranks.compact)
	assert(game.ui.size==ui_size and game.s.tick==a and game.s.rng.state==rng)

func run():
	var saved=FileAccess.file_exists(SETTINGS)
	var original=FileAccess.get_file_as_bytes(SETTINGS) if saved else PackedByteArray()
	game=load('res://main.tscn').instantiate()
	root.add_child(game)
	game.set_process(false)
	game.sound=false
	game.f.set_pixel_view(false)
	if game.menu:key(KEY_9)
	var d=game.street
	assert(d and not d.auto_view and not d.companion_view and not d.wide)
	assert(game.s.tick==30 and d.side==0 and d.slot==11 and d.speed==2)
	assert(game.f.actor==d.actor())
	render_check(false)
	key(KEY_PERIOD)
	assert(game.paused and game.s.tick==30 and is_equal_approx(d.frame,1./3.))
	for k in 6:game._process(.1)
	assert(game.s.tick==30 and is_equal_approx(d.frame,1./3.))
	key(KEY_PERIOD)
	game.handle("street_step")
	assert(game.s.tick==31 and d.frame<.001)
	game.handle("street_pause")
	for k in 44:game._process(.1)
	assert(game.s.tick==42 and d.actor().lift>.98 and d.actor().motion.x>.8)
	assert(game.f.ranks.subject==d.actor())
	var a=game.s.rng.state
	key(KEY_SPACE)
	render_check(false)
	var pos=d.actor().at
	for k in 3:game._process(.1)
	assert(game.s.tick==42 and game.s.rng.state==a and d.actor().at==pos)
	for k in 9:key(KEY_PERIOD)
	assert(game.s.tick==45 and d.actor().lift>.98 and d.actor().fired>=42 and game.paused)
	print("PASS close-up, quarter time, steady pose, pause, 1/30 steps, view and ID invariance")
	key(KEY_ESCAPE)
	assert(game.menu)
	game.mode=1
	game.count=500
	game.entry_seed=194407
	game.menu=false
	game.common_reset()
	game.f.reset(game.s)
	game.f.zoom=186.
	game.f.target_zoom=186.
	game.f.focus=Vector2.ZERO
	game.f.set_view(.0)
	game.f.sync(.0)
	assert(game.s.troops==[250,250] and game.f.ranks.contacts.visible_instance_count==500)
	render_check(true)
	key(KEY_F10)
	game.f.set_pixel_view(false)
	game.restore()
	assert(game.f.pixel_view)
	game.f.zoom=8.
	game.f.target_zoom=8.
	game.f.set_view(.0)
	assert(not game.f.ranks.compact)
	game.f.zoom=186.
	game.f.target_zoom=186.
	game.f.set_view(.0)
	assert(game.f.ranks.compact)
	game.home()
	assert(game.f.pixel_view and not game.f.ranks.compact)
	key(KEY_9)
	assert(game.s.tick==30 and game.f.pixel_view and not game.f.ranks.compact)
	key(KEY_ENTER)
	assert(game.street.auto_view)
	game.silence()
	if saved:
		var file=FileAccess.open(SETTINGS,FileAccess.WRITE)
		file.store_buffer(original)
		file.close()
	else:DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	print("PASS 500 actors, distant palette, zoom, persistence, full-detail restoration and menu exit")
	await create_timer(.62).timeout
	game.queue_free()
	await process_frame
	await create_timer(.22).timeout
	quit()
