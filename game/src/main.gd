extends Node
## The selected map previews its own initial roster at
## tick zero. The camera, overlays and sound never advance a second model.
const Match=preload("res://src/simulation.gd")
const Front=preload("res://src/front.gd")
const HUD=preload("res://src/hud.gd")
const SPEEDS=[.25,.5,1.,2.]
const SPEED_TEXT=["0.25×","0.5×","1×","2×"]
const SQUARE=Vector2.ZERO
const MAX_ORDER=Vector2(90,40)
const SEED=194407
enum { WIDE, SQUAD, PERSON, CARE }
var s
var f=Front.new()
var ui=HUD.new()
var veil=preload("res://src/field_veil.gd").new()
var menu=true
var paused=true
var clean=false
var sound=true
var speed=2
var confirm=""
var view=WIDE
var team=0
var squad=1
var platoon_page=[0,0]
var panel=preload("res://src/roster_panel.gd").new()
var person=0
var seen_shots={}
var current_job=null
var last_job_at=-100
var accumulator=.0
var after_step=false
var runner=SEED
var scenario=Match.VILLAGE
const MAPS=["village","ridge","coast","pine"]
var notice=""
var notice_time=.0
var dragging=false
var individual:bool:
	get:return view==PERSON
const HITS = preload("res://assets/rumble.wav")
const CLICK = preload("res://assets/press.wav")
const ORDER = preload("res://assets/confirm.wav")
var music = AudioStreamPlayer.new()
var music_fade:Tween
var wind = AudioStreamPlayer.new()
var cues = []
var index = 0
var thud_time = 0.
var field_audio=preload("res://src/field_audio.gd").new()
const FOOT=[preload("res://assets/step0.wav"),preload("res://assets/step1.wav"),preload("res://assets/step2.wav")]
const CLOTH=preload("res://assets/rustle.wav")
const SLOSH=preload("res://assets/wetstep.wav")
var rain_bed=AudioStreamPlayer.new()
var hearth=AudioStreamPlayer.new()
var heard_person=null
var heard_step=-1
var last_posture=0.

var reinforced=true
var following=null
var support_index=-1

func _ready():
	get_tree().auto_accept_quit=false
	Engine.max_fps=75
	randomize()
	add_child(f)
	# Keep ambient loops on browser-native buffers as well. A streamed
	# Ogg would still starve when the WebGL render thread stalls.
	if OS.has_feature("web"):
		for bed in [music,wind,rain_bed,hearth]:
			bed.playback_type=AudioServer.PLAYBACK_TYPE_SAMPLE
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
	rain_bed.volume_db=-65.
	rain_bed.play()
	hearth.volume_db=-80.
	for i in 12:
		var audio=AudioStreamPlayer.new()
		if OS.has_feature("web"):audio.playback_type=AudioServer.PLAYBACK_TYPE_SAMPLE
		add_child(audio)
		cues.append(audio)
	field_audio.setup(self)
	f.bursts.fire.passing.connect(field_audio.flyby)
	f.bursts.fire.striking.connect(field_audio.strike)
	add_child(veil)
	ui.f=f
	ui.app=self
	add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cfg=ConfigFile.new()
	cfg.load("user://encounter.cfg")
	sound=bool(cfg.get_value("audio","enabled",true))
	AudioServer.set_bus_mute(0,not sound)
	field_audio.mute(not sound)
	f.quality(OS.has_feature("web"))
	f.set_weather(0,true)
	home()
	get_viewport().size_changed.connect(resize)
	if not OS.has_feature("web") and "--check-install" in OS.get_cmdline_user_args():
		check_install.call_deferred()

func _exit_tree():
	field_audio.close()

func resize():
	if view==WIDE and not menu:overview()
	ui.queue_redraw()

func toggle_sound():
	sound=not sound
	AudioServer.set_bus_mute(0,not sound)
	field_audio.mute(not sound)
	var cfg=ConfigFile.new()
	cfg.set_value("audio","enabled",sound)
	cfg.save("user://encounter.cfg")

func notify_user(t):
	notice=t
	notice_time=2.35

