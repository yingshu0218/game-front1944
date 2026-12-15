extends SceneTree
const Match=preload("res://src/simulation.gd")
var s
var a
var b
var one
var two
func fixture(distance=75.,kind=0):
	s=Match.new()
	s.start(1,300,0,3193)
	# Isolate contact boundaries from autonomous changes to the chosen distance.
	s.behavior.bins.clear()
	s.units.clear()
	for v in s.fleet.cars:
		if v.kind>=2:s.fleet.armor.take_out(s,v,true)
		v.auto=false
	a=s.spawn(0,kind,Vector2(-40.,-95.),1)
	b=s.spawn(1,2,Vector2(-40.+distance,-95.),1)
	for u in s.units:
		u.auto=false
		for i in u.people.size():
			var m=u.people[i]
			m.at=u.pos
			m.prev=m.at
			m.slot=Vector2.ZERO
			m.lost=i!=0
			m.next_scan=0
	one=a.people[0]
	two=b.people[0]
	s.refresh_numbers()

func travel(u,p):
	u.pos=p
	u.dest=p
	for m in u.people:m.at=p

func advance(n):
	for i in n:s.step()

func _initialize():
	fixture(96.03)
	advance(40)
	assert(s.contact_system.rounds[0]==0 and two.hp==1.)
	fixture(96.)
	advance(14)
	assert(s.contact_system.rounds[0]>0 and s.contact_system.rounds[1]==0)
	assert(s.contact_system.falloff(12.,96.)>s.contact_system.falloff(71.,96.))
	fixture(68.1,1)
	advance(40)
	assert(s.contact_system.rounds[0]==0)
	fixture(68.,1)
	advance(14)
	assert(s.contact_system.rounds[0]==1)
	print("PASS exact limits, support exemption, distance weighting")
	fixture(70.)
	advance(4)
	assert(one.mark>=0 and one.lift>.85 and one.fired<0)
	travel(b,Vector2(61.,-95.))
	advance(21)
	assert(one.mark==-1 and one.lift==0 and s.contact_system.rounds[0]==0 and s.contact_system.interrupted>0)
	fixture(75.)
	advance(4)
	s.sight.add(Rect2(-5.,-97.,2.,4.))
	advance(50)
	assert(s.contact_system.rounds==[0,0] and two.hp==1.)
	assert(s.sight.clip(one.at,two.at).is_equal_approx(Vector2(-5.,-95.)))
	assert(s.sight.clip(two.at,one.at).is_equal_approx(Vector2(-3.,-95.)))
	fixture(70.)
	travel(a,Vector2(-2.,-13.))
	travel(b,Vector2(18.,-13.))
	assert(not s.sight.clear(one.at,two.at))
	advance(38)
	assert(s.contact_system.rounds[0]==0)
	print("PASS break contact on exit, new facilities, map building and HUD clipping")
	fixture(99.)
	a.pos=Vector2(-40.,-95.)
	one.slot=Vector2(4.,0.)
	one.at+=one.slot
	advance(16)
	assert(s.contact_system.rounds[0]>0)
	fixture(92.)
	one.slot=Vector2(-6.,0.)
	one.at+=one.slot
	advance(33)
	assert(s.contact_system.rounds[0]==0)
	fixture()
	advance(4)
	b.aboard=true
	advance(21)
	assert(s.contact_system.rounds[0]==0)
	fixture()
	advance(4)
	if a.kind!=2:
		var reserve=s.spawn(0,2,Vector2(-105.,-84.),0)
		reserve.auto=false
	one.wounded=16.
	one.hp=0.
	s.refresh_numbers()
	advance(16)
	assert(s.contact_system.rounds[0]==0 and one.down>.95)
	fixture()
	s.command([a],"dig")
	advance(17)
	assert(one.work_kind==2 and one.work_pose>.8 and s.contact_system.rounds[0]==0)
	fixture()
	s.move([a],Vector2(-17.,-95.))
	advance(20)
	assert(one.at.x>-36. and one.stride>.35 and s.contact_system.rounds[0]>0 and one.tracking_step)
	fixture(50.,2)
	var medic=a.people[1]
	medic.lost=false
	medic.slot=Vector2(1.3,0.)
	medic.at=a.pos+medic.slot
	if a.kind!=2:
		var reserve=s.spawn(0,2,Vector2(-105.,-84.),0)
		reserve.auto=false
	one.wounded=16.
	one.hp=0.
	s.refresh_numbers()
	advance(11)
	assert(medic.work_pose>.9 and medic.work_kind==1 and one.down>.9)
	advance(40)
	assert(one.wounded==0 and one.down<.2 and s.rescued[0]==1 and s.contact_system.rounds==[0,0])
	print("PASS individual positions, movement, mounted, down, dig, treatment and recovery")
	fixture(77.,2)
	var v=s.fleet.car(0,4)
	s.fleet.armor.activate(s,v,one.at)
	v.auto=false
	v.cool=0.
	s.sight.add(Rect2(-10.,-99.,2.,8.))
	advance(30)
	assert(s.contact_system.car_rounds[0]==0)
	travel(b,Vector2(-21.,-95.))
	advance(30)
	assert(s.contact_system.car_rounds[0]>0)
	print("PASS vehicle uses same occlusion")
	var total=0
	var jobs=0
	for team in 2:
		s=Match.new()
		s.start(1,500,team,194407+team)
		for i in 570:
			s.step()
			for e in s.events:
				if e[0] in ["shot","vehicle_shot"]:
					total+=1
					var d=e[1].distance_to(e[2])
					assert(d<=(96. if e[0]=="shot" else Match.Contact.DRIVE_REACH[e[4]])+.0001)
					if e[0]=="shot":assert(d+.0001>=Match.Contact.PERSONAL_SPACE)
					assert(s.sight.clear(e[1],e[2]))
			s.events.clear()
			if i%10==0:
				for u in s.units:
					for m in u.people:
						if m.work_pose>.85:jobs+=1
			assert(s.contact_system.hits[team]<=s.contact_system.rounds[team])
	assert(total>100 and jobs>10)
	print("CONTACT PASS events=",total," task_samples=",jobs)
	quit()
