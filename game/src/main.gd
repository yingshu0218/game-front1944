extends Node
## APPLICATION / controls. All local play, no server or account required.
const Roster=preload("res://src/roster.gd")
const Match = preload("res://src/simulation.gd")
const Front = preload("res://src/front.gd")
const HUD = preload("res://src/hud.gd")
const Trial=preload("res://src/test_drive.gd")
var trial=null
const Duel=preload("res://src/duel.gd")
var duel=null
var duel_session=0
const Street=preload("res://src/street.gd")
var street=null
var street_run=0
var cast_wait=false
const Study=preload("res://src/field_study.gd")
const Drill=preload("res://src/rehearsal.gd")
var drill=null
var drill_speed=0
var drill_frame=0.
const DEMO_SPEED=[1.,.5,.25]
const SPEEDS = [.5,1.,2.]
const HITS = preload("res://assets/rumble.wav")
const CLICK = preload("res://assets/press.wav")
const ORDER = preload("res://assets/confirm.wav")
var s
var f = Front.new()
var ui = HUD.new()
var mode = 1
var player = 0
var count = 400
var chosen = []
var groups = {}
var car=null
var calling=false
var linking=false
const Armor=preload("res://src/armor.gd")
const FORMATIONS=["常规","纵队","疏开"]
var ride_watch=null
var motor=AudioStreamPlayer.new()
var help_page=0
var menu = true
var pop = ""
var sound = true
var audio_gesture=OS.has_feature("web")
var paused = true
var clean = false
var speed = 1
var build_kind = -1
var moving = false
var targeting=false
var origin = Vector2.ZERO
var drag = false
var pan = false
var on_map = false
var notice = ""
var notice_time = 0.
var accumulator = 0.
var music = AudioStreamPlayer.new()
var wind = AudioStreamPlayer.new()
var cues = []
var index = 0
var thud_time = 0.
var field_audio=preload("res://src/field_audio.gd").new()
var measuring=false
var await_contact=false
var spotlight=false
var individual=false
var person_no=-1
var relief_watch=false
var current_job=null
var last_scene_tick=0
const FOOT=[preload("res://assets/step0.wav"),preload("res://assets/step1.wav"),preload("res://assets/step2.wav")]
const CLOTH=preload("res://assets/rustle.wav")
const SLOSH=preload("res://assets/wetstep.wav")
var rain_bed=AudioStreamPlayer.new()
var hearth=AudioStreamPlayer.new()
const VISITS=[
	[Vector2(1.,-6.),34.8,.53,.53,2.1,"圣弥村"],
	[Vector2(-28.,-63.),28.,.61,.48,2.1,"苹果园"],
	[Vector2(20.,69.),30.,.36,.45,2.1,"货运站"]]
var visit=-1
var backdrop=[]
var heard_person=null
var heard_step=-1
var last_posture=0.
var old_zoom=72.
var old_yaw=.41
var entry_seed = 441
var last_hover = ""
var used_intro = false

func _ready():
	get_tree().auto_accept_quit=false
	Engine.max_fps=75
	randomize()
	add_child(f)
	add_child(music)
	add_child(wind)
	music.stream=preload("res://assets/theme.ogg")
	music.volume_db=-6
	wind.stream=preload("res://assets/field.ogg")
	wind.volume_db=-9
	wind.play()
	add_child(rain_bed)
	add_child(hearth)
	rain_bed.stream=preload("res://assets/shower.ogg")
	hearth.stream=preload("res://assets/hearth.ogg")
	for bed in [rain_bed,hearth]:
		bed.volume_db=-65.
		bed.play()
	add_child(motor)
	motor.stream=preload("res://assets/motor.ogg")
	motor.volume_db=-65.
	motor.play()
	for i in 12:
		var audio=AudioStreamPlayer.new()
		add_child(audio)
		cues.append(audio)
	field_audio.setup(self)
	ui.f=f
	ui.app=self
	add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	restore()
	home()
	get_viewport().size_changed.connect(func():ui.queue_redraw())
	if "--crossing" in OS.get_cmdline_user_args():
		open_street(true)
	elif "--response" in OS.get_cmdline_user_args():
		open_study(8 if "--aid" in OS.get_cmdline_user_args() else 0)
	elif "--armor" in OS.get_cmdline_user_args():
		open_duel(1 if "--axis" in OS.get_cmdline_user_args() else 0)
	elif "--street" in OS.get_cmdline_user_args():
		open_street()
		if "--companion" in OS.get_cmdline_user_args():street_command("street_companions")
		elif "--motion" in OS.get_cmdline_user_args():start_motion_view()
		elif "--cast7" in OS.get_cmdline_user_args():start_cast_view(6)
		elif "--cast8" in OS.get_cmdline_user_args():start_cast_view(7)
	if not OS.has_feature("web") and "--check-install" in OS.get_cmdline_user_args():
		check_install.call_deferred()

func check_install():
	# Opt-in desktop test for packaged builds. Does not alter saved preferences.
	set_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	mode=Match.FIELD
	count=500
	player=0
	menu=false
	entry_seed=194407
	common_reset()
	f.reset(s)
	var u=s.units[1]
	var result=s.fleet.book(s,u,Vector2(-28.,1.))
	paused=false
	# Real traffic can delay this trip. Require the booked squad to arrive,
	# with a finite timeout for congestion.
	for i in 400:
		_process(.25)
		if i>=63 and s.fleet.carried[0]>=u.people.size() and not u.aboard:break
	print("Install transport tick ",s.tick," completed trips ",s.fleet.trips)
	var check=s.contact_system.rounds.min()>0 and s.contact_system.car_rounds.min()>0
	seek_contact()
	if spotlight:
		for i in 7:_process(.1)
		check=check and (f.track_unit!=null) and f.zoom<12.
	print("Contact check ",check," rounds=",s.contact_system.rounds," armor=",s.contact_system.car_rounds)
	await get_tree().process_frame
	await get_tree().process_frame
	var pass_test=check and result=="" and s.fleet.trips[0]>0 and not u.aboard and s.fleet.carried[0]>=u.people.size() and s.fleet.cars.size()==12 and s.max_people==250 and s.fleet.armor.roster.size()==8 and s.fleet.armor.plans.min()>0
	print("West1944 ",ProjectSettings.get_setting("application/config/version")," install check ",("PASS" if pass_test else "FAIL")," vehicles=",s.fleet.cars.size()," delivered=",s.fleet.carried)
	f.street_view=false
	open_street()
	var transitional=false
	for i in 57:
		_process(.1)
		var observer=street.actor()
		if observer.down>.22 and observer.down<.78:transitional=true
	var occupancy=street.squads[0].sheltered+street.squads[1].sheltered
	var ready=transitional and occupancy>=12 and f.street_cover.visible and f.street_cover.mesh.get_surface_count()==1 and f.street_snow.mesh.get_surface_count()==1
	print("Shelter and fall check ",("PASS" if ready else "FAIL")," occupancy=",occupancy," transition=",transitional)
	var complete=ready and s.troops.max()<=12 and s.contact_system.rounds.min()>0 and street.squads.size()==2
	handle("street_pause")
	for i in 8:
		handle("street_kit"+str(i))
		var kit=Street.ORDER[i]
		var count=f.ranks.props[kit+8].visible_instance_count
		if street.count_for(i)>0:complete=complete and f.actor.kit==kit and count>0
	# Follow one actor across an actual gap between actions in the packaged build.
	handle("street_kit0")
	handle("street_pause")
	var focus_actor=street.actor()
	var maintained=false
	var first=-1
	var uninterrupted=true
	for i in 91:
		_process(.1)
		if focus_actor.fired==s.tick:
			if first>=0 and s.tick-first>=Match.Contact.CYCLE[focus_actor.kit]-Match.Contact.JITTER[focus_actor.kit] and uninterrupted:
				maintained=true
				break
			first=s.tick
			uninterrupted=true
		elif first>=0 and focus_actor.lift<.94:uninterrupted=false
	print("Continuous pose check ",("PASS" if maintained else "FAIL")," time ",s.tick)
	complete=complete and maintained
	pass_test=pass_test and complete
	var included=field_audio.bank.size()==8 and field_audio.accents.size()==2
	for num in field_audio.bank.size():
		var variant=field_audio.bank[num]
		included=included and variant.size()==field_audio.TAKES[num] and field_audio.distant[num]!=null
		for clip in variant:included=included and clip!=null and clip.get_length()>.45
	for audio0 in field_audio.THUNDER:included=included and audio0.get_length()>1.
	included=included and field_audio.BURST.get_length()>1. and field_audio.ECHO.get_length()>1.
	for i0 in 2:
		var rig0=f.fleet_view.rigs[4+i0*6]
		included=included and rig0.sliding!=null and rig0.roof!=null and rig0.wheels.size()==12+4*i0
	print("Sound bank check ",("PASS" if included else "FAIL"))
	pass_test=pass_test and included
	print("Street install check ",("PASS" if complete else "FAIL")," models=",f.ranks.props.size()," actors=",s.troops)
	silence()
	await get_tree().create_timer(.3,true,false,true).timeout
	get_tree().quit(0 if pass_test else 2)