func cue(stream,volume=-6.,pitch=1.):
	if not sound:return
	for i in cues.size():
		var audio=cues[index]
		index=(index+1)%cues.size()
		if audio.playing:continue
		audio.stream=stream
		audio.pitch_scale=pitch
		audio.volume_db=volume
		audio.play()
		return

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
	var gain=.52 if menu else (.64 if confirm!="" else 1.)
	wind.volume_db=(-10.+4.7*sky.y-2.*sky.z) if f.season.winter else -9.-7.*sky.y-3.5*sky.z
	var fire=.0
	if sound and not menu and not paused and confirm=="" and s.scenario==Match.VILLAGE:
		fire=.285*(1.-smoothstep(2.,22.,f.aftermath.near_fire))*(1.-smoothstep(9.,64.,f.zoom))*(1.-.55*sky.y)
	# Follow the camera in linear gain. A cut to a distant view must
	# release the fire smoothly, then free the looping sample entirely.
	if hearth.playing:
		var level=lerpf(hearth.volume_linear,fire,1.-exp(-minf(dt,.06)*11.))
		if level<.00015 and fire<.00015:hearth.stop()
		else:hearth.volume_linear=level
	elif fire>.0003:
		hearth.volume_db=-80.
		hearth.play()
	rain_bed.volume_db=linear_to_db(.001+gain*(.61-.23*overhead)*sky.y*(.0 if f.season.winter else 1.))

func menu_music(enabled:bool):
	if music_fade:music_fade.kill()
	if not music.playing:
		if not enabled:return
		music.volume_db=-65.
		music.play()
	music_fade=create_tween()
	music_fade.tween_property(music,"volume_db",-6. if enabled else -65.,.18)
	if not enabled:music_fade.tween_callback(music.stop)

func silence():
	if music_fade:music_fade.kill()
	field_audio.stop()
	music.stop()
	wind.stop()
	hearth.stop()
	rain_bed.stop()
	for c in cues:c.stop()

func render_events(audible=true):
	if audible:field_audio.render(f,s,sound)
	for event in s.events:
		if f.vision.enabled:
			if event[0]=="shot":
				if not f.vision.show_shot(s,event):continue
			elif event[0] in ["vehicle_shot","tank_bloom"]:
				if event[3]!=team and not f.vision.visible_at(s,event[1]):continue
			elif event[0] in ["breach","blast","bounce","impact","drop","aid","cloth"] and not f.vision.visible_at(s,event[1]):continue
		if event[0]=="shot":
			f.bursts.remember(f,event,audible and sound)
		elif event[0] in ["cycle","reload"]:
			var cases=f.bursts.fire.brass
			if cases.waiting.has(event[2]):
				var subject=s.contact_system.actors.get(event[2])
				var owner=s.contact_system.owners.get(event[2])
				var visible=subject and owner and f.vision.sees(owner.team,subject) and f.vision.visible_at(s,event[1],subject)
				cases.action(event,s,visible)
		elif event[0] in ["vehicle_shot","tank_bloom","breach"]:
			f.support_view.event(f,event)
		elif event[0]=="blast":
			f.grenade_burst(event[1],event[2],event[6],event[7] if event.size()>7 else -1)
		elif event[0]=="bounce":
			f.rebound(event[1],event[2],event[3],event[4])
		elif event[0]=="impact":
			f.hit(event[1],event[2])
			if audible and thud_time<=0 and event[1].distance_to(f.focus)<f.zoom:
				cue(HITS,-9. if event[2] else -16.,randf_range(.82,1.37))
				thud_time=.25
		elif event[0]=="drop":
			f.ground_contact(event[1],event[5])
			if s.winner>=0 and s.aftermath>.0:f.bursts.fire.ground_mark(event)
		elif audible and event[0]=="cloth" and f.zoom<10. and f.focus.distance_squared_to(event[1])<10.:
			cue(CLOTH,-15.,event[2])
		elif event[0]=="aid":f.healed(event[1])

func prepare():
	field_audio.stop()
	for voice in cues:voice.stop()
	heard_person=null
	confirm=""
	notice_time=.0
	dragging=false
	accumulator=.0
	after_step=false
	thud_time=.0
	view=WIDE
	person=0
	panel.close()
	seen_shots.clear()
	speed=2
	clean=false
	current_job=null
	last_job_at=-100
	s=Match.new(scenario)
	team=s.attacker
	field_audio.set_site(s)
	squad=s.squad_count(team)/2
	platoon_page=[0,0]
	platoon_page[team]=squad/3
	following=null
	support_index=-1
	s.start(runner,Match.Opening.DISTANCE,reinforced)
	f.direct=Vector2.ZERO
	f.reset(s)
	veil.visible=false

func home():
	runner=SEED
	menu=true
	paused=true
	prepare()
	f.menu=true
	f.set_view(.0)
	f.sync(1.)
	menu_music(true)
	ui.queue_redraw()

func play(new_round=false):
	if new_round:runner+=1
	if not menu or s.tick>0:prepare()
	menu_music(false)
	menu=false
	paused=false
	f.menu=false
	f.vision.update(s,team,true)
	confirm=""
	f.focus_height=.94
	overview()
	f.set_view(.0)
	f.sync(1.)
	veil.refresh(self)
	cue(ORDER)
	ui.queue_redraw()

func unit():
	return s.groups[team][squad]

