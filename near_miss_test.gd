extends SceneTree
var Patrol=load(get_script().resource_path.get_base_dir().path_join("encounter_fixture.gd"))
const Sim=preload("res://src/simulation.gd")
const R=Sim.Reflex
const L=R.Landing

# A normal objective and one unimpeded walker. No scenery within reach
# unless the test explicitly adds an indexed slot.
func fixture():
	var s=Sim.new()
	s.rng.seed=777
	var u=s.spawn(0,0,Vector2(-40.,-96.),0)
	var other=s.spawn(1,0,Vector2(110.,92.),0)
	other.auto=false
	for i in u.people.size():u.people[i].lost=i>0
	var m=u.people[0]
	m.at=u.pos
	m.prev=m.at
	m.slot=Vector2.ZERO
	m.nerve=1.
	s.refresh_numbers()
	s.behavior.bins.clear()
	assert(s.set_objective([u],Vector2(20.,-96.))==1)
	advance(s,11)
	assert(m.walking.x>.45 and u.mission!=null)
	return [s,u,m]

func advance(s,n):
	for i in n:
		s.step()
		s.events.clear()

# The intended endpoint is deliberately distant. Only the resolved
# endpoint should matter, even if the renderer immediately drains events.
func cue(s,m,offset,origin=20.,surface=L.FLOOR):
	var a=m.at+Vector2(origin,0.)
	var b=m.at+offset
	var k=s.events.size()
	s.events.append(["shot",a,Vector2(98.,91.),1,0,0,0,0,0,0,0,Vector4(b.x,.06,b.y,surface)])
	s.reflex.collect(s,k)
	s.events.clear()

func locality():
	var f=fixture()
	var s=f[0]
	var u=f[1]
	var m=f[2]
	var a=m.at+Vector2(10.,0.)
	var b=m.at+Vector2(.48,0.)
	var state=s.rng.state
	s.reflex.notice(s,a,b,u.team,false)
	s.reflex.notice(s,a,m.at+Vector2(3.,0.),1,false)
	assert(m.near_peak==0.)
	s.sight.add(Rect2(m.at+Vector2(.16,-2.),Vector2(.18,4.)))
	s.reflex.notice(s,a,b,1,true)
	assert(m.near_peak==0. and state==s.rng.state)
	m.hand=2
	s.reflex.notice(s,a,m.at,1,false)
	assert(m.near_peak==0.)
	m.hand=0
	cue(s,m,Vector2.ZERO,20.,L.ACTOR)
	assert(s.reflex.pending.is_empty())
	var p=m.at+Vector2(.0,.24)
	s.reflex.notice(s,p+Vector2(8.,0.),p-Vector2(7.,0.),1,false)
	assert(s.reflex.close_passes==1 and s.reflex.landings==0)
	advance(s,1)
	assert(m.evade==R.DUCK and m.flinch>.55)
	advance(s,2)
	assert(m.speed<.1 and m.motion.x>.38)
	advance(s,10)
	assert(m.evade==R.CLEAR and m.walking.x>.25 and m.hp==1.)
	print("Locality, occlusion, passing cue, stopping and recovery PASS")

func prone():
	var f=fixture()
	var s=f[0]
	var u=f[1]
	var m=f[2]
	var here=m.at
	var mission=u.mission
	cue(s,m,Vector2(.42,.08),75.)
	advance(s,1)
	assert(m.evade==R.CLEAR)
	advance(s,1)
	assert(m.evade==R.DROP and m.flinch>.8 and m.motion.y==.0)
	var started=m.evade_at
	var anchor=u.pos
	for i in 8:
		cue(s,m,Vector2(.1,.3))
		advance(s,1)
		assert(m.evade==R.DROP and m.evade_at==started and m.down==.0)
	assert(u.pos==anchor and m.motion.y>.92 and m.at.distance_to(here)<1.)
	var stopped=m.at
	s.route(u,u.dest,u.order,true)
	assert(m.evade==R.DROP and m.motion.y>.92)
	while s.tick<started+18:advance(s,1)
	assert(m.evade==R.RISE and m.motion.y<1.)
	for i in 17:
		advance(s,1)
		if i>6:assert(m.motion.y<.02)
	assert(s.reflex.counts[R.DROP]==1 and m.evade==R.CLEAR)
	assert(m.hp==1. and m.wounded==.0 and m.at.x>stopped.x+1.)
	assert(u.mission==mission)
	print("Delayed landing, single fall, rise, replan and objective recovery PASS")

func add_tree(s,p,away):
	var trunk=Rect2(p-away*1.12-Vector2.ONE*.4,Vector2.ONE*.8)
	s.behavior.add(s,p,"树旁",{},away,trunk)