func restore():
	var cfg=ConfigFile.new()
	cfg.load("user://settings.cfg")
	mode=clampi(int(cfg.get_value("play","mode",1)),0,2)
	player=clampi(int(cfg.get_value("play","player",0)),0,1)
	count=int(cfg.get_value("play","size",400))
	if count not in [300,400,500]:count=400
	sound=cfg.get_value("play","sound",true)
	f.set_season(bool(cfg.get_value("play","winter",true)))
	f.set_weather(clampi(int(cfg.get_value("play","weather",0)),0,2),true)
	f.quality(cfg.get_value("play","low",OS.has_feature("web")))
	f.set_pixel_view(bool(cfg.get_value("play","pixel_view",false)))
	AudioServer.set_bus_mute(0,not sound)

func save_options():
	var cfg=ConfigFile.new()
	for pair in [["mode",mode],["player",player],["size",count],["sound",sound],["low",f.lite],["pixel_view",f.pixel_view],["weather",f.skies.pick],["winter",f.season.winter]]:
		cfg.set_value("play",pair[0],pair[1])
	cfg.save("user://settings.cfg")

func cue(stream,volume=-6.,pitch=1.):
	if not sound:return
	var audio=cues[index]
	audio.stream=stream
	audio.pitch_scale=pitch
	audio.volume_db=volume
	audio.play()
	index=(index+1)%cues.size()

func cancel_action():
	targeting=false
	linking=false
	calling=false
	moving=false
	build_kind=-1
	drag=false
	pan=false
	on_map=false

func common_reset():
	visit=-1
	backdrop=[]
	measuring=false
	spotlight=false
	individual=false
	heard_person=null
	person_no=-1
	f.actor=null
	f.lens=0
	await_contact=false
	relief_watch=false
	current_job=null
	f.track_patient=null
	field_audio.stop()
	car=null
	ride_watch=null
	f.track_unit=null
	motor.volume_db=-65.
	help_page=0
	pop=""
	chosen.clear()
	groups.clear()
	notice=""
	notice_time=0.
	speed=1
	clean=false
	cancel_action()
	s=Match.new()
	ui.s=s
	s.start(mode,count,player,entry_seed)
	paused=true
	accumulator=0.
	f.direct=Vector2.ZERO

func home():
	duel=null
	cast_wait=false
	street=null
	f.street_view=false
	trial=null
	f.test_run=false
	drill=null
	f.ranks.companion=null
	f.rehearsing=false
	menu=true
	common_reset()
	f.reset(s,true)
	for j in 35:f.simulate_fx(.16)
	music.play()
	ui.queue_redraw()

func play():
	save_options()
	music.stop()
	menu=false
	entry_seed=randi_range(1,999999)
	common_reset()
	f.reset(s)
	if s.editing:notify_user("右键摆放，点「攻占」预设目标，空格开始")
	else:
		for u in s.units:
			if u.team==player and u.lane==1 and u.kind==0:
				chosen.append(u)
				break
	if mode==0:f.target_zoom=104.
	ui.queue_redraw()

func clock_string():
	var left=maxi(0,600-int(s.age))
	return "%02d:%02d"%[int(left/60),left%60]

func notify_user(t):
	notice=t
	notice_time=2.7

func footfalls(alpha):
	if not individual or not f.actor or f.zoom>13. or f.actor.wounded>0.:
		heard_person=null
		return
	var member=f.actor
	var step0=floori(member.visible_stride(alpha)/PI)
	var pose=lerpf(member.previous_pose.y,member.motion.y,alpha)
	if heard_person==member:
		if step0!=heard_step and member.walking.x>.46 and member.last_pace>.17:
			if pose>.57:cue(CLOTH,-18.,randf_range(.85,1.08))
			elif f.season.winter:cue(FOOT[posmod(step0,3)],-9.5-.21*f.zoom,randf_range(.67,.75))
			elif f.skies.weights.y>.5:cue(SLOSH,-12.-.31*f.zoom,randf_range(.85,1.17))
			else:cue(FOOT[posmod(step0,3)],-15.-.26*f.zoom+member.walking.y*2.,randf_range(.88,1.09))
		if (last_posture>.4)!=(pose>.4):cue(CLOTH,-14.,.92)
	heard_person=member
	heard_step=step0
	last_posture=pose

func mix_scene(dt):
	var sky=f.skies.weights
	var overhead=smoothstep(12.,112.,f.zoom)
	var nearby=1.-smoothstep(3.,34.,f.aftermath.near_fire)
	var gain=.52 if menu else (.64 if pop!="" else 1.)
	var fire=gain*nearby*(1.-.79*overhead)*(1.-.55*sky.y)
	wind.volume_db=(-10.+4.7*sky.y-2.*sky.z) if f.season.winter else -9.-7.*sky.y-3.5*sky.z
	hearth.volume_db=move_toward(hearth.volume_db,linear_to_db(.002+.61*fire),dt*61.)
	rain_bed.volume_db=linear_to_db(.001+gain*(.61-.23*overhead)*sky.y*(.0 if f.season.winter else 1.))

func tour():
	cancel_action()
	if f.scenic.is_empty():
		visit=-1
		end_watch()
		backdrop=[f.focus,f.target_zoom,f.target_yaw]
	visit+=1
	if visit>=VISITS.size():
		f.scenic=[]
		f.focus=backdrop[0]
		f.target_zoom=backdrop[1]
		f.target_yaw=backdrop[2]
		notify_user("已回到巡览前的位置")
		visit=-1
		return
	var angle=VISITS[visit]
	f.scenic=angle
	f.focus=angle[0]
	f.target_zoom=angle[1]
	f.target_yaw=angle[2]
	notify_user("巡览  ·  "+angle[5]+"     F7 "+("返回" if visit==2 else "下一处")+"     F8 切换天气")

func open_duel(side,replay=false):
	music.stop()
	menu=false
	common_reset()
	if not replay:duel_session=0
	else:duel_session+=1
	s=Match.new()
	s.start(Match.LAB,300,0,1944+duel_session*127)
	ui.s=s
	duel=Duel.new()
	duel.setup(s,side)
	duel.waiting=audio_gesture
	paused=duel.waiting
	f.reset(s)
	duel_view(true,.0)
	ui.queue_redraw()

func duel_view(cut,delta):
	var d=duel
	var v=d.cars[d.side]
	var spin=float(Input.is_key_pressed(KEY_Q))-float(Input.is_key_pressed(KEY_E))
	if not d.broad and spin!=0.:
		d.automatic=false
		d.turn+=delta*1.6*spin
	f.saved_alpha=clampf(accumulator/Match.STEP,0.,1.)
	f.test_run=not d.broad
	f.track_unit=null if d.broad else v
	if d.broad:
		var mid=d.cars[0].visible_at(f.saved_alpha).lerp(d.cars[1].visible_at(f.saved_alpha),.5)
		f.focus=mid
		var width=d.cars[0].body.distance_to(d.cars[1].body)+25.
		f.target_zoom=maxf(52.,width/get_viewport().get_visible_rect().size.aspect())
		f.target_yaw=0.
	else:
		f.focus=v.visible_at(f.saved_alpha)
		f.target_yaw=(.55 if d.side==0 else -.54)+d.turn
		if d.automatic:f.target_yaw+=.225*sin(s.age*.56)
		f.target_zoom=d.distance
	if cut:
		f.zoom=f.target_zoom
		f.yaw=f.target_yaw
		f.focus_height=1.48
	f.set_view(delta)
	f.sync(f.saved_alpha)

func duel_command(key):
	var d=duel
	match key:
		"duel_exit":home();return
		"duel_restart":open_duel(d.side,true);return
		"duel_clean":clean=not clean
		"duel_speed":d.speed=(d.speed+1)%3
		"duel_pause":
			if d.result<0:paused=not paused
		"duel_auto":
			d.automatic=not d.automatic
			d.last_cut=s.tick
			if d.automatic:d.cut(d.side)
		"duel_broad":
			d.broad=not d.broad
			d.automatic=false
		"duel_us","duel_de","duel_swap":
			d.automatic=false
			d.cut(1-d.side if key=="duel_swap" else int(key=="duel_de"))
	duel_view(true,.0)
	ui.queue_redraw()