func disengage():
	following=null
	f.actor=null
	f.track_patient=null
	f.track_unit=null
	f.ranks.companion=null
	f.lens=0
	current_job=null
	view=WIDE

func overview():
	disengage()
	f.wheel_direction=0
	var viewport=get_viewport().get_visible_rect().size
	# Frame the occupied village and western approach, including both
	# medical groups. The empty eastern field no longer takes half the view.
	var west=-38.
	var east=18.
	for u in s.units:
		if u.total()<=0 or (f.vision.enabled and u.team!=team):continue
		var x=u.visible_center(1.).x
		west=minf(west,x-9.)
		east=maxf(east,x+9.)
	if s.support:
		for v in s.support.armor:
			if v.hp>0. and (not f.vision.enabled or v.team==team):
				west=minf(west,v.at.x-12.)
				east=maxf(east,v.at.x+12.)
	f.focus=Vector2((west+east)*.5,1.)
	if s.scenario==Match.COAST:
		if s.opening:west=minf(west,Match.Coast.SEA_LIMIT-13.)
		east=maxf(east,20.)
		f.focus=Vector2((west+east)*.5,6.5)
	f.zoom=maxf([78.,98.,142.,126.][s.scenario],(east-west)/viewport.aspect())
	f.target_zoom=f.zoom
	f.target_yaw=.0
	f.yaw=.0
	f.set_view(.0)

func active_platoon()->int:
	if unit().kind==Match.Roster.INF:platoon_page[team]=unit().platoon
	return platoon_page[team]

func choose(group,index,center=false):
	if index<0 or index>=s.groups[group].size():return
	panel.close()
	var old=view
	if old==CARE or following:overview()
	support_index=-1
	team=group
	squad=index
	active_platoon()
	s.side=team
	if not menu and f.vision.team!=team:
		f.change_side(team)
		veil.refresh(self)
	if unit().total()==0:
		overview()
		notify_user("本班成员已派出，可在编组里查看" if unit().people.is_empty() else "该单位已退出战斗")
		return
	if old==PERSON and not center:watch_person(0)
	elif old==SQUAD or center:watch_squad()

func watch_squad():
	if unit().total()==0:
		notify_user("该单位已退出战斗")
		return
	disengage()
	view=SQUAD
	f.wheel_direction=0
	f.track_unit=unit()
	f.target_yaw=.34 if team==s.attacker else -.34
	f.focus=unit().visible_center(f.saved_alpha)
	f.target_zoom=12. if unit().people.size()>4 else 7.8

func follow_member(u,index,lens):
	disengage()
	squad=s.groups[team].find(u)
	view=PERSON
	person=index
	f.track_unit=u
	f.actor=u.people[index]
	f.focus=f.actor.visible_at(f.saved_alpha)
	f.use_lens(lens)

# Only inspect the current side. Camera changes never query the RNG,
# move an actor or issue orders. Repeat to pick another active member.
func watch_action(shooting=false):
	var last_mode=f.actor.action.mode if f.actor!=null else Match.ShotPose.NONE
	var best=-1
	var selected=null
	var index=-1
	for u in s.groups[team]:
		if u.kind!=Match.Roster.INF or u.waiting:continue
		for i in u.people.size():
			var m=u.people[i]
			if m.lost or m.wounded>0. or m.job or m.down>.01 or (m.avoiding() and not m.escape) or m==f.actor:continue
			var score=0
			if shooting:
				var mode=m.action.mode
				if not mode or m.lift<.67 or not (m.mark>=0 or m.watching>=0):continue
				# Prefer another silhouette, then a current action over a pause.
				var last=seen_shots.get(mode,-1)
				score=50+int(mode!=last_mode)*64+int(m.action.firing)*26
				if mode in [Match.ShotPose.MANTLE,Match.ShotPose.CORNER,Match.ShotPose.CROSS,Match.ShotPose.SIDE]:score+=8
				if last<0:score+=110
				else:score+=mini(47,s.tick-last)
			elif m.escape:score=13 if m.escape.sheltered else 15
			elif m.cast:score=14
			elif m.cover_for>=0:score=12
			elif m.edge in [s.behavior.Corner.OUT,s.behavior.Corner.LOOK]:score=11
			elif m.vault:score=10
			elif m.action.mode==Match.ShotPose.MANTLE:score=9
			elif m.edge:score=8
			elif m.spread_until>s.tick:score=7
			elif m.cue.y>.2 or m.cue.z>.15:score=6
			elif m.barrier:score=5 if m.lift>.65 or m.rise!=m.was_rise else 4
			elif m.seat>=0 and not m.settled:score=2
			elif m.settled:score=1
			else:continue
			if score<=best:continue
			best=score
			selected=u
			index=i
	if selected==null:
		notify_user("本方暂无其他射击动作" if shooting else "当前阵营暂无其他战术动作")
		return
	follow_member(selected,index,0)
	if shooting:seen_shots[f.actor.action.mode]=s.tick
	# A side view keeps the whole body and the actual wall in frame.
	if f.actor.escape or f.actor.cast:
		f.target_zoom=7.6
	elif shooting or f.actor.vault or f.actor.action.mode==Match.ShotPose.MANTLE:
		var angle=-f.actor.visible_heading(f.saved_alpha)-.28
		f.target_yaw=f.yaw+angle_difference(f.yaw,angle)
		f.target_zoom=4.22

