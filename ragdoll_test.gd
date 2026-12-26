extends SceneTree
## Live bullet resolution, environment collision, sleep and medical hand-off.
const Sim=preload("res://src/simulation.gd")
const Body=Sim.Ragdoll
const Flight=Sim.Contact.Landing.Flight
const Sight=preload("res://src/sight.gd")
const P=Vector2(-40.,-96.)
var s=Sim.new()
var u

func hit(i:int,position:Vector2,velocity:Vector2,pose:Vector2,zone:int,heading=.0):
	var m=u.people[i]
	m.at=position
	m.prev=m.at-velocity*s.STEP
	m.old_heading=heading
	m.heading=heading
	m.motion=Vector4(pose.x,pose.y,.0,.0)
	m.walking=Vector3(1. if velocity.length()>1. else 0.,.8 if velocity.length()>2. else 0.,.0)
	m.step_cycle=1.94
	m.previous_step=.98
	m.last_pace=velocity.length()
	m.speed=m.last_pace
	m.wound_zone=zone
	m.wound_side=1
	m.notice_origin=m.at+Vector2.from_angle(heading)*52.
	m.notice_until=s.tick+8
	var path=Flight.new()
	path.lead=.04
	path.duration=.18
	path.surface=Sim.Contact.Landing.ACTOR
	s.apply_pressure(u,m,4.0,false,.47,false,.0,false,path)
	assert(m.body!=null and (m.lost or m.wounded>0.))
	assert(m.body.struck==[Body.CHEST,Body.RIGHT_ELBOW,Body.RIGHT_KNEE,Body.RIGHT_SHOULDER][zone])
	return m

func check_hips(b,pose:PackedVector3Array):
	var center=pose[Body.PELVIS]
	var spine=(pose[Body.SHOULDER]+pose[Body.RIGHT_SHOULDER])*.5-center
	var side=(pose[Body.RIGHT_SHOULDER]-pose[Body.SHOULDER]).slide(spine.normalized()).normalized()
	# A rigid-looking set of bone lengths can still put a foot next to
	# the helmet. Test the pose in the body frame even when lying sideways.
	for i in 2:
		var socket=center+side*((2.*i-1.)*.111*b.width)
		var hip=pose[Body.HIP+i]
		var thigh=(pose[Body.KNEE+i]-hip).normalized()
		assert(hip.distance_to(socket)<.05)
		assert(thigh.dot(spine.normalized())<.55)
		assert((pose[Body.ANKLE+i]-hip).dot(spine.normalized())<.46)

func settle(m,wall=null):
	var index=u.people.find(m)
	var b=m.body
	var count=0
	var rng=s.rng.state
	var links=b.links.duplicate()
	var last_y=b.x[Body.HEAD].y
	for tick in 30:
		s.events.clear()
		s.tick+=1
		s.follow(u,m,index)
		s.Pose.sample(s,u,m,index)
		for event in s.events:
			if event[0]=="drop":
				assert(b.hit_floor and event[2]==m.identity)
				assert(event[1].is_equal_approx(Vector2(b.landing_point.x,b.landing_point.z)))
				count+=1
		if tick==0:assert(b.steps==0 and count==0)
		# Sampling a paused, close-up or distant view cannot step physics.
		var frame=b.steps
		var end=b.at(Body.HEAD,1.)
		assert(end.is_equal_approx(b.x[Body.HEAD]))
		assert(b.at(Body.HEAD,.53).is_finite() and frame==b.steps)
		if b.steps==0:continue
		for pose in b.samples:
			check_hips(b,pose)
			if wall!=null:
				for pair in Body.SEGMENTS:
					assert(wall.intersects_segment(pose[pair[0]],pose[pair[1]])==null)
			for k in Body.COUNT:
				var p=pose[k]
				assert(p.is_finite() and p.y<last_y+.55)
				assert(p.y>=Sim.Works.ground(Vector2(p.x,p.z))+Body.RADIUS[k]-.025)
				if wall!=null:assert(not wall.has_point(p))
		if b.sleeping:break
	assert(b.sleeping and m.down==1. and s.rng.state==rng and count==1)
	assert(m.at.is_equal_approx(Vector2(b.x[0].x,b.x[0].z)))
	for link in links:
		var error=absf(b.x[int(link.x)].distance_to(b.x[int(link.y)])-link.z)
		assert(error<.095)
	var rest=b.x.duplicate()
	var here=m.at
	for i in 5:
		s.tick+=1
		s.events.clear()
		s.follow(u,m,index)
		assert(m.at==here and b.x==rest and s.events.is_empty())
	return m.at.distance_to(b.origin)

