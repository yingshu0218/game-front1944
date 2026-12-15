extends SceneTree
# Exercise the real 10 Hz sim and material data, including the end of a rescue.
const Match=preload("res://src/simulation.gd")
const Study=preload("res://src/field_study.gd")

func pose(s,m):
	var b=PackedByteArray()
	b.resize(60)
	s.Reactions.write_pose(b,0,m,m.at,m.heading,s.tick-.5,m.down,21,1.14)
	s.Response.write(b,0,m,.5)
	return b

func exercise(n):
	var s=Match.new()
	s.start(Match.LAB,300,0,194407)
	var d=Study.new()
	d.setup(s,n)
	var m=d.actor
	var steps=0
	var drops=0
	var breath={}
	var helped=false
	var up=false
	var limped=false
	var start=Vector2.ZERO
	var last=.0
	for i in d.SPAN[n]:
		d.advance(s)
		for e in s.events:
			if e[0]=="drop":drops+=1
		s.events.clear()
		var b=pose(s,m)
		if i<d.CUES[n]:
			if b[58]>48 and m.speed>.3:limped=true
			continue
		if m.down>=1.:steps+=1
		if steps>1 and n!=8:assert(m.down==1.)
		if not up and m.rise_tick<0:assert(m.down>=last)
		assert(absf(m.down-last)<.25)
		last=m.down
		assert(b[56]==d.FORMS[n] and b[57] in [0,255])
		if m.down==1.:
			if m.lost:assert(b[48]==0 and b[49]==0 and b[55]==0)
			else:
				assert(b[55]>220)
				breath[b[48]]=1
		if m.attended and d.friend and pose(s,d.friend)[50]>160:helped=true
		if not up and b[51]==255:
			up=true
			start=m.at
	assert(steps>=7 and drops==1)
	if n==7:assert(limped)
	if n==8:
		assert(up and helped and s.rescued[0]==1)
		assert(m.hp>.6 and m.down==.0 and m.at.distance_to(start)>.6)
	elif n%2==0:assert(breath.size()>=4)
	else:assert(m.lost and s.fallen[1]==1)
	print("study ",n+1," ",m.collapse," drop ",drops," breath ",breath.size()," helped ",helped," rise ",m.rise_tick)

func traffic_check():
	var s=Match.new()
	s.start(Match.LAB,300,0,1944)
	var u=s.units[0]
	var m=u.people[0]
	var b=u.people[1]
	for other in u.people:other.at=Vector2(10.,-95.)
	b.wounded=12.
	b.down=1.
	b.heading=.0
	b.at=Vector2(.0,-95.)
	b.impact_pose=Vector4(0,0,0,1)
	m.speed=3.
	m.arrival_gap=30.
	var p=s.traffic
	for task in 3:
		m.prev=Vector2(-1.65,-95.)
		m.at=Vector2(-1.35,-95.)
		m.hand=1 if task==1 else 0
		if task==2:m.arrival_gap=.1
		p.begin(s)
		p.note_body(b)
		p.admit(s,u,m)
		p.solve(s)
		assert((absf(m.at.y+95.)>.01)==(task==0))
	s.Reactions.event(s,u,b)
	assert(m.check_until>s.tick and m.look_at_point==b.at)
	s.behavior.reset_unit(u,s.tick)
	assert(m.check_until<0)
	var choices={}
	var mirror={}
	var a=s.Response.observe(u,m,0,0)
	var held=0
	m.at=Vector2(.0,-95.)
	m.heading=.0
	for i in 112:
		var angle=s.Response.observe(u,m,0,i)
		if is_equal_approx(a,angle):held+=1
		a=angle
		m.hit_tick=i
		m.speed=4. if i>=54 and i<86 else .0
		m.motion.y=1. if i>=86 else .0
		m.step_cycle=i*.61
		s.Response.begin(s,u,m,0)
		choices[m.collapse]=true
		mirror[m.weight_side]=true
		if i>=86:assert(m.collapse==s.Response.Shape.ELBOW)
	assert(choices.size()==8 and mirror.size()==2 and held>60)
	print("Live selection, held gaze, clearance, care & manual interrupt PASS")

func _initialize():
	for i in 9:exercise(i)
	traffic_check()
	print("Infantry reactions PASS")
	quit()