func watch_equipment():
	var previous=f.actor.kit if individual else -1
	for offset in range(1,Match.Roster.BAG+1):
		var kind=(previous+offset)%Match.Roster.BAG
		var owner=null
		var index=-1
		var best=-1
		for u in s.groups[team]:
			if u.kind!=Match.Roster.INF:continue
			for i in u.people.size():
				var m=u.people[i]
				if m.kit!=kind or m.lost or m.wounded>0. or m==f.actor:continue
				var score=3 if m.action.firing else (2 if m.refilling else int(m.lift>.45))
				if score>best:
					best=score
					owner=u
					index=i
		if owner:
			follow_member(owner,index,0)
			var angle=-f.actor.visible_heading(f.saved_alpha)-.16
			f.target_yaw=f.yaw+angle_difference(f.yaw,angle)
			f.target_zoom=3.9
			return
	notify_user("本方暂无其他装备可跟拍")

func watch_person(dir):
	var u=unit()
	var start=person+dir if dir!=0 else 0
	var lens=f.lens if individual else 0
	for j in u.people.size():
		var n=posmod(start+j*(-1 if dir<0 else 1),u.people.size())
		var member=u.people[n]
		if member.lost:continue
		follow_member(u,n,lens)
		return
	overview()
	notify_user("该单位已退出战斗")

func watch_care():
	disengage()
	f.wheel_direction=0
	view=CARE
	last_job_at=-100
	seek_care(true)

func seek_care(force=false):
	if not force and current_job!=null:
		if current_job in s.relief.jobs:
			last_job_at=s.tick
			return
		if s.tick-last_job_at<9:return
	var best=null
	var priority=-1
	for job in s.relief.jobs:
		if job.squad.team!=team:continue
		var weight=8*int(job.squad.kind==Match.Roster.AID)+4*int(job.squad.team==team)
		if job.phase in [s.Relief.GRIP,s.Relief.PULL,s.Relief.SET_DOWN]:weight+=3
		elif job.drag or job.bed:weight+=1
		if weight>priority:
			best=job
			priority=weight
	if not force and current_job==best and (best!=null or f.track_unit==s.medics(team)):return
	current_job=best
	f.target_yaw=.52
	if best:
		last_job_at=s.tick
		f.track_unit=null
		f.track_patient=best.patient
		f.focus=best.patient.at
		f.target_zoom=6.7
	else:
		f.track_patient=null
		f.track_unit=s.medics(team)
		f.focus=f.track_unit.visible_center(f.saved_alpha)
		f.target_zoom=10.

func watch_injury():
	var choices=[]
	for u in s.groups[team]:
		for i in u.people.size():
			var actor=u.people[i]
			if not actor.lost and actor.wounded>0.:choices.append([u,i,actor])
	if choices.is_empty():
		notify_user("本方暂无倒地伤员")
		return
	var n=0
	for i in choices.size():
		if f.actor==choices[i][2]:n=(i+1)%choices.size()
	panel.close()
	follow_member(choices[n][0],choices[n][1],0)
	f.target_zoom=3.36

func defend_here():
	var point=unit().visible_center(1.)
	if panel.opened and not panel.picked.is_empty():
		point=Vector2.ZERO
		for id in panel.picked:point+=s.contact_system.actors[id].at
		point/=panel.picked.size()
	elif individual:point=f.actor.at
	assign(point,false,true)

func cancel_order():
	if panel.opened:
		if not regroup(panel.picked,Match.Formation.GROUP):return
	elif individual:
		if not regroup([f.actor.identity],Match.Formation.GROUP):return
	if s.stand_by(unit(),team):
		notify_user(Match.Roster.title(unit())+"   已取消目标，转为自主警戒")
		cue(ORDER)
	else:notify_user("该单位无法取消目标")

