extends SceneTree
# Fixed-clock checks for shot selection, contact and the transition to stillness.
const Match=preload("res://src/simulation.gd")
const S=preload("res://src/street.gd")
const Reaction=preload("res://src/companions.gd")
var game
func _initialize():
	run.call_deferred()

func encoded(m,t):
	var buf=PackedByteArray()
	buf.resize(56)
	Reaction.write_pose(buf,0,m,m.at,m.heading,t-.5,m.down,21,1.14)
	return buf

func replay(mode):
	var s=Match.new()
	s.start(Match.LAB,300,0,781)
	var d=S.new()
	d.setup(s,0)
	d.direct(s)
	if mode:d.toggle_companion(s)
	var u=d.squads[0]
	var m=u.people[11]
	var b=u.people[7]
	var stats=[]
	var contact=0
	var last=0
	var breath=[]
	for i in 242:
		d.advance(s)
		d.direct(s)
		var t=s.tick
		if mode and t<46:assert(d.wide)
		if mode and t>=46 and t<232:
			assert(d.actor()==m and not d.wide)
			if mode==1 or t<=211:assert(d.partner==b)
		if t==46:assert(m.wounded>0 and b.look_at_tick>=t)
		if t==51:assert(encoded(b,t)[46]>0)
		if t>=64 and t<202:
			assert(m.attended and m.contact_tick==t and b.touch_tick==t)
			var action=encoded(m,t)
			assert(action[49]>0 and action[55]>235)
			breath.append(action[48])
			if t>=68:assert(encoded(b,t)[50]>225)
		if t>=207 and t<219:
			assert(m.lost and m.lost_at==207 and m.down>.999)
			if mode!=2 or t<=211:
				assert(b.farewell_until>t and b.work_pose>.8 and b.motion.y<.1)
		if t==216:
			var still=encoded(m,t)
			assert(still[48]==0 and still[49]==0 and still[55]==0)
		for e in s.events:
			if e[0]!="cloth":continue
			if e[2]>.9 and t<100:contact+=1
			if e[2]<.9 and t<=207:last+=1
		stats.append([s.rng.state,s.troops.duplicate(),m.at,b.at,b.hand,m.down,m.attended,m.lost])
		if mode==2 and t==211:assert(d.steer(s,Vector2(-39,-2)))
		if mode==2 and t==213:assert(b.farewell_until<=t)
		s.events.clear()
	assert(breath.max()-breath.min()>175 and contact==1 and last==1)
	assert(s.resting.is_empty())
	return stats

func key(k):
	var e=InputEventKey.new()
	e.pressed=true
	e.keycode=k
	game._input(e)

func run():
	var a=replay(0)
	assert(replay(1)==a)
	replay(2)
	print("PASS 242 steps, camera-independent results, companion response and interrupted pause")
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.sound=false
	if game.menu:key(KEY_B)
	if not game.street.companion_view:key(KEY_F4)
	var d=game.street
	assert(d.companion_view and d.wide)
	for i in 68:game._process(.1)
	assert(game.f.ranks.companion==d.squads[0].people[7] and d.actor()==d.squads[0].people[11])
	key(KEY_SPACE)
	var tick=game.s.tick
	for i in 4:game._process(.1)
	assert(tick==game.s.tick)
	key(KEY_F4)
	assert(d.auto_view and not d.companion_view and not game.f.ranks.companion)
	key(KEY_F4)
	assert(d.companion_view)
	key(KEY_1)
	assert(not d.auto_view and not d.companion_view and not game.f.ranks.companion)
	key(KEY_F4)
	key(KEY_ENTER)
	assert(d.auto_view and not d.companion_view)
	key(KEY_F4)
	key(KEY_R)
	assert(game.street.companion_view and game.street.wide and game.s.tick==0)
	key(KEY_B)
	assert(not game.street.companion_view)
	print("PASS F4, pause, manual selection, Enter, replay, wide")
	key(KEY_ESCAPE)
	var s=Match.new()
	s.start(Match.LAB,300,0,3126)
	s.editing=false
	var u=s.units[0]
	var m=u.people[0]
	m.lost=true
	m.hit_tick=s.tick
	m.fall=s.tick+13
	Reaction.event(s,u,m,true)
	for j in 17:s.step()
	assert(s.resting.size()==1 and m.down>.999)
	var r=game.f.ranks
	r.subject=null
	r.companion=null
	r.sync(s,.5,-1.,m.at,.001,4.)
	var ic=0
	for batch in r.ranks:ic+=batch.visible_instance_count
	assert(ic==1)
	s.tick=449
	s.step()
	assert(s.resting.is_empty())
	r.sync(s,.5,-1.,m.at,.001,4.)
	for batch in r.ranks:assert(batch.visible_instance_count==0)
	# Exercise a real recovery transition independently of an encounter outcome.
	var p=u.people[1]
	p.down=1.
	p.wounded=8.
	p.hp=.772
	p.treated=true
	u.hurt=1
	s.recover(u)
	assert(p.wounded==0. and not p.lost)
	s.follow(u,p,1)
	assert(p.rise_tick==s.tick and encoded(p,s.tick)[51]==255)
	print("PASS retained pose, expiry and recovery")
	game.silence()
	await process_frame
	await create_timer(.55).timeout
	game.queue_free()
	await process_frame
	await create_timer(.2).timeout
	quit()
