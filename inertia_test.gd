extends SceneTree
# Continuity of the timeline before the GPU's two-bone solve.
const Match=preload("res://src/simulation.gd")
const Drill=preload("res://src/rehearsal.gd")
func _initialize():
	var s=Match.new()
	s.start(Match.LAB,300,0,194407)
	var sequence=Drill.new()
	sequence.setup(s)
	var m=sequence.actor
	var peak=Vector4.ZERO
	var jump=.0
	var old_at=m.at
	var old_stride=m.step_cycle
	var old_angle=m.heading
	var left_step=Vector2.ZERO
	var difference=.0
	var pauses=0
	var stages=[false,false,false,false,false]
	for i in Drill.LENGTH:
		sequence.advance(s)
		s.events.clear()
		assert(m.was_impulse.is_finite() and m.follow.is_finite())
		for j in 4:
			peak[j]=maxf(peak[j],absf(m.impulse[j]))
			assert(absf(m.impulse[j])<=1.00001 and absf(m.follow[j])<=1.00001)
		jump=maxf(jump,m.visible_at(.0).distance_to(old_at))
		assert(absf(angle_difference(m.visible_heading(.0),old_angle))<.0001)
		assert(absf(m.visible_stride(.0)-old_stride)<.0001)
		var prev=m.visible_stride(.0)
		for j in range(1,9):
			var phase=m.visible_stride(float(j)/8.)
			assert(phase>=prev-.00001)
			prev=phase
		# Equal derivatives on either side of the join, via a 2nd order
		# one-sided estimate. One unit of t is a 100 millisecond sample.
		var v0=(-3.*m.visible_at(.0)+4.*m.visible_at(.5)-m.visible_at(1.))
		var v1=3.*m.visible_at(1.)-4.*m.visible_at(.5)+m.visible_at(.0)
		difference=maxf(difference,v0.distance_to(left_step))
		left_step=v1
		old_at=m.visible_at(1.)
		old_stride=m.visible_stride(1.)
		old_angle=m.visible_heading(1.)
		if i<34 and m.walking.y>.7:stages[0]=true
		if i>34 and m.gesture>.8:stages[1]=true
		if i<61 and m.motion.x>.89:stages[2]=true
		if m.motion.y>.94 and i>77 and i<102:
			stages[3]=true
			if m.last_pace<.1 and m.old_travel.z>.01:
				assert(m.visible_stride(1.)>m.visible_stride(.0))
				pauses+=1
		if i>130 and m.motion.x<.1 and m.motion.y<.05 and m.walking.y>.5:stages[4]=true
	assert(not stages.has(false))
	assert(jump<.0001 and difference<.0002)
	assert(peak.x>.45 and peak.y>.35 and peak.w>.28 and pauses>0)
	print("PASS run, signal, knee, crawl and rise. Smoothed crawl interruptions ",pauses)
	print("Max sampled position discontinuity ",jump," velocity difference ",difference," per tick")
	for k in 6:
		m.prev=m.at
		m.old_heading=m.heading
		m.heading+=.26
		m.at+=Vector2.from_angle(m.heading)*.33
		Match.Pose.sample(s,sequence.group,m,7)
	assert(m.impulse.z>.3)
	m.wounded=5.
	m.prev=m.at
	Match.Pose.sample(s,sequence.group,m,7)
	assert(m.follow==Vector4.ZERO and m.impulse==Vector4.ZERO)
	assert(m.visible_at(.5)==m.at)
	print("PASS bank on turn and release during priority animation")
	quit()