func regroup(ids,operation,point=Vector2.INF,defending=false):
	var error=Match.Formation.check(s,team,ids,operation)
	if error!="":
		notify_user(error)
		return
	var units=Match.Formation.apply(s,team,ids,operation,point,defending)
	if units.is_empty():
		notify_user("所选队员已在原班" if operation==Match.Formation.RETURN else "所选队员已独立行动")
		return
	var selected=units[0]
	var stay=f.actor if individual and selected.people.size()==1 and f.actor in selected.people else null
	var lens=f.lens
	var was_squad=view==SQUAD or (individual and not stay)
	panel.close()
	disengage()
	squad=s.groups[team].find(selected)
	if stay:follow_member(selected,selected.people.find(stay),lens)
	elif was_squad:watch_squad()
	if defending:notify_user(Match.Roster.title(selected)+"   已指定防区")
	elif operation==Match.Formation.RETURN:notify_user("队员正返回各自原班")
	elif operation==Match.Formation.SEPARATE:notify_user("已拆为 %d 名独立步兵"%units.size())
	else:notify_user(Match.Roster.title(selected)+("   已指定地点" if point.is_finite() else "   已编组，沿用带队者目标"))
	cue(ORDER)
	return true

func assign(point,objective=false,defending=false):
	if not point.is_finite() or point.x< Match.Bounds.LOW.x+2. or point.x>MAX_ORDER.x or absf(point.y)>(76. if s.scenario==Match.COAST else MAX_ORDER.y):
		notify_user("请在"+s.site.TARGET+"附近指定目标")
		return
	if panel.opened and panel.picked.is_empty() and not objective:
		notify_user("请先点选要派出的步兵")
		return
	if panel.opened and not panel.picked.is_empty():
		regroup(panel.picked,Match.Formation.GROUP,point if not objective else Vector2.INF,defending)
		if objective and not panel.opened:s.set_objective([unit()],SQUARE,team)
		return
	if unit().kind==Match.Roster.AID:
		notify_user("医疗组自动寻找伤员")
		return
	if individual and not objective:
		regroup([f.actor.identity],Match.Formation.GROUP,point,defending)
		return
	if s.set_objective([unit()],point,team,unit().detachment>0 and not objective,defending)==1:
		notify_user("已指定防区   B 返回"+s.site.TARGET if defending else "已指定目标   "+unit().mission.title)
		cue(ORDER)
	else:notify_user("该班暂时无法行动")

func handle(key):
	if key=="":return
	ui.queue_redraw()
	if key=="sound":
		toggle_sound()
		cue(CLICK)
		return
	if menu:
		if key=="play":play()
		elif key=="reinforce":
			reinforced=not reinforced
			home()
		elif key in MAPS:
			var next=MAPS.find(key)
			if scenario!=next:
				scenario=next
				cue(CLICK)
				home()
		return
	if confirm!="":
		if key=="yes":
			if confirm=="home":home()
			else:play()
		elif key in ["cancel","pause"]:confirm=""
		return
	if s.winner>=0:
		if key=="home":home()
		if key=="restart":play()
		if key=="new":play(true)
		return
	if key=="hide":
		panel.close()
		clean=not clean
		return
	if key in ["home","restart"]:
		confirm=key
		clean=false
		dragging=false
		return
	if key.begins_with("list_"):
		panel.handle(self,key)
		return
	match key:
		"formation":
			clean=false
			if panel.opened:panel.close()
			else:panel.show(self)
		"gear":
			panel.close()
			watch_equipment()
		"pause":paused=not paused
		"speed":speed=(speed+1)%SPEEDS.size()
		"step":
			paused=true
			accumulator=.0
			step_once()
			after_step=true
			paint(.1,1.)
		"wide":overview()
		"team":
			var other=1-team
			var slot=platoon_page[other]*3+unit().lane%3
			choose(other,s.squad_count(other) if unit().kind==Match.Roster.AID else slot)
		"squad":
			if view==SQUAD:overview()
			else:watch_squad()
		"person":
			if view==PERSON:overview()
			else:watch_person(0)
		"cover":watch_action()
		"shots":watch_action(true)
		"prev":watch_person(-1)
		"next":watch_person(1)
		"lens":
			if individual:f.use_lens((f.lens+1)%3)
		"care":
			if view==CARE:overview()
			else:watch_care()
		"pixel":f.set_pixel_view(not f.pixel_view)
		"support":
			if not s.support:return
			var list=s.support.own(team)
			panel.close()
			disengage()
			support_index=(support_index+1)%list.size()
			following=list[support_index]
			f.focus=following.at
			f.target_zoom=11. if following.kind==3 else 7.
			f.target_yaw=.73 if team==s.attacker else -.73
			vision_scope()
		"fog":
			f.vision.fog=not f.vision.fog
			vision_scope(f.vision.enabled)
			if not f.vision.enabled:f.sync(f.saved_alpha)
			veil.refresh(self)
			notify_user("战争迷雾已开启" if f.vision.enabled else "战争迷雾已关闭，士兵视野不变")
		"vision":
			f.vision.outline=not f.vision.outline
			veil.refresh(self)
			veil.refresh(self)
			if f.vision.outline:notify_user("亮边为视野，琥珀色虚线为待搜索区域")
			else:notify_user("显示全队视野，战争迷雾保持开启")
		"standby":cancel_order()
		"guard":defend_here()
		"injury":watch_injury()
		"objective":assign(SQUARE,true)
		_:
			if key.begins_with("slot"):
				if individual:overview()
				choose(team,int(key[-1]))
			elif key.begins_with("mark"):
				var owner=s.contact_system.by_id.get(int(key.substr(4)))
				if owner and owner.team==team:
					if individual:overview()
					choose(owner.team,s.groups[owner.team].find(owner))
	if key not in ["pause","step","speed"]:cue(CLICK,-14.)

