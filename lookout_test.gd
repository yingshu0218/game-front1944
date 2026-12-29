extends SceneTree
# Perception, head/shoulder follow and tiny weapon effects must not assign
# targets, change fire timing, reveal a hidden actor or consume combat RNG.
const S=preload("res://src/simulation.gd")
const W=S.Lookout
const L=S.Contact.Landing
const Brass=preload("res://src/brass.gd")
const O=Vector2(-40.,-51.)
class Ground:
	const TITLE="测试"
	const TARGET="区域"
	const SECTIONS=[]
	const ATTACK=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
	func ground(_p):return .0
	func terrain():return {"buildings":[],"turns":{},"trees":[],"shelter":[]}

func fixture(team,axis):
	var s=S.new(912,Ground.new())
	s.rng.seed=46
	s.tick=100
	var u=s.spawn(team,S.Roster.INF,O,0)
	s.groups[team].append(u)
	u.people.resize(3)
	u.pos=O
	u.contact=true
	for m in u.people:
		m.at=O+axis*m.number*3.
		m.prev=m.at
		m.heading=axis.angle()
		m.start_at=0
		m.settled=true
	s.refresh_numbers()
	s.contact_system.prepare(s)
	return s

func lane(s,u,axis,height,offset):
	var f=L.Flight.new()
	var a=O+axis*20.-axis.orthogonal()*offset
	var b=O-axis*8.-axis.orthogonal()*offset
	f.muzzle=Vector3(a.x,height,a.y)
	f.end=Vector3(b.x,height,b.y)
	f.rise=f.muzzle.lerp(f.end,.15)
	f.shoulder=f.muzzle.lerp(f.end,.85)
	f.up_to=.15
	f.split=.85
	f.duration=.24
	f.lead=.04
	f.surface=L.ACTOR
	return ["shot",a,b,1-u.team,0.,true,s.tick,0,1,4001,u.people[1].identity,Vector4(b.x,height,b.y,L.ACTOR),f,false]

func passing(team,axis,side):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[0]
	var w=m.lookout
	var state=s.rng.state
	var e=lane(s,u,axis,W.ear(s,m).y,.32*side)
	s.events.append(e)
	s.reflex.collect(s,0)
	assert(s.reflex.pending.is_empty() and s.reflex.later.is_empty())
	assert(w.scheduled>=103 and w.scheduled<=104)
	assert(u.people[1].lookout.scheduled<0)
	var due=w.scheduled
	while s.tick<due:
		w.step(s,u,m)
		assert(w.pose.z==.0)
		s.tick+=1
	w.step(s,u,m)
	assert(w.phase==W.PASSAGE and w.pose.w*side<-.4)
	var buf=PackedByteArray()
	buf.resize(4)
	w.write(buf,0,.5)
	assert(buf[2]>50 and (buf[3]-127)*side<0)
	# Repeated cues from alternating sides should hold a single snap.
	for i in 23:
		s.tick+=1
		if i%2==0:w.warn(s.tick,.87,side)
		w.step(s,u,m)
		assert(w.pose.w*side<-.3 and w.shocks==1)
	for i in 11:
		s.tick+=1
		w.step(s,u,m)
	assert(w.phase==W.RECOVER and w.pose.x*side>.1)
	assert(s.rng.state==state and m.pressure.value==0. and m.mark<0 and not m.aim_at.is_finite())
	m.wounded=1.
	w.step(s,u,m)
	assert(w.pose==Vector4.ZERO and w.phase==W.QUIET)

