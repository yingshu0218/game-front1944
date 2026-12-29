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
func mouse_down(where,button,shift=false):
	var e=InputEventMouseButton.new()
	e.position=where
	e.pressed=true
	e.shift_pressed=shift
	e.button_index=button
	game._input(e)

func formation_controls():
	press(KEY_SPACE)
	var s=game.s
	var state=s.rng.state
	var order=game.unit().mission
	var person=game.unit().people[0]
	var peer=s.groups[0][0].people[1]
	await click("formation")
	assert(game.panel.opened and game.panel.page==1)
	await click("list_pick16")
	await click("list_page0")
	await click("list_pick1")
	assert(game.panel.picked==[person.identity,peer.identity])
	await click("list_group")
	assert(game.unit().people.size()==2 and game.unit().people[game.unit().lead]==person)
	assert(game.unit().detachment==1 and not game.panel.opened)
	assert(s.groups[0][1].mission==order and s.groups[0][1].people[0].number==1)
	assert(s.rng.state==state and s.tick==0 and game.paused)
	press(KEY_F)
	await click("list_pick16")
	await click("list_page0")
	await click("list_pick1")
	await click("list_separate")
	assert(game.unit().people==[person] and s.groups[0].size()==6)
	press(KEY_TAB)
	assert(game.unit()==s.groups[1][1])
	press(KEY_TAB)
	press(KEY_F)
	await click("list_pick16")
	await click("list_page0")
	await click("list_pick1")
	await click("list_return")
	assert(s.units.size()==8 and game.unit()==s.groups[0][1])
	press(KEY_HOME)
	press(KEY_F)
	await click("list_pick16")
	await process_frame
	await process_frame
	# Choose unoccluded ground on the left of the roster. The old fixed
	# coordinate projects beneath a soldier row at the wider deployment.
	var point=s.nearest(person.at+Vector2(20.,14.))
	assert(game.ui.pick(game.f.project(point,.0))=="")
	mouse_down(game.f.project(point,.0),MOUSE_BUTTON_RIGHT)
	assert(game.unit().people==[person] and game.unit().mission.direct)
	assert(s.groups[0][1].mission==order and game.unit().mission.center.distance_to(s.nearest(point))<.2)
	press(KEY_F)
	await click("list_unit1")
	assert(game.unit()==s.groups[0][1])
	press(KEY_X)
	var deputy=game.f.actor
	assert(deputy.number==1)
	await process_frame
	await process_frame
	mouse_down(game.f.project(Vector2(-37.,7.),.0),MOUSE_BUTTON_RIGHT)
	assert(game.unit().people==[deputy] and game.f.actor==deputy)
	press(KEY_HOME)
	await process_frame
	await process_frame
	mouse_down(game.f.project(peer.at,.8),MOUSE_BUTTON_LEFT,true)
	assert(game.panel.opened and game.panel.picked.size()==1)
	press(KEY_ESCAPE)
	assert(not game.panel.opened and game.panel.picked.is_empty())
	await click("gear")
	assert(game.individual and game.f.actor.kit!=s.Roster.BAG)
	var kits={}
	for i in 5:
		kits[game.f.actor.kit]=true
		press(KEY_G)
	assert(kits.size()==5)
	press(KEY_TAB)
	kits.clear()
	for i in 3:
		press(KEY_G)
		kits[game.f.actor.kit]=true
	assert(kits.size()==3 and game.team==1)
	assert(s.tick==0 and s.rng.state==state)
	press(KEY_R)
	press(KEY_ENTER)
	assert(game.s.units.size()==8 and game.s.tick==0 and not game.paused)
	print("Formation buttons, cross-page selection, world target, person target, team switching and equipment camera PASS")