# Change what can be drawn, including on pause. Do not invoke any
# simulation, communication or order when the player changes lenses.
func vision_scope(restoring=false):
	var id=f.actor.identity if individual and f.actor else -1
	var selected_unit=unit().id if view==SQUAD else -1
	if following and following.kind!=3:selected_unit=following.unit.id
	if f.vision.limit_to(id,selected_unit) or f.vision.team!=team or restoring:
		f.change_side(team)

func step_once():
	vision_scope()
	var first=s.events.size()
	s.step()
	f.vision.update(s,team)
	f.bursts.fire.bleeding_step(s,first,f.vision)
	if view==CARE:seek_care()
	elif view==PERSON and f.actor.lost and s.tick>=f.actor.fall+6:watch_person(1)
	elif view==SQUAD and unit().total()==0:overview()
	if s.winner>=0:
		paused=true
		clean=false

func paint(dt,alpha,camera_delta=-1.):
	if not menu:vision_scope()
	field_audio.sync_clock(maxf(.0,(s.tick-1.+alpha)*s.STEP),SPEEDS[speed])
	render_events()
	s.events.clear()
	f.simulate_fx(dt)
	f.saved_alpha=alpha
	if following and following.kind==3:f.focus=following.before.lerp(following.at,alpha)
	f.set_view(dt if camera_delta<0. else camera_delta)
	f.sync(alpha)
	veil.refresh(self)
	field_audio.advance(f.battle_time,sound)
	footfalls(alpha)

func _process(delta):
	var dt=minf(delta,.25)
	mix_scene(dt)
	field_audio.pause(paused or menu or confirm!="")
	if menu:
		f.simulate_fx(dt)
		f.set_view(dt)
		return
	notice_time-=dt
	thud_time-=dt
	f.direct=Vector2.ZERO
	if confirm=="" and s.winner<0:
		var p=Vector2(float(Input.is_key_pressed(KEY_D))-float(Input.is_key_pressed(KEY_A)),float(Input.is_key_pressed(KEY_S))-float(Input.is_key_pressed(KEY_W)))
		if p!=Vector2.ZERO:disengage()
		f.direct=p.normalized()
		f.target_yaw+=dt*1.52*(float(Input.is_key_pressed(KEY_Q))-float(Input.is_key_pressed(KEY_E)))
	if s.winner>=0 and s.finish_falls(dt):
		render_events(false)
		s.events.clear()
		f.simulate_fx(dt)
		f.set_view(dt)
		f.sync_infantry(1.)
		f.bursts.fire.sync(f,(s.tick+s.aftermath)*s.STEP)
		f.sync_blasts(1.)
	elif paused or confirm!="" or s.winner>=0:
		if s.winner<0:vision_scope()
		f.set_view(dt,true)
		veil.refresh(self)
	else:
		var advance=dt*SPEEDS[speed]
		accumulator+=advance
		while accumulator+.0000001>=Match.STEP and s.winner<0:
			accumulator-=Match.STEP
			after_step=false
			step_once()
		paint(advance,1. if s.winner>=0 or after_step else clampf(accumulator/Match.STEP,0.,1.),dt)
	ui.queue_redraw()