func selective(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[0]
	var e=lane(s,u,axis,1.79,.37)
	var w=m.lookout
	var f=e[12]
	# With the endpoints at head height the middle still sails overhead.
	f.rise.y+=2.
	f.shoulder.y+=2.
	assert(is_equal_approx(f.closest_time(f.at(.96)),.96))
	assert(is_equal_approx(f.closest_time(f.at(.07)),.07))
	W.hear_round(s,e)
	assert(w.scheduled<0)
	f.rise.y-=2.
	f.shoulder.y-=2.
	m.motion.y=1.
	W.hear_round(s,e)
	assert(w.scheduled<0)
	f.muzzle.y=.42
	f.rise.y=.42
	f.shoulder.y=.42
	f.end.y=.42
	e[3]=team
	W.hear_round(s,e)
	assert(w.scheduled<0)
	e[3]=1-team
	W.hear_round(s,e)
	assert(w.scheduled>0)
	m.hand=1
	w.step(s,u,m)
	assert(w.scheduled<0 and w.pose==Vector4.ZERO)
	m.hand=0
	var center=O-axis.orthogonal()*.21
	var size=axis.abs()*3.+axis.orthogonal().abs()*.075
	s.sight.add(Rect2(center-size*.5,size))
	W.hear_round(s,e)
	assert(w.scheduled<0)

func glance(team,axis):
	var s=fixture(team,axis)
	var u=s.units[0]
	var m=u.people[0]
	var w=m.lookout
	m.motion.y=1.
	var runner=u.people[1]
	runner.at=O+axis*1.6-axis.orthogonal()*1.35
	runner.prev=runner.at-axis*.4
	w.next_check=s.tick
	w.step(s,u,m)
	assert(w.phase==W.FOOTSTEPS and w.pose.x>.2 and w.pose.y==.0)
	s.tick+=1
	w.step(s,u,m)
	assert(w.pose.x>w.pose.y and w.pose.y>.0)
	m.lift=1.
	s.tick+=1
	w.step(s,u,m)
	assert(w.phase==W.QUIET and w.pose.x<.2 and w.pose.y==.0)
	s.sight.add(Rect2((O+runner.at)*.5-Vector2.ONE*.28,Vector2.ONE*.56))
	m.lift=.0
	w.look(s,u,m)
	assert(w.phase==W.SECTOR)
	assert(m.at==O and m.heading==axis.angle() and m.mark<0)

func extraction():
	var s=fixture(1,Vector2.RIGHT)
	var u=s.units[0]
	var m=u.people[1]
	var e=lane(s,u,Vector2.RIGHT,1.6,.1)
	e[9]=m.identity
	e[7]=S.Roster.LONG
	var shell=Brass.new()
	var state=s.rng.state
	shell.shot(e,10.,s)
	assert(shell.live.is_empty() and shell.waiting.has(m.identity))
	shell.action(["cycle",m.at,m.identity,104,false],s,true)
	shell.action(["cycle",m.at,m.identity,109,true],s,true)
	assert(shell.live.size()==1)
	assert(shell.live[0].born==10.4)
	shell.shot(e,12.,s)
	shell.action(["reload",m.at,m.identity,124,m.kit,false],s,false)
	assert(shell.live.size()==1 and shell.waiting.is_empty())
	shell.shot(e,14.,s)
	shell.action(["reload",m.at,m.identity,144,m.kit,false],s,true)
	assert(shell.live.size()==2)
	for kit in S.Roster.BAG:
		if kit==S.Roster.LONG:continue
		e[7]=kit
		shell.shot(e,16.,s)
		var c=shell.live.back()
		var rest=shell.pose(c,1.4,s.site)
		assert(c.port.distance_to(e[12].muzzle)>.36)
		assert(is_equal_approx(rest.origin.y,.012) and absf(rest.basis.y.y)<.0001)
		assert(rest==shell.pose(c,1.4,s.site))
		assert((c.speed<0)==(kit in [S.Roster.SUPPORT,S.Roster.US_SUPPORT]))
	for i in Brass.LIMIT:shell.shot(e,17.,s)
	assert(shell.live.size()==Brass.LIMIT and state==s.rng.state)
	shell.reset()
	assert(shell.live.is_empty() and shell.waiting.is_empty())

class ListenView:
	var yaw=.0
	var focus=Vector2(7.,0.)
	func listener():return Vector3(.0,2.,.0)

class Mixer extends "res://src/field_audio.gd":
	var played=[]
	func emit(_fore,_clip,volume,_pitch,pan,_reflection=false,_gun=-1,_period=.0,_step=0):
		played.append([volume,pan])
		return null

func hearing():
	var view=ListenView.new()
	var audio=Mixer.new()
	var f=L.Flight.new()
	f.muzzle=Vector3(0.,2.,-30.)
	f.end=Vector3(0.,2.,30.)
	audio.flyby(view,1.,f,Vector3(.4,2.,.0))
	audio.flyby(view,1.05,f,Vector3(.4,2.,.0))
	assert(audio.played.size()==1 and audio.played[0][1]>.0)
	view.yaw=PI
	audio.flyby(view,1.3,f,Vector3(.4,4.,.0))
	assert(audio.played[1][1]<.0 and audio.played[1][0]<audio.played[0][0])

func _initialize():
	for team in 2:
		for axis in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
			for side in [1.,-1.]:passing(team,axis,side)
			selective(team,axis)
			glance(team,axis)
	extraction()
	hearing()
	print("Local passing rounds, prone watch, sustained fire and spent casings PASS")
	quit()