func update_duel(dt):
	var d=duel
	var cut=false
	if not paused:
		var span=dt*DEMO_SPEED[d.speed]
		accumulator+=span
		while accumulator>=Match.STEP-.0000001 and d.result<0:
			accumulator=maxf(.0,accumulator-Match.STEP)
			d.advance(s)
			render_events()
			s.events.clear()
			if d.automatic and s.tick-d.last_cut>=56 and d.ended_at<0:
				d.cut(1-d.side)
				d.last_cut=s.tick
				cut=true
		f.simulate_fx(span)
		if d.result>=0:
			paused=true
			accumulator=Match.STEP
			clean=false
	duel_view(cut,dt)
	var engine=d.cars[d.side]
	motor.pitch_scale=lerpf(motor.pitch_scale,.56+.88*engine.drive.rpm,1.-exp(-dt*12.))
	var gain=-65. if paused or not engine.active else (-32. if d.broad else -22.)+engine.drive.rpm*9.
	motor.volume_db=move_toward(motor.volume_db,gain,dt*137.)
	ui.queue_redraw()

func open_trial():
	if not menu or pop!="":return
	cancel_action()
	music.stop()
	menu=false
	common_reset()
	s=Match.new()
	s.start(Match.LAB,300,player,194407)
	ui.s=s
	trial=Trial.new()
	restart_trial(0,true)

func restart_trial(kind,automatic=true):
	trial.setup(s,kind,automatic,player)
	car=trial.car
	f.reset(s)
	f.test_run=true
	f.track_unit=car
	paused=false
	accumulator=.0
	f.saved_alpha=.0
	f.target_yaw=trial.bearing
	f.yaw=f.target_yaw
	f.target_zoom=8.27
	f.zoom=f.target_zoom
	f.focus=car.pos
	f.focus_height=1.42
	f.set_view(.0)
	f.sync(.0)
	ui.queue_redraw()

func trial_command(key):
	match key:
		"trial_exit":home()
		"trial_hide":clean=not clean
		"trial_reset":restart_trial(car.kind,false)
		"trial_demo":restart_trial(car.kind,true)
		"trial_pause":paused=not paused
		"trial_view":
			trial.bearing=-PI*.5
			f.target_zoom=9.35
		"trial_load":
			if car.kind==0:
				trial.loaded=not trial.loaded
				restart_trial(0,true)
		_:
			if key.begins_with("trial_kind"):restart_trial(clampi(int(key[-1]),0,5),true)
	ui.queue_redraw()

func show_trial(dt):
	var steer=float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT))-float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
	var gas=float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))-float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))
	var pedal=Input.is_key_pressed(KEY_SPACE)
	if not paused:
		accumulator+=dt
		while accumulator>=Match.STEP:
			accumulator-=Match.STEP
			trial.advance(s,gas,steer,pedal)
		f.simulate_fx(dt)
	f.saved_alpha=clampf(accumulator/Match.STEP,0.,1.)
	trial.bearing+=dt*1.52*(float(Input.is_key_pressed(KEY_Q))-float(Input.is_key_pressed(KEY_E)))
	var facing=lerp_angle(car.old_angle,car.angle,f.saved_alpha)
	f.target_yaw=f.yaw+angle_difference(f.yaw,trial.bearing-facing)
	f.set_view(dt)
	f.sync(f.saved_alpha)
	motor.pitch_scale=lerpf(motor.pitch_scale,.56+.88*car.drive.rpm,1.-exp(-dt*12.))
	var gain=-65. if paused else -21.+car.drive.rpm*12.
	motor.volume_db=move_toward(motor.volume_db,gain,dt*137.)
	ui.queue_redraw()

func open_study(n=0):
	if not menu or pop!="":return
	cancel_action()
	music.stop()
	menu=false
	drill=Study.new()
	drill_speed=0
	paused=audio_gesture
	drill.waiting=paused
	clean=false
	individual=true
	rewind_drill(n,true)

func open_drill():
	if not menu or pop!="":return
	cancel_action()
	music.stop()
	menu=false
	drill=Drill.new()
	drill_speed=0
	paused=false
	clean=false
	individual=true
	rewind_drill(0,true)

func rewind_drill(beat:int,first=false):
	# A fresh sandbox prevents a replay, a jump or the menu preview column
	# from changing a subsequent match. Leave menu settings untouched.
	var angle=.335 if first else f.target_yaw
	var size=3.56 if first else f.target_zoom
	s=Match.new()
	s.start(Match.LAB,300,0,194407)
	ui.s=s
	if drill is Study:
		drill.setup(s,beat)
		drill.advance(s)
		angle=Study.ANGLE[beat]
		size=3.63 if beat==8 else 3.01
		field_audio.stop()
	else:
		drill.setup(s)
		for i in Drill.BEATS[beat]+1:drill.advance(s)
	s.events.clear()
	drill_frame=0.
	heard_person=null
	heard_step=-1
	selected_for_drill()
	f.reset(s)
	f.rehearsing=true
	if drill is Study:f.ranks.companion=drill.friend
	f.actor=drill.actor
	f.track_unit=drill.group
	f.saved_alpha=0.
	f.focus=f.actor.visible_at(.0)
	f.yaw=angle
	f.target_yaw=angle
	f.zoom=size
	f.target_zoom=size
	f.focus_height=1.02
	f.set_view(.4)
	f.sync(.0)
	ui.queue_redraw()

func selected_for_drill():
	chosen=[drill.group]
	person_no=0 if drill is Study else 7

func drill_progress():
	return clampf((s.tick-1.+drill_frame)/drill_duration(),.0,1.)

func drill_duration():
	return drill.SPAN[drill.section] if drill is Study else Drill.LENGTH

func show_drill(dt:float,advance:float):
	if advance>0.:
		drill_frame+=advance/Match.STEP
		while drill_frame>=1.-.0000001:
			if s.tick>=drill_duration():
				rewind_drill((drill.section+1)%drill.PARTS.size() if drill is Study else 0)
				return
			drill_frame=maxf(.0,drill_frame-1.)
			drill.advance(s)
			if drill is Study:render_events()
			s.events.clear()
		f.simulate_fx(advance)
	f.saved_alpha=drill_frame
	f.target_yaw+=dt*1.52*(float(Input.is_key_pressed(KEY_Q))-float(Input.is_key_pressed(KEY_E)))
	f.set_view(dt)
	f.sync(drill_frame)
	if advance>0.:footfalls(drill_frame)
	ui.queue_redraw()

func drill_command(key:String):
	match key:
		"drill_exit":home()
		"drill_again":rewind_drill(drill.section)
		"drill_play":paused=not paused
		"drill_slow":drill_speed=(drill_speed+1)%DEMO_SPEED.size()
		"drill_step":
			paused=true
			show_drill(.0,1./30.)
		"drill_left":f.target_yaw-=.49
		"drill_right":f.target_yaw+=.49
		"drill_view":
			f.target_yaw=f.yaw+angle_difference(f.yaw,.335)
			f.target_zoom=(3.63 if drill.section==8 else 3.01) if drill is Study else 3.56
		"drill_hide":clean=not clean
		_:
			if key.begins_with("drill_cut"):
				rewind_drill(clampi(int(key[-1]),0,drill.PARTS.size()-1))
	ui.queue_redraw()