func keyboard(code):
	if code==KEY_V:return "sound"
	if menu:
		if code==KEY_L:return "reinforce"
		if code in [KEY_1,KEY_KP_1]:return "village"
		if code in [KEY_2,KEY_KP_2]:return "ridge"
		if code in [KEY_3,KEY_KP_3]:return "coast"
		if code in [KEY_4,KEY_KP_4]:return "pine"
		if code in [KEY_LEFT,KEY_RIGHT,KEY_TAB]:return MAPS[posmod(scenario+(-1 if code==KEY_LEFT else 1),MAPS.size())]
		return "play" if code in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE] else ""
	if confirm!="":
		if code in [KEY_ENTER,KEY_KP_ENTER]:return "yes"
		if code==KEY_ESCAPE:return "cancel"
		return ""
	if s.winner>=0:
		if code==KEY_ESCAPE:return "home"
		if code==KEY_R:return "restart"
		if code in [KEY_ENTER,KEY_KP_ENTER]:return "new"
		return ""
	if code==KEY_ESCAPE:
		if clean:return "hide"
		if panel.opened:return "formation"
		if view!=WIDE:return "wide"
		return "home"
	var count=s.squad_count(team)
	if code>=KEY_KP_1 and code<=KEY_KP_9:code=KEY_1+(code-KEY_KP_1)
	if code>=KEY_1 and code<=KEY_9 and code-KEY_1<count:return "slot"+str(code-KEY_1)
	if code in [KEY_0,KEY_KP_0] or (count==3 and code==KEY_4):return "slot"+str(count)
	return {KEY_SPACE:"pause",KEY_T:"speed",KEY_PERIOD:"step",KEY_R:"restart",
		KEY_F3:"squad",KEY_F4:"care",KEY_F9:"hide",KEY_F:"formation",KEY_G:"gear",KEY_X:"person",KEY_C:"cover",KEY_Z:"shots",KEY_TAB:"team",
		KEY_BRACKETLEFT:"prev",KEY_BRACKETRIGHT:"next",KEY_HOME:"wide",KEY_N:"standby",KEY_H:"guard",KEY_J:"injury",
		KEY_ENTER:"lens",KEY_B:"objective",KEY_F10:"pixel",KEY_Y:"vision",KEY_M:"fog",KEY_K:"support"}.get(code,"")

func _input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		handle(keyboard(event.keycode))
		return
	if event is InputEventMouseMotion:
		ui.mouse=event.position
		if dragging and not menu and confirm=="" and s.winner<0:
			var offset=f.ground(event.position-event.relative)-f.ground(event.position)
			disengage()
			f.focus+=offset
		ui.queue_redraw()
		return
	if not event is InputEventMouseButton:return
	ui.mouse=event.position
	if event.button_index==MOUSE_BUTTON_MIDDLE:
		dragging=event.pressed and not menu and confirm==""
		return
	if not event.pressed:return
	var key=ui.pick(event.position)
	if event.button_index==MOUSE_BUTTON_LEFT and (panel.opened or event.shift_pressed) and key.begins_with("mark"):key=""
	if event.button_index==MOUSE_BUTTON_LEFT and key!="":
		handle(key)
		return
	if menu or confirm!="" or s.winner>=0:return
	if event.button_index==MOUSE_BUTTON_RIGHT and (key=="" or key.begins_with("mark")):
		var loc=f.ground(event.position)
		if key.begins_with("mark"):
			var owner=s.contact_system.by_id.get(int(key.substr(4)))
			if not owner or owner.team!=team:return
			loc=owner.visible_center(f.saved_alpha)
		assign(loc,false,event.shift_pressed)
	elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		var direction=-1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1
		f.scroll_zoom(direction,event.factor,event.shift_pressed,Time.get_ticks_msec())
	elif event.button_index==MOUSE_BUTTON_LEFT and key=="":
		var best=30.*30.
		var selected=null
		var member=null
		var multi=panel.opened or event.shift_pressed
		for u in s.units:
			if u.station or u.team!=team:continue
			if multi and u.kind!=Match.Roster.INF:continue
			for m in u.people:
				if m.lost:continue
				var d=f.surface_project(m.at,.8).distance_squared_to(event.position)
				if d>=best:continue
				best=d
				selected=u
				member=m
		if not selected:return
		if multi:
			if not panel.opened:panel.show(self,false)
			panel.page=member.home
			panel.toggle(self,member)
		else:
			if individual:overview()
			choose(selected.team,s.groups[selected.team].find(selected),event.double_click)

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		silence()
		get_tree().quit()
	elif what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		dragging=false
		if not menu and s!=null:paused=true

