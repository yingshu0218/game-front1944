extends SceneTree
## Run from the repository root with Godot --headless --path game --script "$PWD/running_test.gd".
const Feet=preload("res://src/footing.gd")
const Sim=preload("res://src/simulation.gd")
var samples=0
var upper=.0

func sample_cycle(run:float,low:float,style:float):
	var span=Feet.stride_span(run,low)
	var support=Feet.contact_fraction(run)
	var air=Feet.flight(run)
	var first=Feet.track(.0,run,span,style)
	var last=Feet.track(1.,run,span,style)
	assert(first.is_equal_approx(last))
	var touch=span*support*(.5-.167*air)
	assert(absf(first.x-touch)<.00001)
	var delta=.0001
	# Contact is C1 across wrap and toe-off. A reversed boot would slide
	# forward at one of these joins, even if its two positions coincided.
	for r in [1.,support]:
		var before=Feet.track(r-delta,run,span,style)
		var after=Feet.track(fposmod(r+delta,1.),run,span,style)
		assert(absf((after.x-before.x)/(.0002)+span)<.014)
		assert(maxf(before.y,after.y)<.00001)
	var peak=.0
	var high=.0
	var previous=first
	for i in 401:
		var r=i/400.
		var p=Feet.track(r,run,span,style)
		var rocker=Feet.sole_roll(p.z,r,support)
		var edge=.204 if p.z<.0 else -.092
		var sole=rocker.y+p.y+edge*sin(p.z)-.102*cos(p.z)
		assert(p.is_finite() and p.distance_to(previous)<.033)
		assert(sole>=.00599)
		if r<=support:
			# Recover the world-space contact at whichever sole edge is loaded.
			var ground=p.x+rocker.x+edge*(cos(p.z)-1.)+.102*sin(p.z)+r*span
			assert(absf(ground-touch)<.00001 and absf(sole-.006)<.00001)
		if rocker.y+p.y>high:
			high=rocker.y+p.y
			peak=r
		if air>.999 and low==.0:
			# Check the actual reach used by the two-bone knee, including hip
			# rotation and weight transfer. A fully extended knee will pop.
			var phase=TAU*r
			var a=phase-PI*support
			var land=smoothstep(.08,.97,cos(2.*a+.49))
			var hx=.012-.012*sin(2.*a+.29)+.035*cos(phase-.15)
			var hy=.909-.016-(.027+.013*run)*cos(2.*a+.32)-.018-.015*run-.013*land-.014*cos(a)
			var hz=(.047-.023*run)*cos(a)+.109
			var foot=Vector3(p.x+rocker.x,p.y+rocker.y,Feet.lane(low,air))
			var length0=foot.distance_to(Vector3(hx,hy,hz))
			assert(length0<.444+.398)
			upper=maxf(upper,length0)
		previous=p
		samples+=1
	if air>.999:
		assert(peak>.46 and peak<.64 and high>.415)
		assert(Feet.track(peak,run,span,style).x<-.29)
		assert(Feet.track(.78,run,span,style).y>.092)
		assert(touch<span*support*.35)

func rise_into_run():
	var m=Sim.Trooper.new()
	m.previous_pose=Vector4(1.,.28,1.,.0)
	m.motion=Vector4(1.,.10,1.,.0)
	m.previous_walk=Vector3(1.,.6,.0)
	m.walking=Vector3(1.,.8,.0)
	m.previous_transfer=Vector4(1.,.5,1.,.38)
	m.stance_transfer=Vector4(1.,.5,1.,.84)
	var prev=1.
	for i in 11:
		var t=i*.1
		var pose=m.action.pose(m,t)
		assert(pose.x<=prev and prev-pose.x<.18)
		assert(is_equal_approx(pose.y,lerpf(.28,.10,t)))
		prev=pose.x
	assert(prev<.40 and m.motion.x==1.)
	m.motion.y=.0
	m.walking.y=1.
	m.stance_transfer.w=1.
	assert(is_equal_approx(m.action.pose(m,1.).x,.22))
	m.stance_transfer.w=.0
	assert(m.action.pose(m,1.).x==1.)
	print("Prone to moving crouch, no running on knees PASS")

func _initialize():
	rise_into_run()
	for run in [.0,.09,.16,.28,.4,.51,.56,.67,.8,.93,1.]:
		for low in [.0,1.]:
			for style in [.0,.5,1.]:
				sample_cycle(run,low,style)
	print("Boot contact, toe pivot, heel recovery, knee reach PASS. Samples ",samples," longest reach ",upper)
	quit()
