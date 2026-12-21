extends SceneTree
const Sim=preload("res://src/simulation.gd")
const Ranks=preload("res://src/ranks.gd")
const Shape=Sim.Response.Shape

# Use the live pressure and follow paths. Test several real postures with
# the same two endpoints, including a raised weapon on both knees.
func exercise(s,u,m,form:int):
	var i=u.people.find(m)
	m.preview_form=form
	m.lift=1.
	m.old_lift=1.
	m.mark=123
	m.watching=123
	m.sequence_left=3
	if form==Shape.ELBOW:
		m.motion=Vector4(1.,1.,0.,0.)
	elif form==Shape.KNEES:
		m.action.high.w=1.
	elif form in [Shape.REACH,Shape.TRIP]:
		m.walking=Vector3(1.,.9,.2)
		m.motion.z=1.
	var start=m.action.pose(m,1.)
	s.apply_pressure(u,m,4.,false)
	assert(m.lost or m.wounded>0.)
	assert(m.impact_fatal==m.lost and m.collapse==form and m.down==0.)
	assert(m.mark<0 and m.watching<0 and m.sequence_left==0)
	assert(is_equal_approx(m.impact_pose.x,start.x) and is_equal_approx(m.impact_pose.y,start.y))
	assert(m.impact_lift==1.)
	var duration=m.fall_ticks
	var to_contact=Sim.Response.contact_phase(m)*duration-m.hit_delay
	if form==Shape.ELBOW:assert(to_contact>=2.4 and to_contact<=3.3)
	elif form==Shape.KNEES:assert(to_contact>=3.3 and to_contact<=4.4)
	else:assert(to_contact>=4.1 and to_contact<=7.)
	assert(duration>=6 and duration<=13)
	if m.lost:assert(m.fall>s.tick+duration)
	var rng_before=s.rng.state
	var spot=m.at
	var facing=m.heading
	var published=0
	var first_notice=-1
	var clearance=-1
	var row=PackedByteArray()
	row.resize(Ranks.ROW_BYTES)
	for step in range(duration+5):
		s.events.clear()
		s.follow(u,m,i)
		Sim.Pose.sample(s,u,m,i)
		m.action.sample(s,u,m,i)
		if step==0 and form==Shape.KNEES:assert(m.action.high.w==1.)
		if step==1 and form==Shape.TRIP:assert(m.walking.x>.95 and m.motion.z>.95)
		assert(not m.action.firing and m.at==spot and m.heading==facing)
		assert(is_equal_approx(m.down,minf(1.,float(step)/duration)))
		assert(m.down>=m.old_pose.w and m.down-m.old_pose.w<=1./duration+.00001)
		if first_notice<0 and Sim.Response.support_lost(m,true):first_notice=step
		if clearance<0 and Sim.Response.support_lost(m):clearance=step
		if step==0:assert(Sim.Response.ground_pose(m,m.down)==Vector3.ZERO)
		for event in s.events:
			if event[0]=="drop":
				assert(event[2]==m.identity and m.down>.43 and m.down<.9)
				assert(first_notice>0 and first_notice<clearance and clearance<step)
				assert(event[1].distance_to(spot)<.95)
				published+=1
		for a in [.0,.25,.5,.75,1.]:
			var down=lerpf(m.old_pose.w,m.down,a)
			Sim.Reactions.write_pose(row,0,m,m.at,m.heading,s.tick-1.+a,down,m.identity,1.)
			Sim.Response.write(row,0,m,a)
			assert(row[56]==form+(8 if m.lost else 0))
			if m.lost or down<=.8:assert(row[55]==0)
			elif down==1.:assert(row[55]>0)
		s.tick+=1
	assert(published==1 and s.rng.state==rng_before)
	if m.lost:
		assert(s.Pose.label(u,m)=="阵亡")
		assert(s.resting.back().people[0]==m and m.fall<s.tick and m.down==1.)
	else:
		# Loss after a long wait must not restart the animation.
		var hit=m.fall_start
		m.wounded=.02
		s.refresh_numbers()
		s.recover(u)
		assert(m.lost and m.lost_at>hit and not m.impact_fatal)
		s.follow(u,m,i)
		assert(m.down==1. and m.fall_start==hit and m.collapse==form)
		for event in s.events:assert(event[0]!="drop")

func _initialize():
	var s=Sim.new()
	s.start()
	s.tick=24
	var u=s.groups[0][0]
	var kinds={}
	for form in 8:
		var m=u.people[form]
		exercise(s,u,m,form)
		kinds[m.impact_fatal]=true
	assert(kinds.size()==2)
	# A hit in the last simulation step still reaches the ground. No
	# extra medical, tactical or scoring tick is allowed behind the UI.
	var last=s.groups[1][0].people[0]
	s.apply_pressure(s.groups[1][0],last,4.,false)
	assert(not s.finish_falls(.1) and last.down==0.)
	var t=s.tick
	var rng_before=s.rng.state
	var score=s.score.duplicate()
	s.winner=0
	var frames=0
	while s.finish_falls(1./60.):
		frames+=1
		assert(frames<110 and last.down>0.)
	assert(last.down==1. and absf(frames-6*last.fall_ticks)<=1)
	assert(s.tick==t and s.score==score and s.rng.state==rng_before)
	print("Eight collapses, grip, landing, wound, final loss and end-of-match settle PASS")
	quit()
