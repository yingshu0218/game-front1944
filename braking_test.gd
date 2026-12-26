extends SceneTree
## Sample the normal 10 Hz pose clock without rendering. No match position,
## firing timer or RNG state should be changed by a braking or stance sample.
const Sim=preload("res://src/simulation.gd")
const Inertia=preload("res://src/inertia.gd")
var s=Sim.new()
var u

func stance(m,post:int):
	u.stance=post
	m.preference=post
	m.pending_stance=post

func actor(index:int,phase:float):
	var m=u.people[index]
	s.behavior.release(m)
	m.at=Vector2(-87.,-33.)
	m.crouch=.0
	m.action=s.ShotPose.new()
	m.motion=Vector4.ZERO
	m.step_cycle=phase
	m.heading=.0
	m.aim_at=m.at+Vector2(45.,0.)
	m.lift=.0
	m.mark=-1
	m.watching=-1
	stance(m,s.Pose.TALL)
	return m

func step_pose(m,pace:float,path:float=.0,look:float=.0):
	s.tick+=1
	s.age+=.1
	m.prev=m.at
	m.old_heading=m.heading
	m.at+=Vector2.from_angle(path)*pace*.1
	m.heading=look
	m.face=look
	var position=m.at
	var memory=m.brake_side
	var entropy=s.rng.state
	var fired=m.fired
	s.Pose.sample(s,u,m,m.number)
	assert(m.at==position and fired==m.fired and entropy==s.rng.state)
	assert(m.previous_brake_side==memory)
	assert(m.stance_transfer.is_finite() and m.impulse.is_finite())

func run_in(m):
	for i in 13:step_pose(m,4.78)
	assert(m.impulse.y<.001 and m.brake_side==.0 and m.entry_speed>4.7)

func test_stop(m):
	run_in(m)
	step_pose(m,3.66)
	var lead=m.brake_side
	assert(absf(lead)==1. and m.impulse.y>.45)
	step_pose(m,1.88)
	assert(m.impulse.y>.8 and m.follow.x<-.13)
	step_pose(m,.53)
	step_pose(m,.0)
	var sole=m.rest_r if lead>0. else m.rest_l
	assert(sole.w==0. and sole.x>m.at.x+.19)
	for i in 4:
		step_pose(m,.0)
		assert(m.brake_side==lead)
		assert((m.rest_r if lead>0. else m.rest_l)==sole)
	for i in 20:step_pose(m,.0)
	assert(m.entry_speed==.0 and m.brake_side==.0 and m.settle==1.)
	assert(m.impulse.y<.002 and absf(m.follow.x)<.002)
	return lead

func test_drop(m,running:bool):
	if running:
		run_in(m)
		step_pose(m,3.66)
	var lead=m.brake_side
	stance(m,s.Pose.GROUND)
	step_pose(m,1.88 if running else .0)
	step_pose(m,.53 if running else .0)
	for i in 5:step_pose(m,.0)
	var strength=m.stance_transfer.y
	assert(m.motion.y>.15)
	if running:
		assert(strength>.35 and m.stance_transfer.x==lead)
	else:
		assert(strength==.0)
	for i in 12:step_pose(m,.0)
	assert(m.motion.y>.99 and m.stance_transfer.y==strength)
	assert(m.impulse.y<.002 and m.entry_speed==.0)
	if running:assert(m.stance_transfer.x==lead)
	return strength

func test_bend(m):
	run_in(m)
	step_pose(m,4.78,.0,.61)
	assert(absf(m.impulse.z)<.001 and m.follow.y>.3)
	step_pose(m,4.78,.36,.61)
	assert(m.impulse.z>.4)
	step_pose(m,4.78,.72,.72)
	assert(m.impulse.z>.7)
	for i in 11:step_pose(m,4.78,.72,.72)
	assert(absf(m.impulse.z)<.001)
	step_pose(m,2.4,.72,.72)
	step_pose(m,4.78,.72,.72)
	assert(m.brake_side==.0)
	assert(Inertia.bend(Vector4.ZERO,m.travel_sample)==.0)
	var a=Vector4(.38,.0,.0,.13)
	var b=Vector4(.33,-.12,.0,.13)
	assert(Inertia.bend(a,b)<-.6 and is_equal_approx(Inertia.bend(a,b),-Inertia.bend(b,a)))
	Inertia.approach(m,4.78,false)
	assert(m.entry_speed==.0 and m.brake_side==.0)

func _initialize():
	s.start(194407)
	u=s.groups[0][1]
	var left=test_stop(actor(8,.35))
	var right=test_stop(actor(7,.35+PI))
	assert(left==-right)
	var fast=test_drop(actor(9,.35),true)
	var slow=test_drop(actor(6,.35),false)
	test_bend(actor(5,.35))
	print("Brake, carry, drop and path turn PASS: ",left," / ",right," entry ",fast," / ",slow)
	quit()