func guard_controls():
	press(KEY_SPACE)
	var s=game.s
	var team=game.team
	var original=game.unit()
	var neighbor=s.groups[team][0].mission
	var state=s.rng.state
	var start=original.visible_center(1.)
	await click("guard")
	assert(original.mission.defending and original.mission.contains(start))
	var where=Vector2(-37.,15.)
	mouse_down(game.f.project(where),MOUSE_BUTTON_RIGHT,true)
	assert(original.mission.defending and original.mission.center.distance_to(s.nearest(where))<.2)
	mouse_down(game.f.project(where),MOUSE_BUTTON_RIGHT)
	assert(not original.mission.defending)
	press(KEY_H)
	assert(original.mission.defending)
	press(KEY_N)
	assert(original.mission==null and original.path.is_empty() and original.auto)
	press(KEY_B)
	assert(not original.mission.defending and original.mission.post==0)
	press(KEY_F)
	await click("list_pick16")
	await click("list_pick18")
	press(KEY_H)
	assert(game.unit().people.size()==2 and game.unit().mission.defending)
	assert(not original.mission.defending and s.groups[team][0].mission==neighbor)
	press(KEY_X)
	press(KEY_H)
	assert(game.unit().people.size()==1 and game.unit().mission.defending)
	press(KEY_J)
	assert(s.tick==0 and s.rng.state==state and game.paused)
	press(KEY_R)
	press(KEY_ENTER)
	# Check both branches without tying the camera to a casualty rate.
	# The live encounter can produce its first wound well after contact.
	assert(game.s.injuries[game.team]==0 and not game.individual)
	state=game.s.rng.state
	await click("injury")
	assert(not game.individual and game.s.tick==0 and game.s.rng.state==state)
	assert(game.notice=="本方暂无倒地伤员")
	for i in ceili(game.s.FIGHT_TIME/game.s.STEP)+500:
		game.step_once()
		game.s.events.clear()
		if game.s.injuries[game.team]>0 or game.s.winner>=0:break
	if not game.paused:press(KEY_SPACE)
	var before_watch=game.s.tick
	assert(game.s.injuries[game.team]>0)
	var old=game.s.groups[game.team].map(func(u):return u.mission)
	state=game.s.rng.state
	await click("injury")
	assert(game.individual and game.f.actor.wounded>0. and not game.f.actor.lost)
	assert(game.paused and game.s.tick==before_watch and game.s.rng.state==state)
	assert(game.f.actor==game.unit().people[game.person])
	print("Followed first live casualty at tick ",before_watch," for team ",game.team)
	assert(old==game.s.groups[game.team].map(func(u):return u.mission))
	press(KEY_R)
	press(KEY_ENTER)
	print("Guard click, Shift target, normal orders, split and injury camera PASS")

# An early long-range defeat may never include a grenade. Check the
# action camera against an actual grenade reaction on a separate restart.
func escape_camera():
	var s=game.s
	var u=s.groups[0][1]
	var p=u.people[0].at
	var g=s.Grenades.Flight.new()
	g.team=1
	g.actor=s.groups[1][0].people[0].identity
	g.born=s.tick-18
	g.due=s.tick+9
	g.position=Vector3(p.x+1.,s.site.ground(p+Vector2.RIGHT)+.09,p.y)
	g.previous=g.position
	g.resting=true
	s.grenades.live.append(g)
	game.step_once()
	assert(u.people.any(func(m):return m.escape and not m.escape.sheltered))
	var orders=s.groups[0].map(func(other):return other.mission)
	var now=s.tick
	var state=s.rng.state
	press(KEY_C)
	assert(game.individual and game.f.actor.escape and game.team==0)
	assert(game.f.actor==game.unit().people[game.person])
	press(KEY_HOME)
	assert(game.view==game.WIDE and s.tick==now and s.rng.state==state)
	assert(orders==s.groups[0].map(func(other):return other.mission))
	press(KEY_R)
	press(KEY_ENTER)
	assert(game.s.tick==0 and not game.paused and game.s.grenades.live.is_empty())
	print("Escape camera and clean restart PASS")

func run():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.sound=false
	for key in [KEY_C,KEY_F,KEY_Y,KEY_B,KEY_9,KEY_J,KEY_X,KEY_F3,KEY_F4,KEY_1]:
		press(key)
		game._process(.1)
	assert(game.menu and game.s.support)
	press(KEY_L)
	assert(game.menu and game.s.tick==0 and game.s.units.size()==8)
	await click("play")
	assert(not game.menu and not game.paused)
	for action in ["play","village","ridge","coast","reinforce","sound"]:
		assert(game.ui.regions.any(func(entry):return entry[1]==action))
	await formation_controls()
	await guard_controls()
	escape_camera()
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
	for i in ceili(game.s.FIGHT_TIME/game.s.STEP)+500:
		game.s.step()
		var shooters=0
		if not checked and not game.s.opening:
			for u in game.s.groups[0]:
				if u.kind!=game.s.Roster.INF:continue
				for m in u.people:
					if game.s.Coordination.standing(m) and m.action.mode and m.lift>=.67 and (m.mark>=0 or m.watching>=0) and not m.avoiding() and not m.job:
						shooters+=1
		if not checked and shooters>=2:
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
		# The action camera favours an escape or a live throw over a
		# corner. Test the corner when it is the highest-priority action.
		var urgent=game.s.groups[0].any(func(u):return u.people.any(func(m):return m.escape!=null or m.cast!=null or m.cover_for>=0))
		if not found and not urgent and game.s.groups[0].any(func(u):return u.people.any(func(m):return m.edge==game.s.behavior.Corner.OUT and not m.avoiding())):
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