func check_install():
	set_process(false)
	await get_tree().process_frame
	var ok=menu and s.initial==[44,35] and s.units.size()==12 and s.support.armor.size()==2
	handle(keyboard(KEY_L))
	ok=ok and not s.support and s.initial==[38,29] and s.units.size()==8
	ok=ok and ui.cards.size()==Match.Roster.BAG and ui.cards.all(func(pic):return pic is Texture2D and pic.get_width()>0)
	handle("play")
	var start_x=unit().pos.x
	for i in 50:_process(.1)
	ok=ok and s.opening and s.attack_tick==0 and s.age==.0 and s.contact_system.rounds==[0,0] and unit().mission!=null
	handle("squad")
	_process(.1)
	ok=ok and view==SQUAD and f.track_unit==unit() and s.tick==51 and f.focus.x< -100.
	handle("person")
	_process(.1)
	ok=ok and individual and f.actor!=null and absf(f.focus.x-f.actor.at.x)<1.
	handle("care")
	_process(.1)
	ok=ok and view==CARE and s.tick==53
	handle("step")
	ok=ok and paused and s.tick==54
	handle("pause")
	handle("wide")
	for i in 170:_process(.1)
	ok=ok and not s.opening and s.attack_tick>1 and s.contact_system.rounds[1]>0 and s.reflex.landings>0 and is_equal_approx(s.age,(s.tick-s.attack_tick)*Match.STEP)
	handle("restart")
	handle("yes")
	ok=ok and s.tick==0 and not menu and s.units.size()==8 and s.opening!=null and unit().pos.x==start_x
	handle("gear")
	ok=ok and individual and f.actor.kit<Match.Roster.BAG
	handle("formation")
	ok=ok and panel.opened and panel.picked.size()==1
	handle("list_group")
	ok=ok and unit().people.size()==1 and s.units.size()==9
	handle("formation")
	handle("list_return")
	ok=ok and s.units.size()==8 and not panel.opened
	handle("home")
	handle("yes")
	ok=ok and menu and s.tick==0 and s.units.size()==8
	handle(keyboard(KEY_2))
	ok=ok and menu and s.scenario==Match.RIDGE and f.ridge.visible and s.tick==0
	handle(keyboard(KEY_ENTER))
	start_x=unit().pos.x
	ok=ok and s.opening and not s.opening.detected(s)
	for i in 64:_process(.1)
	ok=ok and not menu and s.tick==64 and unit().pos.x>start_x
	for i in 160:_process(.1)
	ok=ok and not s.opening and s.attack_tick>1 and s.contact_system.rounds[1]>0 and s.reflex.landings>0
	handle("restart")
	handle("yes")
	ok=ok and s.scenario==Match.RIDGE and s.tick==0 and s.units.size()==8
	handle("guard")
	ok=ok and s.opening!=null and unit().mission!=null and unit().mission.defending
	handle("home")
	handle("yes")
	handle(keyboard(KEY_L))
	handle(keyboard(KEY_3))
	ok=ok and menu and s.scenario==Match.COAST and f.coast.visible and not f.ridge.visible and not f.village.visible
	handle("play")
	for i in 56:_process(.1)
	ok=ok and s.opening and s.attack_tick==0 and s.tick==56 and s.initial==[80,35] and s.support.armor.size()==1
	ok=ok and keyboard(KEY_7)=="" and keyboard(KEY_9)==""
	handle(keyboard(KEY_6))
	ok=ok and unit().lane==5 and unit().kind==Match.Roster.INF and active_platoon()==1
	handle(keyboard(KEY_F))
	ok=ok and panel.page==5 and panel.rows(self).size()==12
	handle(keyboard(KEY_F))
	handle(keyboard(KEY_TAB))
	ok=ok and team==1 and squad==2
	handle(keyboard(KEY_TAB))
	ok=ok and team==0 and squad==5
	handle(keyboard(KEY_0))
	ok=ok and unit()==s.medics(team)
	handle(keyboard(KEY_4))
	ok=ok and squad==3 and unit().kind==Match.Roster.INF
	handle(keyboard(KEY_K))
	ok=ok and following==s.support.posts[0]
	for i in 140:_process(.1)
	ok=ok and not s.opening and s.attack_tick>1 and s.contact_system.rounds[1]>0
	handle("restart")
	handle("yes")
	ok=ok and s.scenario==Match.COAST and s.tick==0 and s.units.size()==15 and not following
	handle("home")
	handle("yes")
	handle(keyboard(KEY_4))
	ok=ok and menu and s.scenario==Match.PINE and f.pine.visible and not f.coast.visible and team==1
	handle(keyboard(KEY_ENTER))
	ok=ok and s.initial==[44,62] and s.owner[0]==0 and s.opening and not s.opening.detected(s)
	handle(keyboard(KEY_6))
	ok=ok and unit().people.size()==9 and active_platoon()==1
	handle(keyboard(KEY_TAB))
	ok=ok and team==0 and squad==2 and unit().mission.defending and unit().people.size()==12
	handle(keyboard(KEY_TAB))
	ok=ok and team==1 and squad==5 and not unit().mission.defending
	handle(keyboard(KEY_0))
	ok=ok and unit()==s.medics(1)
	handle("restart")
	handle("yes")
	ok=ok and s.scenario==Match.PINE and s.tick==0 and team==1
	handle("home")
	handle("yes")
	handle(keyboard(KEY_1))
	ok=ok and menu and s.scenario==Match.VILLAGE and f.village.visible and not f.ridge.visible and not f.coast.visible and not f.pine.visible and team==0
	print("West1944 ",ProjectSettings.get_setting("application/config/version")," encounter install ", "PASS" if ok else "FAIL")
	silence()
	await get_tree().create_timer(.25).timeout
	get_tree().quit(0 if ok else 2)