func shelter():
	var f=fixture()
	var s=f[0]
	var u=f[1]
	var m=f[2]
	var at=m.at
	var goal=at+Vector2(.0,2.4)
	var b=s.behavior
	add_tree(s,at+Vector2(.0,1.),Vector2.RIGHT)
	add_tree(s,at-Vector2(.0,1.),Vector2.LEFT)
	var occupied=b.spots.size()-1
	b.taken[occupied]=true
	add_tree(s,goal,Vector2.LEFT)
	var slot=b.spots.size()-1
	cue(s,m,Vector2(.28,.0))
	advance(s,1)
	assert(m.evade==R.SEEK and m.seat==slot and b.taken.has(slot))
	for i in 23:
		advance(s,1)
		if m.evade==R.HIDE:break
	assert(m.evade==R.HIDE and m.settled and m.at.distance_to(goal)<.42)
	cue(s,m,Vector2(.35,.0))
	advance(s,3)
	assert(m.evade==R.HIDE and m.seat==slot and m.motion.x>.68)
	advance(s,20)
	assert(m.evade==R.CLEAR and m.seat!=slot and m.at.x>goal.x)
	assert(not b.taken.has(slot) and b.taken.has(occupied))
	# Releasing the post and accelerating out of the crouch are separate.
	advance(s,5)
	assert(m.evade==R.CLEAR and m.at.x>goal.x+1.)
	print("Only reachable, sheltered and vacant slots, then rejoin PASS")

func choices():
	var f=fixture()
	var s=f[0]
	var u=f[1]
	var m=f[2]
	var goal=m.at+Vector2(.0,2.1)
	add_tree(s,goal,Vector2.LEFT)
	var seat=s.behavior.spots.size()-1
	s.behavior.choose(s,u,m,m.at)
	assert(m.seat==seat)
	m.near_peak=1.
	s.reflex.prepare(s,u)
	assert(m.evade==R.TUCK and m.flinch>.8 and m.seat==seat)
	assert(m.strain==.0 and s.behavior.taken.has(seat))
	s.behavior.release(m)
	R.cancel(s.behavior,m)
	m.evade_next=s.tick
	s.behavior.bins.clear()
	for i in 4:
		cue(s,m,Vector2(.0,1.32))
		advance(s,1)
		if i==0:assert(m.evade==R.DUCK)
	assert(m.evade==R.DROP)
	m.job=1
	s.reflex.prepare(s,u)
	assert(m.evade==R.CLEAR and m.flinch==.0)
	print("Committed slot, repeated nearby cues, priority of aid PASS")

# Production event stream, real match. No injected landings, input or
# pose overrides throughout the encounter.
func field(seed_value:int):
	var s=Sim.new()
	Patrol.crossing(s,seed_value)
	var group=s.groups[0].slice(0,3)
	assert(s.set_objective(group,Sim.POSTS[0])==3)
	var resumed={}
	var moving={}
	var split=0
	var prone_frames=0
	# The first firing line now has shelter on both approaches. Sample
	# the following bounds too, keeping the same reaction and recovery
	# requirements. Never count frozen frames after the match ends.
	# Staggered bounds can bring the last close calls later in the fight.
	for i in ceili(Sim.FIGHT_TIME/Sim.STEP):
		if s.winner>=0:break
		advance(s,1)
		for u in s.units:
			if u.aboard or u.alive==0:continue
			var interrupted=0
			var walking=0
			for m in u.people:
				if m.lost or m.wounded>0.:continue
				if m.avoiding():
					interrupted+=1
					assert(m.fired!=s.tick and m.relay_role==Sim.Relay.FREE)
					if m.evade_at==s.tick and m.previous_walk.x>.55:moving[m]=true
					if m.evade==R.DROP and m.motion.y>.9:prone_frames+=1
				elif m.at.distance_squared_to(m.prev)>.015:
					walking+=1
					if moving.has(m):resumed[m]=true
			if interrupted>0 and walking>0:split+=1
		for u in group:assert(u.mission!=null and u.mission.center==Sim.POSTS[0])
	for kind in [R.TUCK,R.DUCK,R.DROP,R.SEEK,R.HIDE,R.RISE]:assert(s.reflex.counts[kind]>0)
	assert(s.reflex.close_passes>0 and s.reflex.landings>0)
	# Only people interrupted mid-stride can resume. A gunner holding
	# his position should not have to leave cover to satisfy this check.
	assert(moving.size()*4>=s.initial[0]+s.initial[1])
	assert(resumed.size()*5>=moving.size()*4)
	assert(split>50 and prone_frames>50)
	print("67 actors. Local responses ",s.reflex.counts,". Resumed movement ",resumed.size()," of ",moving.size()," shared squad steps ",split," PASS")
	return resumed.size()

func _initialize():
	locality()
	prone()
	shelter()
	choices()
	var first=field(194407)
	var second=field(194409)
	assert(first+second>30)
	quit()