func _process(delta):
	delta=minf(delta,.25)
	mix_scene(delta)
	field_audio.pause(paused or pop!="")
	if duel:
		update_duel(delta)
		return
	if street:
		show_street(delta)
		return
	if trial:
		show_trial(delta)
		return
	if drill:
		show_drill(delta,.0 if paused else delta*DEMO_SPEED[drill_speed])
		return
	if menu:
		f.set_view(delta)
		f.simulate_fx(delta)
		ui.queue_redraw()
		return
	notice_time-=delta
	thud_time-=delta
	var panning=Vector2.ZERO
	if pop=="" and s.winner<0:
		panning=Vector2(float(Input.is_key_pressed(KEY_D))-float(Input.is_key_pressed(KEY_A)),float(Input.is_key_pressed(KEY_S))-float(Input.is_key_pressed(KEY_W)))
		f.target_yaw+=delta*1.52*(float(Input.is_key_pressed(KEY_Q))-float(Input.is_key_pressed(KEY_E)))
	if panning!=Vector2.ZERO:end_watch(false)
	f.direct=panning.normalized()
	if measuring and (car and car.kind<2 or not car and (chosen.size()!=1 or chosen[0].kind==2)):measuring=false
	if f.track_unit and f.track_unit is Match.Unit and (f.track_unit.alive<=0 or not s.units.has(f.track_unit)):end_watch(spotlight or individual)
	if individual and f.track_unit is Match.Unit:
		if not f.actor or f.actor.lost or person_no<s.fleet.boarded_count(f.track_unit):
			find_person(1)
	var animating=not paused and pop=="" and s.winner<0 and not s.editing
	if not animating:f.set_view(delta)
	if animating:
		var dt=delta*SPEEDS[speed]
		accumulator+=dt
		while accumulator>=Match.STEP and s.winner<0:
			accumulator-=Match.STEP
			s.step()
		if await_contact:seek_contact()
		if relief_watch:seek_rescue()
		render_events()
		if car and not car.active:
			notify_user(car.display()+" 已退出战斗")
			cancel_action()
			clear_car()
		s.events.clear()
		f.simulate_fx(dt)
		if chosen.size()==1 and chosen[0].aboard:
			ride_watch=chosen[0]
			car=s.fleet.car(s.side,0)
			if f.track_unit==ride_watch:
				f.track_unit=car
				f.actor=null
				if individual:f.target_zoom=15.
		chosen=chosen.filter(func(u):return u.alive>0 and not u.aboard)
		if ride_watch and not ride_watch.aboard:
			if car and ride_watch.alive>0:
				if f.track_unit==car:
					f.track_unit=ride_watch
					if individual:find_person(0)
				car=null
				chosen=[ride_watch]
			ride_watch=null
		if (calling and chosen.size()!=1) or (targeting and chosen.is_empty()):cancel_action()
		if measuring and car==null and chosen.size()!=1:measuring=false
		if s.winner>=0:
			clean=false
			paused=true
			cancel_action()
			cue(ORDER,-2.,.68)
		f.saved_alpha=clampf(accumulator/Match.STEP,0.,1.)
		f.set_view(delta)
		f.sync(f.saved_alpha)
		footfalls(f.saved_alpha)
	var motor_level=-65.
	if not paused and pop=="" and s.winner<0 and f.fleet_view.speed_sound>.15:
		var separation=f.fleet_view.motor_pos.distance_to(f.focus)
		motor_level=-12.-minf(52.,separation*.77+f.zoom*.072)
		motor.pitch_scale=lerpf(motor.pitch_scale,.6+.79*f.fleet_view.revs,1.-exp(-delta*9.))
	motor.volume_db=move_toward(motor.volume_db,motor_level,delta*89.)
	ui.queue_redraw()

func team_group():
	return s.units.filter(func(u):return u.team==s.side and u.alive>0 and not u.aboard)

func launch_lab():
	if s.troops[0]==0 or s.troops[1]==0:
		notify_user("每方至少需要一个班组")
		return
	s.editing=false
	paused=false
	cancel_action()
	s.command(s.units.filter(func(u):return not u.mission),"auto")
	notify_user("推演已开始，班组自主执行目标")
	f.target_zoom=minf(f.target_zoom,108.)
	f.focus=Vector2.ZERO

func end_watch(restore_zoom=true):
	if not restore_zoom and f.lens:
		f.target_zoom=maxf(f.target_zoom,4.65)
	if (individual or spotlight or current_job!=null) and restore_zoom:
		f.target_zoom=old_zoom
		f.target_yaw=old_yaw
	spotlight=false
	individual=false
	heard_person=null
	person_no=-1
	f.actor=null
	f.lens=0
	await_contact=false
	f.track_unit=null
	relief_watch=false
	current_job=null
	f.track_patient=null

func watch_rescue():
	if relief_watch:
		end_watch()
		return
	if s.editing:
		notify_user("请先按空格开始推演")
		return
	cancel_action()
	clear_car()
	old_zoom=f.target_zoom
	old_yaw=f.target_yaw
	relief_watch=true
	notice_time=0.
	seek_rescue()

func seek_rescue():
	# Continue observing after a handoff, even if a carrier had to stop.
	var active=current_job!=null and s.relief.jobs.has(current_job)
	if active:last_scene_tick=s.tick
	if current_job!=null:
		if not active and s.tick-last_scene_tick<14:return
		if active and (current_job.bed or current_job.transferred or current_job.lowering_alone):return
	var candidate=null
	var score=-1
	for j in s.relief.jobs:
		if j.squad.team!=s.side or j.lowering_alone:continue
		if j.bed and j.phase>=3:continue
		if not j.bed and (active or j.transferred or j.phase!=4):continue
		var rank=5+j.phase if j.bed else (2 if j.squad.kind==2 else 1)
		if rank>score:
			candidate=j
			score=rank
	if candidate==null:
		if not active and current_job!=null:
			f.track_patient=null
			current_job=null
			f.target_zoom=old_zoom
			f.target_yaw=old_yaw
		return
	current_job=candidate
	last_scene_tick=s.tick
	f.track_patient=candidate.patient
	f.focus=candidate.patient.at
	f.target_zoom=8.6
	var side_angle=-candidate.axis.angle()+.35
	if absf(angle_difference(f.yaw,side_angle))>PI*.5:side_angle+=PI
	f.target_yaw=f.yaw+angle_difference(f.yaw,side_angle)
	notice_time=0.

func seek_contact():
	var top=-INF
	var focus_group=null
	var pinned=chosen.any(func(unit):return unit.mission!=null and unit.alive>0)
	for u in team_group():
		if pinned and (not chosen.has(u) or not u.mission):continue
		if u.waiting or u.aiming==0:continue
		var rank=u.aiming*2.-u.pos.distance_to(f.focus)*.058
		if chosen.has(u):rank+=9.
		if u.kind==0:rank+=1.
		if rank>top:
			top=rank
			focus_group=u
	if focus_group==null:return
	cancel_action()
	clear_car()
	chosen=[focus_group]
	f.track_unit=focus_group
	f.focus=focus_group.pos
	old_zoom=f.target_zoom
	old_yaw=f.target_yaw
	f.target_zoom=10.4
	f.target_yaw=f.yaw+angle_difference(f.yaw,.32-focus_group.look)
	spotlight=true
	await_contact=false
	notice_time=0.

func watch_contact():
	if spotlight or await_contact:
		end_watch()
		return
	if s.editing:
		notify_user("请先按空格开始推演")
		return
	cancel_action()
	end_watch()
	measuring=false
	await_contact=true
	seek_contact()
	if await_contact:notify_user("接敌后将自动切到步兵特写"+("，按空格开始" if paused else ""))

func switch_range():
	if measuring:
		measuring=false
		return
	if car and car.kind<2:
		notify_user("支援车辆不参与交火")
		return
	if not car:
		if chosen.size()!=1:
			notify_user("请选择一个班组或一辆战斗车")
			return
		if chosen[0].kind==2:
			notify_user("救护组负责救助伤员，不参与交火")
			return
	end_watch()
	cancel_action()
	measuring=true
	f.focus=car.body if car else chosen[0].pos
	f.target_zoom=maxf(f.target_zoom,108.)
	notice_time=0.

func clear_car():
	measuring=false
	car=null
	ride_watch=null
	end_watch()

func select_car(k,center=true):
	var candidate=s.fleet.car(s.side,k)
	if not candidate.active:
		if s.editing:
			s.fleet.armor.activate(s,candidate,candidate.base)
			f.sync(1.)
			notify_user("已添加"+candidate.display()+"，右键重新摆放")
		elif mode==Match.BASE:
			var reason=s.fleet.armor.replace_car(s,candidate)
			notify_user("新车已派出，18 秒后到达" if reason.is_empty() else reason)
			return
		else:
			notify_user("该车已退出本局")
			return
	cancel_action()
	clear_car()
	chosen.clear()
	car=s.fleet.car(s.side,k)
	if center:
		f.focus=car.body
		f.target_zoom=minf(f.target_zoom,54. if k>=2 else 73.)
	ui.queue_redraw()

func find_person(direction):
	if not individual or not (f.track_unit is Match.Unit):return
	var squad=f.track_unit
	var start=person_no if direction!=0 else (7 if squad.team==0 else 2)
	for step0 in squad.people.size():
		var i=posmod(start+step0 if direction==0 else start+direction*(step0+1),squad.people.size())
		var m=squad.people[i]
		if i<s.fleet.boarded_count(squad) or m.wounded>0 or m.lost:continue
		f.actor=m
		person_no=i
		f.focus=m.visible_at(f.saved_alpha)
		if direction==0 or f.lens:f.use_lens(f.lens)
		return
	f.actor=null
	if not squad.waiting:end_watch()

func cycle_lens():
	if not individual:
		if chosen.is_empty() or car:
			notify_user("选中一个班组后按回车查看人物")
			return
		end_watch()
		track()
	if f.actor:
		f.use_lens((f.lens+1)%3)
		notice_time=0.
	elif ride_watch:notify_user("下车后可以切换镜头")

func track():
	var item=car if car else (chosen[0] if not chosen.is_empty() else null)
	if individual or (f.track_unit!=null and not spotlight):
		end_watch()
		notify_user("自由镜头")
	elif item:
		end_watch()
		measuring=false
		cancel_action()
		f.track_unit=item
		f.focus=item.pos
		if not car:
			individual=true
			old_zoom=f.target_zoom
			old_yaw=f.target_yaw
			notice_time=0.
			find_person(0)
		else:
			f.target_zoom=minf(f.target_zoom,14.4)
			notify_user("镜头跟随中，按 X 或移动镜头退出")
	elif relief_watch or await_contact:end_watch()
	else:notify_user("请先选择班组或车辆")

