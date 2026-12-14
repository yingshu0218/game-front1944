extends SceneTree
# Contact regression tests are independent of graphics and the frame rate.
const Match=preload("res://src/simulation.gd")
const Pose=preload("res://src/posture.gd")
const Feet=preload("res://src/footing.gd")
const Traces=preload("res://src/traces.gd")
var s
var u
var person
var locked=0
var worst=0.
func setup():
	s=Match.new()
	s.start(1,300,0,8141)
	u=s.units[0]
	person=u.people[4]
	person.at=Vector2(-30.,-20.)
	person.prev=person.at
	person.heading=0.
	person.old_heading=0.
	person.step_cycle=.16
	person.previous_step=.16
	u.stance=Pose.TALL
func step(distance,turn,sideways=.0):
	s.tick+=1
	person.old_heading=person.heading
	person.prev=person.at
	person.heading=wrapf(person.heading+turn,-PI,PI)
	person.at+=Vector2.from_angle(person.heading+sideways)*distance
	Pose.sample(s,u,person,4)
	assert(person.load_pose.is_finite() and person.load_pose.y>=0. and person.load_pose.y<=1.)
	for k in 6:
		var t=float(k)/6.
		var ang=lerp_angle(person.old_heading,person.heading,t)
		var phase=lerpf(person.previous_step,person.step_cycle,t)
		var p=person.prev.lerp(person.at,t)
		var run=person.previous_walk.lerp(person.walking,t).y
		for side in [-1,1]:
			var plant=person.right_plant if side>0 else person.left_plant
			var sample=Feet.anchor(plant,phase,side,run,p,ang,1.14)
			assert(sample.is_finite() and sample.w>=0. and sample.w<=1.)
			if sample.w>.999:
				var stored=Vector2(roundf(sample.x*169.),roundf(sample.y*169.))/169.
				var rendered=p+stored.rotated(ang)*1.14
				var error=rendered.distance_to(Vector2(plant.x,plant.y))
				worst=maxf(worst,error)
				assert(error<.005)
				locked+=1
func _initialize():
	setup()
	step(.39,0.)
	assert(person.load_pose.x>.3)
	for i in 60:step(.39,.012)
	var ex=person.load_pose.y
	assert(ex>.87 and person.load_pose.x<.01 and locked>180)
	step(0.,0.)
	assert(person.load_pose.x<-.33)
	for i in 85:step(0.,0.)
	assert(person.walking.x==0. and person.load_pose.y<.03 and absf(person.load_pose.x)<.01)
	assert(person.left_plant==Feet.NONE and person.right_plant==Feet.NONE)
	print("Start, stop, exertion and recovery PASS")
	for i in 24:step(.134,.0,PI*.5)
	assert(person.walking.z>.93)
	for i in 24:step(.134,.0,-PI*.5)
	assert(person.walking.z<-.93)
	for i in 32:step(.168,.32)
	assert(locked>360)
	person.wounded=16.
	step(.0,.0)
	assert(person.left_plant==Feet.NONE and person.right_plant==Feet.NONE)
	print("Turns, lateral steps and contact release PASS. Samples ",locked," max packed position error ",worst)
	var tr=Traces.new()
	root.add_child(tr)
	if not tr.is_node_ready():await tr.ready
	tr.begin(1.,Vector2.ZERO,4.,true)
	var plant=Vector4(.42,-.14,.91,1.)
	for j in 3:tr.new_print(7,plant,1.03,.86)
	tr.finish()
	assert(tr.steps==1 and tr.prints.size()==1)
	assert(tr.dirt.count(0)<tr.dirt.size())
	tr.begin(1.,Vector2.ZERO,4.,true)
	tr.finish()
	assert(tr.steps==1)
	tr.begin(3.,Vector2.ZERO,4.,true)
	tr.finish()
	assert(tr.prints.size()==1)
	assert(tr.dirt.count(0)==tr.dirt.size())
	tr.begin(8.,Vector2.ZERO,4.,true)
	tr.finish()
	assert(tr.prints.is_empty() and tr.batch.visible_instance_count==0)
	tr.begin(8.,Vector2.ZERO,36.,false)
	assert(not tr.visible)
	tr.reset()
	assert(tr.seen.is_empty() and tr.steps==0)
	tr.queue_free()
	print("Local grass recovery, single contact, pause, print retirement and LOD PASS")
	print("FOOTING PASS")
	quit()
