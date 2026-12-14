extends SceneTree
# Exercise real user commands with or without a GPU. Optional native stills.
var game
var out=""
func _initialize():
	if "stills" in OS.get_cmdline_user_args():out=OS.get_cmdline_user_args()[-1]
	run.call_deferred()

func key(k):
	var e=InputEventKey.new()
	e.pressed=true
	e.keycode=k
	game._input(e)

func snap(label):
	if out=="":return
	game.ui.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_webp(out+"/"+label+".webp",true,.959)

func inspect(actor):
	var r=game.f.ranks
	var n=actor.kit+8
	var ok=false
	for i in r.props[n].visible_instance_count:
		var b=r.mounts[n]
		var j=i*20
		var m=r.staging[6+game.street.side*3]
		for k in r.ranks[6+game.street.side*3].visible_instance_count:
			if m[k*20+19]!=b[j+19]:continue
			for c in 20:assert(m[k*20+c]==b[j+c])
			ok=true
	assert(ok and int(r.mounts[n][18])/8==actor.kit)
	assert(game.ui.illustrations[actor.kit].get_width()==320)

func run():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.f.set_weather(0,true)
	game.f.set_season(true)
	game.f.quality(false)
	game.player=0
	if not game.menu:
		assert(game.street and game.s.tick==0)
		key(KEY_ESCAPE)
	await snap("home")
	key(KEY_0)
	await snap("roster")
	key(KEY_0)
	key(KEY_B)
	assert(not game.paused and not game.menu and game.street and game.s.troops==[12,9] and game.street.auto_view)
	assert(not game.f.flag_cloth[1].get_parent().visible)
	assert(game.f.street_cover.visible and game.f.street_snow.visible)
	game.f.set_season(false)
	assert(game.f.street_cover.visible and not game.f.street_snow.visible)
	game.f.set_season(true)
	var seen=[0,0,0,0]
	var heard=[0,0,0,0]
	game.sound=true
	var early_drop=false
	var checked=0
	var cycles=0
	var voiced=0
	for i in 180:
		if out!="":game.paused=false
		var mix0=game.field_audio
		var before=mix0.followed_pulses
		game._process(.1)
		var d=game.street
		assert(d.separation()>=game.Street.EDGE*2.)
		if i<90 and not d.wide and not d.available(d.actor()) and d.actor().down>.44:early_drop=true
		if not d.wide:
			var a=d.actor()
			var profile=[3,6,5,7].find(a.kit)
			if a.fired==game.s.tick:
				assert(mix0.followed_pulses==before+1 and mix0.last_pulse==game.s.tick)
				assert(mix0.last_front.playing and mix0.last_front.stream in mix0.bank[a.kit])
				voiced+=1
				if profile>=0:
					seen[profile]+=1
					if mix0.last_front.volume_db> -9.:heard[profile]+=1
					var matching=false
					for r in game.f.bursts.rays:
						if r[2]==game.s.tick and r[8] and game.f.point(a.at).distance_to(r[0])<2.5:matching=true
					assert(matching)
			if a.kit==1 and a.lift>.9 and game.s.tick-a.fired in [4,9]:
				assert(game.f.ranks.wrist_phase(a,game.s.tick,d.frame)>.15)
				cycles+=1
			if i in [51,58,66,75,97,102,125,133,141,163,168] and a.lift>.985:
				var r=game.f.ranks
				var stamp=r.mounts[a.kit+8]
				var visible=false
				for j in r.props[a.kit+8].visible_instance_count:
					var pos=Vector2(stamp[j*20+3],stamp[j*20+11])
					if pos.distance_to(a.visible_at(d.frame))>.06:continue
					visible=true
					var row=roundi(stamp[j*20+19])
					assert(r.pixels[r.ROW_BYTES*row+8]>=251)
					assert(absf(r.pixels[r.ROW_BYTES*row+9]/255.-r.response_phase(a,game.s.tick,d.frame))<.006)
					assert(absf(fposmod(stamp[j*20+18],1.)*2.-r.wrist_phase(a,game.s.tick,d.frame))<.005)
				assert(visible)
				checked+=1
		if i in [9,20,27,32,39,44,45,48,50,53,55,57,59,61,64,67,70,72,76,80,87,98,107,114,125,133,141,148,158,168]:
			await snap("street"+str(i))
	print("Followed rapid events with on-screen cues ",seen," sound ",heard," actual pulses ",voiced," cycles ",cycles," poses ",checked)
	assert(seen[0]>=6 and seen[1]>=6 and seen[2]>=8 and heard==seen and early_drop and checked>=5)
	assert(cycles>=2 and game.field_audio.heard_cycles>=cycles and game.field_audio.heard_falls>0)
	# Exercise the eight buttons while every equipment class is still represented.
	game.sound=false
	game.street_run=0
	game.open_street()
	for j in 59:
		game.paused=false
		game._process(.1)
	key(KEY_SPACE)
	var t=game.s.tick
	assert(game.paused)
	var pose_buffer=game.f.ranks.pixels.duplicate()
	var frozen=game.f.actor.exchanges
	for j in 4:game._process(.15)
	assert(game.s.tick==t and game.f.actor.exchanges==frozen and game.f.ranks.pixels==pose_buffer)
	for k in 8:
		key(KEY_1+k)
		game._process(.1)
		var a=game.f.actor
		assert(a.kit==game.Street.ORDER[k] and not game.street.auto_view)
		inspect(a)
		assert(game.s.tick==t)
		await snap("model"+str(k))
	key(KEY_TAB)
	assert(game.street.side==0)
	key(KEY_0)
	assert(game.pop=="roster")
	await snap("list")
	key(KEY_TAB)
	assert(game.roster_unit().team==1)
	game.handle("watch_member1")
	assert(game.f.actor==game.street.squads[1].people[1] and game.pop=="")
	key(KEY_B)
	assert(game.street.wide)
	await snap("square")
	var e=InputEventMouseButton.new()
	e.pressed=true
	e.button_index=MOUSE_BUTTON_RIGHT
	e.position=game.f.project(Vector2(-6,2))
	game._input(e)
	assert(game.street.moved and game.street.point.distance_to(game.s.nearest(game.s.behavior.clamp_street(Vector2(-game.Street.EDGE-2.,2),0)))<.2)
	key(KEY_F9)
	assert(game.clean)
	key(KEY_ESCAPE)
	assert(not game.clean and game.street)
	key(KEY_ENTER)
	assert(game.street.auto_view)
	key(KEY_T)
	key(KEY_SPACE)
	game._process(.2)
	assert(game.s.tick==t+1)
	key(KEY_R)
	assert(game.street.auto_view and game.s.tick==0 and not game.paused)
	for j in 249:
		game._process(.25)
		if game.street.victor>=0:break
	assert(game.street.victor>=0 and game.paused)
	key(KEY_ESCAPE)
	assert(game.menu and not game.street and game.f.flag_cloth[1].get_parent().visible)
	assert(not game.f.street_cover.visible and not game.f.street_snow.visible)
	game.mode=1
	game.count=500
	game.play()
	assert(game.s.troops==[250,250] and game.paused)
	key(KEY_0)
	var u=game.roster_unit()
	assert(u.team==0 and u.kind==0)
	var normal=u.people[8].kit
	game.handle("extra_support")
	assert(u.people[8].kit==game.Roster.US_SUPPORT)
	game.handle("extra_support")
	assert(u.people[8].kit==normal)
	key(KEY_0)
	key(KEY_SPACE)
	game._process(.2)
	assert(game.s.tick>0)
	key(KEY_0)
	game.handle("extra_support")
	assert(u.people[8].kit==normal)
	game.silence()
	await create_timer(.4).timeout
	game.queue_free()
	await process_frame
	print("STREET UI PASS. 8 attached meshes and poses, controls, roster follow, orders, timing, result, reset, deploy and 500-person match.")
	quit()