func move_vehicle(key,p=Vector2.ZERO):
	if not car:return
	var rider=ride_watch
	var msg=s.fleet.order(s,car,key,p)
	cancel_action()
	if key=="auto":msg="车辆已交由电脑调度"
	if rider and not rider.aboard:
		if f.track_unit==car:
			f.track_unit=rider
			if individual:find_person(0)
		chosen=[rider]
		ride_watch=null
		car=null
	f.sync(1.)
	notify_user(msg)

func join_squad(point):
	if not car or car.kind<2:return
	var target=null
	for item in ui.badges:
		if item[0].has_point(point) and item[1].team==s.side:
			target=item[1]
			break
	if not target:
		var dist=38.*38.
		for u in team_group():
			var d=f.project(u.pos,1.).distance_squared_to(point)
			if d<dist:
				target=u
				dist=d
	if target and s.fleet.armor.assign(car,target):
		notify_user(car.display()+" 将随第 %02d 班行动"%(target.id+1))
		cue(ORDER)
		cancel_action()
	else:notify_user("请点选己方在场班组的标记")

func choose_unit(u,add):
	if add and chosen.has(u):chosen.erase(u)
	elif not chosen.has(u):chosen.append(u)

func pick(a,b,add):
	cancel_action()
	clear_car()
	if not add:chosen.clear()
	var small=a.distance_to(b)<6
	var rect=Rect2(a,b-a).abs()
	if small:
		for item in ui.vehicle_badges:
			if item[0].has_point(b) and item[1].team==s.side:
				select_car(item[1].kind,false)
				cue(CLICK,-7.)
				return
		for j in range(ui.badges.size()-1,-1,-1):
			var item=ui.badges[j]
			if item[0].has_point(b) and item[1].team==s.side and item[1].alive>0:
				choose_unit(item[1],add)
				cue(CLICK,-7.)
				return
		for k in 6:
			var v=s.fleet.car(s.side,k)
			if not v.active:continue
			if f.project(v.body,1.34).distance_to(b)<clampf(1620./f.zoom,10.,54.):
				select_car(k,false)
				cue(CLICK,-7.)
				return
		var candidate
		var best=38.*38.
		for u in team_group():
			for m in u.people:
				if m.lost:continue
				var dist=f.project(m.at,1.).distance_squared_to(b)
				if dist<best:
					best=dist
					candidate=u
		if candidate:choose_unit(candidate,add)
	else:
		for u in team_group():
			var found=rect.has_point(f.project(u.pos,1.))
			if not found:
				for m in u.people:
					if not m.lost and rect.has_point(f.project(m.at,1.)):
						found=true
						break
			if found and not chosen.has(u):chosen.append(u)
	if not chosen.is_empty():cue(CLICK,-7.)

func assign_area(point:Vector2):
	if chosen.is_empty():
		notify_user("先选择己方步兵班或工兵班")
		return
	if not point.is_finite() or absf(point.x)>Match.HALF.x or absf(point.y)>Match.HALF.y:
		notify_user("请在地图内指定目标")
		return
	var n=s.set_objective(chosen,point)
	if n<=0:
		notify_user("请选择在场的步兵班或工兵班，救护组保留原任务")
		return
	var post=Match.AreaOrder.at_post(s,point)
	var name=Match.KEYS[post]+" "+Match.LOCATIONS[post] if post>=0 else "指定区域"
	var msg="%d 个班组  ·  自主攻占%s"%[n,name]
	if n<chosen.size():msg+="  ·  其他单位保留原任务"
	notify_user(msg)
	cancel_action()
	cue(ORDER)
	ui.queue_redraw()

# The world label is raised in screen space, so it must resolve to the
# real post center even when the camera is oblique.
func objective_point(p:Vector2,loc:Vector2,id:String) -> Vector2:
	if id.begins_with("post"):return Match.POSTS[int(id[-1])]
	if id=="map":
		for i in 3:
			if p.distance_to(ui.radar_point(Match.POSTS[i]))<12.:return Match.POSTS[i]
	elif id=="":
		for item in ui.post_labels:
			if item[0].has_point(p):return Match.POSTS[item[1]]
		for item in ui.badges:
			if item[1].team!=s.side and item[0].has_point(p):return item[1].pos
	return loc

func deploy(p):
	if car==null and chosen.is_empty():
		notify_user("请先点选班组，或按 F 全选")
		return
	if abs(p.x)>144 or abs(p.y)>108:
		notify_user("目的地在地图外，请在战场范围内下令")
		return
	if car!=null:
		move_vehicle("move",p)
		cue(ORDER)
		return
	if calling:
		var error=s.fleet.book(s,chosen[0],p)
		if not error.is_empty():
			notify_user(error)
			return
		notify_user("运输车已派出，按 X 跟随所选班组")
		cue(ORDER)
		cancel_action()
		return
	var shifted=not s.valid(p)
	s.move(chosen,p)
	f.sync(1.)
	cue(ORDER)
	if shifted:notify_user("目标被占用，已调整至附近空地")
	else:notify_user("重新部署 %d 个班组"%chosen.size() if s.editing else "移动命令已下达  ·  %d 个班组"%chosen.size())
	cancel_action()

func roster_unit():
	if not menu and not car and chosen.size()==1:
		var u=chosen[0]
		if s.units.has(u) and not u.aboard:return u
	return null

func watch_member(number):
	var u=roster_unit()
	if not u or number<0 or number>=u.people.size():return
	var m=u.people[number]
	if m.lost or m.wounded>0. or number<s.fleet.boarded_count(u):return
	pop=""
	end_watch()
	track()
	if not individual:return
	person_no=number
	f.actor=m
	f.focus=m.visible_at(f.saved_alpha)
	f.use_lens(0)
	notice_time=0.
	ui.queue_redraw()

