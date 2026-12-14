extends SceneTree
const Match=preload("res://src/simulation.gd")
const Pose=preload("res://src/posture.gd")
var s
var u
var person

func fixture(team=0):
	s=Match.new()
	s.start(2,500,team,194407)
	s.units.clear()
	for v in s.fleet.cars:
		if v.kind>=2:s.fleet.armor.take_out(s,v,true)
		else:v.auto=false
	s.editing=false
	u=s.spawn(team,0,Vector2(-67.,10.),0)
	u.auto=false
	var far=s.spawn(1-team,2,Vector2(70.,-30.),1)
	far.auto=false
	person=u.people[0]
	s.refresh_numbers()

func advance(ticks):
	for j in ticks:
		s.step()
		s.events.clear()
		for m in u.people:
			assert(m.motion.is_finite() and m.walking.is_finite())
			assert(m.motion.x>=0. and m.motion.x<=1. and m.motion.y>=0. and m.motion.y<=1.)
			assert(m.step_cycle>=m.previous_step and m.step_cycle-m.previous_step<4.4)
			assert(absf(m.motion.y-m.previous_pose.y)<.22 or m.hand==2)

func _initialize():
	for i in 6:
		var close=load("res://assets/company/field_%d.res"%(i+6))
		var far=load("res://assets/company/field_%d.res"%i)
		assert(close.surface_get_array_len(0)>far.surface_get_array_len(0)*3)
		assert(close.get_aabb().size.y>1.8)
	print("Two densities for all six uniforms PASS")
	var by_style=[]
	for style in [Pose.TALL,Pose.LOW,Pose.GROUND]:
		fixture()
		u.stance=style
		s.move([u],Vector2(-39.,10.))
		advance(3)
		assert(u.people.any(func(m):return m.react_at!=person.react_at))
		advance(36)
		by_style.append(u.pos.x)
		if style==Pose.TALL:assert(person.walking.x>.4 and person.motion.y<.01)
		if style==Pose.LOW:assert(person.motion.z>.9 and person.motion.y<.01)
		if style==Pose.GROUND:assert(person.motion.y>.98 and person.walking.x>.3)
	assert(by_style[0]>by_style[1]+2. and by_style[1]>by_style[2]+2.)
	print("Staggered starts, pose interpolation and movement PASS ",by_style)
	s.command([u],"hold")
	advance(27)
	assert(person.motion.y>.99 and absf(person.gesture)<.01)
	u.stance=Pose.LOW
	advance(22)
	assert(person.motion.y==0. and person.motion.x>.89)
	u.stance=Pose.TALL
	advance(19)
	assert(person.motion.y==0. and person.motion.x==0.)
	s.command([u],"hold")
	advance(9)
	assert(person.gesture>.8)
	assert(u.people.filter(func(m):return m.gesture>.4).size()==1)
	advance(14)
	assert(person.gesture<=.1)
	print("Kneel, rise and individual gesture PASS")
	fixture(1)
	u.stance=Pose.GROUND
	advance(19)
	assert(person.motion.y>.99)
	s.command([u],"dig")
	advance(16)
	assert(person.motion.y==0. and person.work_pose>.9)
	person.wounded=16.
	person.hp=0.
	s.refresh_numbers()
	advance(7)
	assert(person.down>.6 and person.down<=1.)
	advance(4)
	assert(person.down>.99 and person.work_pose==0.)
	print("Work and injury override PASS")
	fixture()
	for m in u.people:m.nerve=.85
	s.behavior.shock(s,u,u.pos,.91)
	advance(13)
	assert(u.people.any(func(m):return m.motion.y>.82))
	advance(50)
	assert(u.people.all(func(m):return m.motion.y==0.))
	print("Automatic reaction and recovery PASS")
	print("MOTION PASS")
	quit()