func field():
	s.start()
	s.tick=40
	u=s.groups[0][0]
	var run=Vector2(4.5,.0)
	var clear=.0
	for zone in 4:
		var runner=hit(zone,P,run,Vector2.ZERO,zone)
		var distance=settle(runner)
		assert(distance>1.4 and distance<3.5 and runner.body.contact_time<.7)
		if zone==0:clear=distance
	var standing=hit(4,P,Vector2.ZERO,Vector2.ZERO,0)
	var high=standing.body.x[Body.HEAD].y
	assert(settle(standing)<.96)
	var kneeling=hit(5,P,Vector2.ZERO,Vector2(1.,.0),0)
	var mid=kneeling.body.x[Body.HEAD].y
	settle(kneeling)
	var prone=hit(6,P,Vector2.ZERO,Vector2.ONE,0)
	assert(high>mid+.2 and mid>prone.body.x[Body.HEAD].y+.5)
	assert(settle(prone)<.45 and prone.body.contact_time<kneeling.body.contact_time)
	var r=Rect2(P+Vector2(1.54,-3.),Vector2(.45,6.))
	s.grenades.add(r,1.22,s.Grenades.STONE)
	var solid=AABB(Vector3(r.position.x,-1.,r.position.y),Vector3(.45,2.22,6.)).grow(-.004)
	var front=hit(7,P,run,Vector2.ZERO,0)
	var stopped=settle(front,solid)
	assert(stopped<clear-.65 and front.body.obstacle_mask&((1<<Body.STOCK)-1))
	var angled=hit(8,P,Vector2(5.78,1.4),Vector2.ZERO,1)
	settle(angled,solid)
	assert(angled.body.obstacle_contacts>0)
	var trench=hit(9,Vector2(-30.69,-19.6),Vector2.ZERO,Vector2(.554,.0),3,PI)
	settle(trench)
	assert(trench.body.x[Body.PELVIS].y<.0)
	# The standard firing slot leaves enough clearance that only the loose
	# rifle can reach the bags. Check a falling limb at the lip separately.
	var bags=hit(10,Vector2(-29.10,-10.3),Vector2.ZERO,Vector2(.554,.0),3,PI)
	settle(bags)
	assert(bags.body.obstacle_mask&((1<<Body.STOCK)-1) and bags.body.x[Body.PELVIS].y>.0)
	var soldier=hit(11,P,run,Vector2.ZERO,2)
	var before=s.tick
	var rng=s.rng.state
	s.winner=0
	while s.finish_falls(1./60.):pass
	assert(soldier.body.sleeping and s.tick==before and s.rng.state==rng)
	print("Physical poses, impulses, solid links, terrain, sleep and final shot PASS. Open %.2f m, wall %.2f m"%[clear,stopped])

func sandbag_weapon():
	# Reproduce the original shoulder hit independently. The release spin
	# depends on hit_tick, so it must not depend on prior bodies' sleep times.
	s=Sim.new()
	s.start()
	s.tick=283
	u=s.groups[0][0]
	var bags=hit(10,Vector2(-28.69,-10.3),Vector2.ZERO,Vector2(.554,.0),3,PI)
	settle(bags)
	assert(bags.body.obstacle_contacts>0 and bags.body.x[Body.PELVIS].y>.0)
	assert(bags.body.obstacle_mask&(1<<Body.BARREL))
	print("Released barrel against sandbags PASS")

func pickup():
	var m=null
	for person in u.people:
		if not person.lost:
			m=person
			break
	assert(m!=null)
	m.dragged=true
	m.job_spot=m.at+Vector2(1.,.0)
	for j in 5:
		s.tick+=1
		s.follow(u,m,u.people.find(m))
	m.dragged=false
	s.tick+=1
	s.follow(u,m,u.people.find(m))
	assert(m.at==m.job_spot and m.body==null)
	print("Medic owns the pickup location after the blend PASS")

func rotated():
	var r=Rect2(Vector2(-3.,-.5),Vector2(6.,1.))
	var house=Sight.House.new(r,.58)
	var box=Body.Collider.new([AABB(Vector3(-3.,-1.,-.5),Vector3(6.,9.,1.)),Sim.Grenades.HOUSE,house])
	var p=house.world*Vector3(2.,.8,.59)
	var correction=box.push(p,.16)
	assert(correction.is_equal_approx(house.world.basis*Vector3(.0,.0,.07)))
	assert(box.push(house.world*Vector3(-2.,.8,.88),.16)==Vector3.ZERO)
	print("Turned building collision PASS")

func weapons():
	s=Sim.new()
	s.start()
	s.tick=40
	u=s.groups[0][0]
	var low=INF
	var high=-INF
	var rolls={}
	for i in 8:
		var velocity=Vector2(3.4,.0) if i<4 else Vector2.ZERO
		var m=hit(i,P,velocity,Vector2(.0 if i<4 else .7,.0),i%4)
		var b=m.body
		var span=b.x[Body.BARREL].distance_to(b.x[Body.STOCK])
		settle(m)
		var axis=b.x[Body.BARREL]-b.x[Body.STOCK]
		var angle=atan2(axis.z,axis.x)
		low=minf(low,angle)
		high=maxf(high,angle)
		rolls[signf(sin(b.weapon_roll(1.)))]=true
		assert(is_equal_approx(b.weapon_roll(1.),b.roll))
		assert(absf(axis.length()-span)<.03)
		assert(b.x[Body.STOCK].y>=Body.RADIUS[Body.STOCK]-.001)
		assert(b.x[Body.BARREL].y>=Body.RADIUS[Body.BARREL]-.001)
	print("Weapon yaw range ",low," to ",high," roll sides ",rolls)
	assert(high-low>.55 and rolls.size()==2)
	print("Independent weapon spin, stable two-point contact and sleep PASS")

func _initialize():
	rotated()
	field()
	pickup()
	sandbag_weapon()
	weapons()
	quit()