func handle(key):
	if key in ["guard","","map"]:return
	if key=="pixel_view":
		f.set_pixel_view(not f.pixel_view)
		save_options()
		ui.queue_redraw()
		return
	if key=="duel" and menu and pop=="":
		open_duel(player)
		return
	if duel and key not in ["sound","season","weather","quality"]:
		duel_command(key)
		return
	if key=="motion_view" and menu and pop=="":
		var next_run=street_run
		street_run=0
		open_street()
		street_run=maxi(next_run,street_run)
		start_motion_view()
		return
	if key in ["street","crossing"] and menu and pop=="":
		open_street(key=="crossing")
		return
	if street and key not in ["sound","season","weather","quality"]:
		street_command(key)
		return
	if key=="extra_support" and pop=="roster" and s.tick==0 and not menu:
		var u=roster_unit()
		if u and u.kind==0 and u.team==Roster.US:
			Roster.assign_support(u,u.people[8].kit!=Roster.US_SUPPORT)
			f.sync(f.saved_alpha)
			ui.queue_redraw()
		return
	if key=="roster" and not drill and not trial and s.winner<0 and pop in ["","roster"]:
		cancel_action()
		pop="" if pop=="roster" else "roster"
		ui.queue_redraw()
		return
	if pop=="roster" and key.begins_with("watch_member"):
		watch_member(int(key.trim_prefix("watch_member")))
		return
	if key=="trial":
		open_trial()
		return
	if trial and key not in ["sound","season","weather","quality"]:
		trial_command(key)
		return
	if key=="study" and menu and pop=="":
		open_study()
		return
	if key=="rehearse":
		open_drill()
		return
	if drill and key not in ["sound","season","weather","quality"]:
		drill_command(key)
		return
	cue(CLICK,-6.,randf_range(.92,1.08))
	if key=="sound":
		sound=not sound
		AudioServer.set_bus_mute(0,not sound)
		if sound:cue(ORDER)
		save_options()
	elif key=="season":
		f.set_season(not f.season.winter)
		save_options()
		if not menu:notify_user(("冬季" if f.season.winter else "夏季")+"  ·  "+f.skies.title()+"    F6 换季")
	elif key=="weather":
		f.set_weather(f.skies.pick+1)
		save_options()
		if not menu:notify_user("天气  ·  "+f.skies.title()+"    F8 切换")
	elif key=="quality":
		f.quality(not f.lite)
		notify_user("轻量画质" if f.lite else "标准画质")
		save_options()
	elif key=="helpnext":
		help_page=(help_page+1)%6
	elif key=="help":
		cancel_action()
		help_page=0
		pop="help" if pop!="help" else ""
	elif key=="close":pop=""
	elif key=="menu":
		cancel_action()
		pop="menu"
	elif key=="launch" or key=="again":play()
	elif key=="home":home()
	elif key.begins_with("mode"):mode=int(key[-1])
	elif key.begins_with("size"):count=300+int(key[-1])*100
	elif key.begins_with("team"):player=int(key[-1])
	elif menu or pop!="" or s.winner>=0:return
	elif key=="tour":tour()
	elif key=="runlab":launch_lab()
	elif key=="track":track()
	elif key=="lens":cycle_lens()
	elif key=="range":switch_range()
	elif key=="closeup":watch_contact()
	elif key=="rescue":watch_rescue()
	elif key.begins_with("armor"):
		select_car(int(key[-1]))
	elif key=="lineup" and not s.editing:
		if chosen.is_empty():notify_user("选中班组后按 N 调整队形")
		else:
			var form=(chosen[0].formation+1)%3
			for member in chosen:member.formation=form
			notify_user("已切换为"+FORMATIONS[form]+"队形")
	elif key=="next_person" and individual:find_person(1)
	elif key=="prev_person" and individual:find_person(-1)
	elif key in ["stance","escort"] and not car and not s.editing:
		if chosen.is_empty():notify_user("先选择班组，再按 Y 切换姿态")
		else:
			var stance=(chosen[0].stance+1)%4
			for member in chosen:member.stance=stance
			var suffix="  ·  空格继续后生效" if paused else ""
			notify_user("班组姿态  ·  "+Match.Pose.STYLES[stance]+suffix)
	elif key=="escort" and car and car.kind>=2 and not s.editing:
		if linking:cancel_action()
		elif car.escort:move_vehicle("hold")
		else:
			cancel_action()
			linking=true
			end_watch()
			f.target_zoom=maxf(f.target_zoom,71.)
			notice_time=0.
	elif key=="drop" and s.editing and car and car.kind>=2:
		s.fleet.armor.take_out(s,car,true)
		clear_car()
		cancel_action()
		f.sync(1.)
		notify_user("已移除，点击左侧车辆栏可重新加入")
	elif key=="lorry" or key=="medcar":
		select_car(0 if key=="lorry" else 1)
	elif key=="ride" and not s.editing:
		if calling:
			cancel_action()
			return
		if chosen.size()!=1:
			notify_user("请先选中一个需要接送的班组")
			return
		if chosen[0].waiting:
			var bus=s.fleet.car(s.side,0)
			s.fleet.order(s,bus,"hold")
			s.fleet.order(s,bus,"auto")
			notify_user("已取消接送，运输车恢复调度")
			return
		var msg=s.fleet.prepare(s,s.side)
		if chosen[0].hurt>0:msg="班组有伤员，救护完成后再派车"
		if msg!="":
			notify_user(msg)
			return
		cancel_action()
		calling=true
		notify_user("点击下车位置，可直接点击小地图，Esc 取消")
	elif key=="rider" and car:
		if car.unit and not car.loaded():
			chosen=[car.unit]
			f.focus=car.unit.pos
			clear_car()
		elif car.loaded():move_vehicle("hold")
		else:notify_user("选中一个班组，按 J 指定下车位置")
	elif car and key in ["hold","auto","back","dig"] and not s.editing:
		if key!="dig":move_vehicle(key)
	elif key=="pause":
		if s.editing:launch_lab()
		else:paused=not paused
	elif key=="speed":speed=(speed+1)%3
	elif key=="switch" and mode==2:
		cancel_action()
		clear_car()
		chosen.clear()
		s.side=1-s.side
		notify_user("当前指挥   ·   "+HUD.NAMES[s.side])
	elif key=="watch" and mode==2:
		s.command(s.units,"auto")
		for v in s.fleet.cars:
			if v.unit:v.was_auto=true
			s.fleet.order(s,v,"auto")
		notify_user("双方已托管，右键下令可随时接管")
	elif key=="selectall":
		cancel_action()
		clear_car()
		chosen=team_group()
	elif key=="nearest":
		end_watch()
		if car:f.focus=car.body
		elif chosen.is_empty():f.focus=Match.HOMES[s.side]
		else:
			f.focus=Vector2.ZERO
			for u in chosen:f.focus+=u.pos
			f.focus/=chosen.size()
	elif key=="objective" and not car:
		if targeting:
			cancel_action()
		elif not chosen.any(func(u):return u.kind!=Roster.AID and u.alive>0):
			notify_user("先选择己方步兵班或工兵班")
		else:
			cancel_action()
			targeting=true
			notify_user("点击据点、地图或小地图指定目标，Esc 取消")
	elif key.begins_with("post"):
		if targeting:
			assign_area(Match.POSTS[int(key[-1])])
			return
		end_watch()
		f.focus=Match.POSTS[int(key[-1])]
	elif key=="drop" and s.editing:
		cancel_action()
		if chosen.is_empty():notify_user("请选择要移除的班组")
		elif chosen.size()==team_group().size():notify_user("请至少保留一个班组")
		else:
			f.track_unit=null
			for u in chosen:s.units.erase(u)
			chosen.clear()
			s.refresh_numbers()
			f.sync(1.)
	elif key.begins_with("fill") and s.editing or key.begins_with("hire") and mode==0:
		var error=s.recruit(s.side,int(key[-1]))
		if error!="":notify_user(error)
		elif s.editing:
			clear_car()
			chosen=[s.units[-1]]
			moving=true
			f.sync(1.)
			notify_user("已添加班组，左键点击地图部署")
		else:notify_user("已加入增援队列")
	elif key.begins_with("build") and mode==0:
		cancel_action()
		var kind=int(key[-1])
		if s.existing(s.side,kind,false):notify_user("本局已建设该设施")
		elif s.supplies[s.side]<Match.COST[kind]:notify_user("物资不足")
		else:
			build_kind=kind
			end_watch()
			f.focus=Match.HOMES[s.side]*.88
			notify_user("在营地范围内左键选址，右键取消")
	elif key=="move":
		if chosen.is_empty() and car==null:notify_user("请先选中班组")
		else:
			cancel_action()
			moving=true
			notify_user("请左键点击地图指定位置")
	elif key=="boost" and mode==1:
		var msg=s.boost(chosen)
		notify_user("已整备，12 秒内加速救护" if msg=="" else msg)
	elif key in ["hold","dig","auto","back"] and not s.editing:
		cancel_action()
		if chosen.is_empty():notify_user("请先选中班组")
		else:
			s.command(chosen,key)
			notify_user({"hold":"原地驻守","dig":"已下令在当前位置构筑战壕","auto":"已解除指定目标，电脑自动分配据点","back":"撤回营地"}[key])
	ui.queue_redraw()

