extends SceneTree
# Check the per-soldier animation clock, without a camera or a running battle.
const Sim=preload("res://src/simulation.gd")
const Inertia=preload("res://src/inertia.gd")

func sample(m,sit:float,ground:float,pace:float):
	var before:Vector4=m.stance_transfer
	m.previous_pose=m.motion
	m.motion=Vector4(sit,ground,1.,0.)
	Inertia.transfer(m,pace,false)
	assert(m.previous_transfer==before)
	var change:Vector4=m.stance_transfer
	assert(absf(change.x)<=1. and change.is_finite())
	for axis in [1,2,3]:
		assert(change[axis]>=0. and change[axis]<=1.)
	m.last_pace=pace

func check_entry(side:float):
	var m=Sim.Trooper.new()
	m.previous_step=.48 if side>0. else .48+PI
	sample(m,.13,.0,5.8)
	sample(m,.41,.0,5.8)
	assert(m.stance_transfer==Vector4(side,1.,0.,.92))
	# Opposite step and reversed heading must not exchange legs mid-dive.
	m.previous_step+=PI
	m.heading=PI
	sample(m,.68,.22,0.)
	sample(m,.96,.46,0.)
	sample(m,1.,.69,0.)
	assert(m.stance_transfer.x==side and m.stance_transfer.w==0.)
	# Abort the rise, settle, then move out of the kneel.
	sample(m,1.,.42,0.)
	var partial=m.stance_transfer.z
	assert(partial>0. and partial<1.)
	sample(m,1.,.63,0.)
	assert(m.stance_transfer.z<partial and m.stance_transfer.x==side)
	sample(m,1.,1.,0.)
	assert(m.stance_transfer==Vector4(side,1.,0.,0.))
	sample(m,1.,.81,0.)
	sample(m,1.,.58,0.)
	assert(m.stance_transfer==Vector4(side,1.,1.,0.))
	sample(m,1.,.21,1.3)
	sample(m,.82,0.,2.)
	assert(m.stance_transfer.x==side and m.stance_transfer.w>.4)
	sample(m,.13,0.,2.)
	assert(m.stance_transfer.x==0. and m.stance_transfer.y==0.)
	sample(m,.42,0.,2.)
	assert(m.stance_transfer.x==-side)
	var prev=m.stance_transfer
	Inertia.transfer(m,0.,true)
	assert(m.stance_transfer==Vector4.ZERO and m.previous_transfer==prev)

func _initialize():
	check_entry(1.)
	check_entry(-1.)
	var leads={}
	for id in 12:
		var m=Sim.Trooper.new()
		m.identity=id
		m.walking=Vector3(.53,0.,1.)
		sample(m,.26,0.,0.)
		var lead=m.stance_transfer.x
		leads[lead]=true
		for sit in [.52,.8,.75,.5,.23,.36,.59,.83,1.]:
			m.previous_step+=1.42
			sample(m,sit,0.,0.)
			assert(m.stance_transfer==Vector4(lead,0.,0.,0.))
	assert(leads.has(-1.) and leads.has(1.))
	print("Left and right strides, interrupted kneel, dive, press, pivot and release PASS")
	quit()
