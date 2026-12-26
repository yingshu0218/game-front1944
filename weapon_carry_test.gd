extends SceneTree
# Same inputs feed both view scales, even after a camera switch or regroup.
const Match=preload("res://src/simulation.gd")
const Carry=preload("res://src/weapon_carry.gd")
const Roster=preload("res://src/roster.gd")
const Ranks=preload("res://src/ranks.gd")
var s=Match.new()
var u

func _initialize():
	verify.call_deferred()

func advance(m,pace:float,ticks:int):
	var seed0=s.rng.state
	var firing=[m.mark,m.watching,m.fired,m.lift,m.ammo,m.refill_left,m.bolt]
	for tick in ticks:
		s.tick+=1
		m.prev=m.at
		m.at+=Vector2.RIGHT*pace*.1
		var point=m.at
		var last=m.weapon_hold
		Carry.sample(s,u,m,pace,false)
		assert(point==m.at and m.previous_hold==last)
		var total=.0
		for k in 4:
			assert(m.weapon_hold[k]>=.0 and m.weapon_hold[k]<=1.)
			total+=m.weapon_hold[k]
		assert(total<=1.00001 and m.weapon_hold.is_finite())
		assert(s.rng.state==seed0 and firing==[m.mark,m.watching,m.fired,m.lift,m.ammo,m.refill_left,m.bolt])

func check_kit(kit:int):
	var m=Match.Trooper.new()
	m.identity=24
	m.load_pose.w=1.
	m.kit=kit
	m.ammo=s.Gear.CAPACITY[kit]
	u.contact=false
	u.alert=0
	advance(m,4.2,12)
	if kit==Roster.BAG:
		assert(m.weapon_hold==Vector4.ZERO)
		return
	var initial=Carry.TRAIL if kit in [Roster.SEMI,Roster.LONG] else Carry.PORT
	assert(m.weapon_hold[initial]>.96)
	var same=Carry.trail_runner(m)
	m.number=3
	m.home=2
	assert(Carry.trail_runner(m)==same)
	# A one-frame traffic adjustment must not snap back to idle.
	advance(m,.0,1)
	assert(m.weapon_hold[initial]>.38)
	u.contact=true
	m.relay_role=Match.Relay.TRAVEL
	m.relay_point=m.at+Vector2(7.,.1)
	advance(m,4.1,7)
	assert(m.weapon_hold.z>.9 and m.weapon_hold.w<.05)
	advance(m,4.1,7)
	assert(m.weapon_hold.y>.94)
	m.relay_role=Match.Relay.FREE
	m.pressure.value=Match.Suppression.ALERT
	advance(m,3.8,10)
	assert(m.weapon_hold.z>.97)
	m.pressure.clear()
	m.watching=3
	advance(m,2.,10)
	assert(m.weapon_hold.y>.97)
	m.passing=.62
	advance(m,1.8,9)
	assert(m.weapon_hold.z>.96)
	m.passing=.0
	m.watching=-1
	m.seat=0
	m.at=s.behavior.spots[0]-Vector2(3.2,.0)
	advance(m,3.6,6)
	assert(m.weapon_hold.y>.93)
	m.seat=-1
	advance(m,.0,18)
	assert(m.weapon_hold==Vector4.ZERO)
	for pair in [["hand",2],["cast",{}],["bolt",5],["refilling",true],["guard",.55],["gesture",.5],["vault",{}],["work_pose",1.]]:
		var before=m.get(pair[0])
		advance(m,3.,9)
		assert(m.weapon_hold!=Vector4.ZERO)
		m.set(pair[0],pair[1])
		advance(m,3.,1)
		assert(m.weapon_hold==Vector4.ZERO)
		m.set(pair[0],before)
	m.motion.y=.7
	advance(m,3.,2)
	assert(m.weapon_hold==Vector4.ZERO)
	m.motion.y=.0
	m.previous_hold=Vector4.ZERO
	m.weapon_hold=Vector4(1.,.0,.0,.0)
	Carry.sample(s,u,m,.0,true)
	assert(m.weapon_hold==Vector4.ZERO and m.previous_hold.x==1.)

func verify():
	s.start(194407)
	u=s.units[0]
	for k in range(Roster.BAG+1):check_kit(k)
	var m=u.people[0]
	m.previous_hold=Vector4(.0,.0,.0,1.)
	m.weapon_hold=Vector4(.0,.3,.7,.0)
	var view=Ranks.new()
	root.add_child(view)
	for small in [true,false,true]:
		view.set_compact(small)
		for a in [.0,.25,.5,.75,1.]:
			view.sync(s,a,-1.,Vector2.ZERO,320.,.0 if small else 295.)
			var want=m.previous_hold.lerp(m.weapon_hold,a)
			for k in 4:
				assert(absf(view.pixels[120+k]/255.-want[k])<.0021)
	view.queue_free()
	await process_frame
	print("Eight weapons, unarmed, trail grip, cover, interruptions and both palette scales PASS")
	quit()