func keyboard(event):
	var code=event.keycode
	if code==KEY_F10:
		handle("pixel_view")
		return
	if code==KEY_J and menu and pop=="":
		handle("duel")
		return
	if duel:
		var action={KEY_ESCAPE:"duel_exit",KEY_1:"duel_us",KEY_2:"duel_de",KEY_TAB:"duel_swap",KEY_SPACE:"duel_pause",KEY_B:"duel_broad",KEY_R:"duel_restart",KEY_T:"duel_speed",KEY_ENTER:"duel_auto",KEY_KP_ENTER:"duel_auto",KEY_F6:"season",KEY_F8:"weather",KEY_V:"sound",KEY_F9:"duel_clean"}
		if action.has(code):handle(action[code])
		return
	if code in [KEY_9,KEY_KP_9] and menu and pop=="":
		handle("motion_view")
		return
	if code==KEY_F and menu and pop=="":
		handle("crossing")
		return
	if code==KEY_B and menu and pop=="":
		handle("street")
		return
	if street:
		var action={KEY_ESCAPE:"street_back",KEY_F9:"street_hide",KEY_SPACE:"street_pause",KEY_B:"street_wide",KEY_TAB:"street_switch",KEY_0:"street_list",KEY_KP_0:"street_list",KEY_R:"street_restart",KEY_F4:"street_companions",KEY_T:"street_slow",KEY_PERIOD:"street_step",KEY_F6:"season",KEY_F8:"weather",KEY_V:"sound",KEY_ENTER:"street_auto",KEY_KP_ENTER:"street_auto",KEY_BRACKETLEFT:"street_left",KEY_BRACKETRIGHT:"street_right"}
		if action.has(code):handle(action[code])
		if code>=KEY_1 and code<=KEY_8:handle("street_kit"+str(code-KEY_1))
		return
	if code==KEY_C and menu and pop=="":
		handle("trial")
		return
	if trial:
		var action={KEY_C:"trial_exit",KEY_ESCAPE:"trial_hide" if clean else "trial_exit",KEY_R:"trial_reset",KEY_ENTER:"trial_demo",KEY_KP_ENTER:"trial_demo",KEY_B:"trial_load",KEY_T:"trial_pause",KEY_F9:"trial_hide",KEY_HOME:"trial_view",KEY_F6:"season",KEY_F8:"weather",KEY_V:"sound"}
		if action.has(code):handle(action[code])
		if code>=KEY_1 and code<=KEY_6:handle("trial_kind"+str(code-KEY_1))
		return
	if code==KEY_Y and menu and pop=="":
		handle("study")
		return
	if code==KEY_X and menu and pop=="":
		handle("rehearse")
		return
	if drill:
		var action={KEY_X:"drill_exit",KEY_ESCAPE:"drill_hide" if clean else "drill_exit",KEY_SPACE:"drill_play",KEY_T:"drill_slow",KEY_F9:"drill_hide",KEY_PERIOD:"drill_step",KEY_HOME:"drill_view",KEY_F6:"season",KEY_F8:"weather",KEY_V:"sound"}
		if action.has(code):
			handle(action[code])
			return
		if drill is Study and code==KEY_R:handle("drill_again")
		if code>=KEY_1 and code<KEY_1+drill.PARTS.size():handle("drill_cut"+str(code-KEY_1))
		return
	if code in [KEY_0,KEY_KP_0] and pop in ["","roster"]:
		handle("roster")
		return
	if code==KEY_ESCAPE:
		if pop!="":pop=""
		elif s.winner>=0:home()
		elif clean:clean=false
		elif linking or calling or moving or targeting or build_kind>=0 or drag:cancel_action()
		elif measuring:measuring=false
		elif f.track_unit or await_contact or relief_watch:end_watch()
		elif not menu:handle("menu")
		return
	if code==KEY_F1 and s.winner<0:handle("help")
	if code==KEY_F6:handle("season")
	if code==KEY_F8:handle("weather")
	if code==KEY_V:handle("sound")
	if code==KEY_F11 and not OS.has_feature("web"):
		var full=DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	if menu or pop!="" or s.winner>=0:return
	if code==KEY_F9:clean=not clean
	var keys={KEY_F7:"tour",KEY_ENTER:"lens",KEY_KP_ENTER:"lens",KEY_F2:"range",KEY_F3:"closeup",KEY_F4:"rescue",KEY_BRACKETLEFT:"prev_person",KEY_BRACKETRIGHT:"next_person",KEY_U:"armor2",KEY_I:"armor3",KEY_O:"armor4",KEY_P:"armor5",KEY_Y:"escort",KEY_N:"lineup",KEY_X:"track",KEY_J:"ride",KEY_K:"lorry",KEY_L:"medcar",KEY_F:"selectall",KEY_SPACE:"pause",KEY_TAB:"switch",KEY_T:"speed",KEY_M:"move",KEY_G:"dig",KEY_H:"hold",KEY_R:"back",KEY_Z:"auto",KEY_C:"nearest",KEY_B:"boost",KEY_DELETE:"drop"}
	if keys.has(code):handle(keys[code])
	if code>=KEY_1 and code<=KEY_9:
		var k=int(code-KEY_0)+10*s.side
		if event.ctrl_pressed:
			if car:return
			groups[k]=chosen.duplicate()
			notify_user("编组 %d 已保存"%int(code-KEY_0))
		elif groups.has(k):
			clear_car()
			cancel_action()
			chosen=groups[k].filter(func(u):return u.alive>0 and not u.aboard and s.units.has(u))
			if not chosen.is_empty():handle("nearest")

func _input(e):
	if s==null:return
	if drill is Study and drill.waiting:
		var start_key=e.keycode if e is InputEventKey and e.pressed and not e.echo else KEY_NONE
		var begin_click=e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT
		if start_key==KEY_ESCAPE:
			home()
			return
		if begin_click or (e is InputEventScreenTouch and e.pressed) or start_key in [KEY_ENTER,KEY_SPACE,KEY_KP_ENTER] or (start_key>=KEY_1 and start_key<=KEY_9):
			audio_gesture=false
			drill.waiting=false
			paused=false
			if start_key>=KEY_1 and start_key<=KEY_9:keyboard(e)
			if e is InputEventScreenTouch:get_viewport().set_input_as_handled()
			ui.queue_redraw()
		return
	if duel and duel.waiting:
		var key0=e.keycode if e is InputEventKey and e.pressed and not e.echo else KEY_NONE
		var touch0=e is InputEventScreenTouch and e.pressed
		var click=e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT
		if key0==KEY_ESCAPE:
			home()
			return
		if click or touch0 or key0 in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE,KEY_V,KEY_1,KEY_2]:
			audio_gesture=false
			duel.waiting=false
			paused=false
			if key0 in [KEY_V,KEY_1,KEY_2]:keyboard(e)
			if touch0:get_viewport().set_input_as_handled()
			ui.queue_redraw()
		return
	if cast_wait:
		var key=e.keycode if e is InputEventKey and e.pressed and not e.echo else KEY_NONE
		var touch=e is InputEventScreenTouch and e.pressed
		var pick=e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT
		if key==KEY_ESCAPE:
			home()
			return
		if touch or pick or key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE,KEY_V,KEY_7,KEY_8]:
			audio_gesture=false
			cast_wait=false
			paused=false
			if key==KEY_V:handle("sound")
			if key in [KEY_7,KEY_8]:keyboard(e)
			if touch:get_viewport().set_input_as_handled()
			ui.queue_redraw()
		return
	if audio_gesture and (e is InputEventKey or e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed:audio_gesture=false
	if e is InputEventKey and e.pressed and not e.echo:
		keyboard(e)
		return
	if duel:
		if e is InputEventMouseButton and e.pressed:
			if e.button_index==MOUSE_BUTTON_LEFT:handle(ui.where(e.position))
			if not duel.broad and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				duel.distance=clampf(duel.distance*(.89 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.122),4.6,22.)
				duel.automatic=false
		return
	if street:
		if e is InputEventMouseButton and e.pressed:
			var id=ui.where(e.position)
			if e.button_index==MOUSE_BUTTON_LEFT:
				if id!="":handle(id)
				elif street.wide:street_pick(e.position)
			if pop=="" and street.victor<0:
				if e.button_index==MOUSE_BUTTON_RIGHT and id=="" and street.wide:
					if street.steer(s,f.ground(e.position)):cue(ORDER)
				if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and not street.wide:
					street.auto_view=false
					street.close_scale=clampf(street.close_scale*(.88 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.14),1.69,7.6)
		return
	if trial:
		if e is InputEventMouseButton and e.pressed:
			if e.button_index==MOUSE_BUTTON_LEFT:handle(ui.where(e.position))
			if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				f.target_zoom=clampf(f.target_zoom*(.89 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.12),4.4,39.)
		return
	if drill:
		if e is InputEventMouseButton and e.pressed:
			if e.button_index==MOUSE_BUTTON_LEFT:handle(ui.where(e.position))
			if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				f.target_zoom=clampf(f.target_zoom*(.89 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.12),1.68,9.4)
		return
	if e is InputEventMouseMotion:
		if on_map:f.focus=ui.radar_world(e.position)
		if pan:
			f.focus-=f.ground(e.position)-f.ground(e.position-e.relative)
		return
	if not e is InputEventMouseButton:return
	var p=e.position
	var id=ui.where(p)
	if not e.pressed:
		if e.button_index==MOUSE_BUTTON_MIDDLE:pan=false
		if e.button_index==MOUSE_BUTTON_LEFT:
			on_map=false
			if drag:
				drag=false
				pick(origin,p,e.shift_pressed)
		return
	if e.button_index==MOUSE_BUTTON_LEFT and id not in ["","map"]:
		handle(id)
		return
	if menu or pop!="" or s.winner>=0:return
	var over_map=id=="map"
	var loc=ui.radar_world(p) if over_map else f.ground(p)
	match e.button_index:
		MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN:
			var change=.86 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.16
			var newval=clampf(f.target_zoom*change,.576 if f.actor and f.lens else 3.15,3.4 if f.actor and f.lens else 225.)
			if f.track_unit==null and not f.track_patient and id=="" and newval<f.target_zoom:f.focus=f.focus.lerp(loc,.125)
			f.target_zoom=newval
		MOUSE_BUTTON_MIDDLE:
			end_watch(false)
			pan=true
		MOUSE_BUTTON_RIGHT:
			if build_kind>=0 or moving or linking:cancel_action()
			elif not car and not calling and (id=="" or over_map or id.begins_with("post")) and (targeting or id.begins_with("post") or (not s.editing and not e.shift_pressed and chosen.any(func(u):return u.kind!=Roster.AID))):
				assign_area(objective_point(p,loc,id))
			elif id=="" or over_map:deploy(loc)
		MOUSE_BUTTON_LEFT:
			if build_kind>=0:
				var reason=s.build(s.side,build_kind,loc)
				if reason!="":notify_user(reason)
				else:
					build_kind=-1
					f.sync(1.)
					notify_user("工程已排期，行动开始后 8 秒完成")
			elif linking and not over_map:join_squad(p)
			elif targeting:assign_area(objective_point(p,loc,id))
			elif moving or calling:deploy(loc)
			elif over_map:
				end_watch()
				on_map=true
				f.focus=loc
			else:
				drag=true
				origin=p
func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		silence()
		await get_tree().create_timer(.18,true,false,true).timeout
		get_tree().quit()
		return
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and s and not menu:
		cancel_action()
		paused=true

func silence():
	field_audio.stop()
	music.stop()
	motor.stop()
	wind.stop()
	hearth.stop()
	rain_bed.stop()
	for c in cues:c.stop()

func render_events(audible=true):
	if audible:field_audio.render(f,s,sound)
	for event in s.events:
		if event[0]=="shot" or event[0]=="vehicle_shot":
			f.bursts.remember(f,event)
		elif event[0]=="tank_bloom":
			if event[2]:f.armor_effect(event[1],false)
			else:f.hit(event[1],true)
		elif event[0]=="impact":
			f.hit(event[1],event[2])
			if audible and thud_time<=0 and event[1].distance_to(f.focus)<f.zoom:
				cue(HITS,-9. if event[2] else -16.,randf_range(.82,1.37))
				thud_time=.25
		elif event[0]=="drop":f.ground_contact(event[1])
		elif audible and event[0]=="cloth" and f.zoom<10. and f.focus.distance_squared_to(event[1])<10.:
			cue(CLOTH,-15.,event[2])
		elif event[0]=="earth":f.trench(event[1])
		elif event[0]=="aid":f.healed(event[1])
		elif event[0]=="clash":f.armor_effect(event[1],false)
		elif event[0]=="wreck":
			f.armor_effect(event[1],true)
			if audible and event[1].distance_to(f.focus)<f.zoom:cue(HITS,-5.,.66)

func open_street(crossing=false):
	cast_wait=false
	music.stop()
	menu=false
	common_reset_for_street()
	street=Street.new()
	street.setup(s,player,crossing)
	if crossing and audio_gesture:
		paused=true
		cast_wait=true
	street.direct(s)
	f.street_view=true
	f.reset(s)
	street_view(true,.0)
	f.sync(.0)
	ui.queue_redraw()

func start_cast_view(index):
	# A normal-speed view of the same encounter. Don't replay the first
	# seconds of ambient audio while moving to the shared camera cue.
	for i in 67:
		street.advance(s)
		s.events.clear()
	street_command("street_kit"+str(index))
	# Keep the soundtrack and clock together until the browser has a gesture.
	cast_wait=audio_gesture
	if cast_wait:paused=true

func start_motion_view():
	# Observe a real first encounter. Skip 3 seconds of approach with
	# the same clock, without replaying the skipped sound and effect cues.
	var d=street
	for i in 30:
		d.advance(s)
		s.events.clear()
	d.observe(0,11)
	d.auto_view=false
	d.speed=2
	d.close_scale=2.69
	d.target=.321
	street_view(true,.0)
	f.sync(d.frame)
	ui.queue_redraw()

func common_reset_for_street():
	cancel_action()
	chosen.clear()
	pop=""
	clean=false
	spotlight=false
	individual=true
	heard_person=null
	heard_step=-1
	notice_time=0.
	field_audio.stop()
	thud_time=0.
	paused=false
	s=Match.new()
	s.start(Match.LAB,300,player,781+street_run*1039)
	street_run+=1
	ui.s=s

func street_pick(p):
	var best=33.
	var candidate=null
	for u in street.squads:
		for i in u.people.size():
			var m=u.people[i]
			if not street.available(m):continue
			var loc=m.visible_at(f.saved_alpha)
			var d=Geometry2D.get_closest_point_to_segment(p,f.project(loc,.14),f.project(loc,1.56-.55*m.motion.x)).distance_to(p)
			if d<best:
				best=d
				candidate=[u.team,i]
	if candidate:
		street.companion_view=false
		street.auto_view=false
		street.observe(candidate[0],candidate[1])
		street_view(true,0.)
		f.sync(f.saved_alpha)

func street_command(key):
	var d=street
	if pop=="roster":
		if key in ["close","street_list","street_back"]:pop=""
		elif key=="street_switch":
			chosen=[d.squads[1-chosen[0].team]]
		elif key.begins_with("watch_member"):
			var n=int(key.trim_prefix("watch_member"))
			if d.available(chosen[0].people[n]):
				d.companion_view=false
				d.auto_view=false
				d.observe(chosen[0].team,n)
				pop=""
		if pop=="":
			street_view(true,0.)
			f.sync(f.saved_alpha)
		ui.queue_redraw()
		return
	if key=="street_exit" or (key=="street_back" and not clean):
		home()
		return
	if key=="street_restart":
		open_street(d.crossing)
		if d.companion_view:street_command("street_companions")
		return
	if d.victor>=0:return
	var cut=false
	if key=="street_auto" and d.companion_view:key="street_companions"
	if key in ["street_wide","street_switch","street_right","street_left"]:
		d.companion_view=false
	match key:
		"street_companions":cut=d.toggle_companion(s)
		"street_pause":paused=not paused
		"street_step":
			paused=true
			field_audio.pause(true)
			show_street(.0,1./30.)
			return
		"street_slow":d.speed=(d.speed+1)%DEMO_SPEED.size()
		"street_back","street_hide":clean=not clean
		"street_list":
			clean=false
			pop="roster"
		"street_auto":
			d.auto_view=not d.auto_view
			d.cue_no=-1
			cut=d.direct(s)
		"street_wide":
			d.auto_view=false
			if d.wide:
				if d.available(d.actor()):d.observe(d.side,d.slot)
				else:d.cycle(d.side,1)
			else:d.overview()
			cut=true
		"street_switch","street_right","street_left":
			d.auto_view=false
			if key=="street_switch":
				var next=1-d.side
				cut=d.choose(next*5) or d.cycle(next,1)
			else:cut=d.cycle(d.side,1 if key=="street_right" else -1)
		_:
			if key.begins_with("street_kit"):
				var k=int(key[-1])
				cut=d.choose(k,k==d.current and not d.wide)
				if cut and k in [6,7]:
					# Keep the faces just clear of the set dressing at the plaza.
					d.target=.194 if k==6 else .424
					d.close_scale=2.57 if k==6 else 2.77
				if cut:
					d.auto_view=false
					d.companion_view=false
	if cut:
		street_view(true,.0)
		f.sync(f.saved_alpha)
	ui.queue_redraw()

func street_view(cut,dt):
	var d=street
	var g=d.squads[d.side]
	chosen=[g]
	person_no=d.slot
	f.track_unit=null
	f.rehearsing=not d.wide
	f.actor=null if d.wide else d.actor()
	f.ranks.companion=d.partner if not d.wide and d.incident>=0 else null
	f.saved_alpha=d.frame
	var pan_delta=float(Input.is_key_pressed(KEY_Q))-float(Input.is_key_pressed(KEY_E))
	if pop=="" and d.victor<0 and pan_delta!=0.:
		d.auto_view=false
		d.offset+=dt*1.52*pan_delta
	var swing=sin(.63*s.age)*(.042 if d.incident>=0 else .102) if d.auto_view else .0
	f.target_yaw=d.target+d.offset+swing
	if d.wide:
		var view_size=get_viewport().get_visible_rect().size
		f.target_zoom=d.fit(f.target_yaw,view_size.aspect())
		var bias=.0 if clean else f.target_zoom*.062
		f.focus=Vector2(.0,bias).rotated(-f.target_yaw)
	else:
		f.target_zoom=d.close_scale
	if cut:
		f.zoom=f.target_zoom
		f.yaw=f.target_yaw
		f.focus_height=1.
		heard_person=null
		heard_step=-1
	f.set_view(dt)

func show_street(dt,advance=.0):
	var d=street
	if pop=="roster":
		ui.queue_redraw()
		return
	var run=(not paused or advance>.0) and pop=="" and d.victor<0
	var change=false
	if run:
		var span=advance if advance>.0 else dt*DEMO_SPEED[d.speed]
		thud_time-=span
		d.frame+=span/Match.STEP
		while d.frame>=1.-.0000001 and d.victor<0:
			d.frame=maxf(.0,d.frame-1.)
			d.advance(s)
		if d.victor>=0:
			clean=false
			paused=true
			d.frame=1.
			d.overview()
			change=true
			cue(ORDER,-7.,.84)
		else:change=d.direct(s)
		f.simulate_fx(span)
	street_view(change,dt if advance<=.0 else advance)
	if run:
		render_events(advance<=.0)
		s.events.clear()
	f.sync(d.frame)
	if run and advance<=.0:footfalls(d.frame)
	ui.queue_redraw()
