extends SceneTree
# Inspect world-space support and reproduce the two byte ankle offset encoding.
# This measures animation inputs, not the result of the leg IK or collisions.
const Match=preload("res://src/simulation.gd")
const Pose=preload("res://src/posture.gd")
const Balance=preload("res://src/balance.gd")
var worst=0.
var checks=0
var lifts=[0,0]
func turn_test(m):
	m.at=Vector2(-67.21,29.42)
	m.prev=m.at
	m.old_heading=2.908
	m.heading=m.old_heading
	for i in 3:Balance.sample(m,0.,0.,true)
	assert(m.settle==1.)
	for k in 64:
		var step=(.131 if k<22 else -.131 if k>=31 and k<53 else 0.)
		m.old_heading=m.heading
		m.heading=wrapf(m.heading+step,-PI,PI)
		Balance.sample(m,0.,step,true)
		var anchors=0
		for leg in 2:
			var start=m.old_r if leg==0 else m.old_l
			var finish=m.rest_r if leg==0 else m.rest_l
			if finish.w>0.:lifts[leg]+=1
			if start!=finish:continue
			anchors+=1
			assert(finish.w==0.)
			for j in 5:
				var a=j*.25
				var yaw=lerp_angle(m.old_heading,m.heading,a)
				var pad=Balance.local_pad(start,finish,m.at,yaw,1.14,a)
				var offset=Vector2(roundf(pad.x*169.),roundf(pad.y*169.))/169.
				var reconstructed=m.at+offset.rotated(yaw)*1.14
				var error=reconstructed.distance_to(Vector2(start.x,start.y))
				worst=maxf(error,worst)
				checks+=1
				assert(pad.w==1. and error<.005)
		assert(anchors>=1)
	assert(lifts.min()>5 and m.pivot==0)
	assert(m.rest_r.w==0. and m.rest_l.w==0.)
	for i in 2:Balance.sample(m,1.2,0.,true)
	assert(m.settle==0. and m.rest_r.w==-1. and m.rest_l.w==-1.)
	print("PASS standing turn and release. Lifts ",lifts,", support samples ",checks,", peak packed position error ",worst)

func reply_test(s,u):
	for i in u.people.size():
		var m=u.people[i]
		m.at=u.pos+Vector2((i/3)*1.48,(i%3)*1.63)
		m.prev=m.at
		m.mark=-1
	u.people[0].wounded=3.
	u.people[1].at+=Vector2(36.,0.)
	u.people[1].prev=u.people[1].at
	u.people[2].hand=1
	u.path.clear()
	Pose.signal_stop(u,s.tick)
	assert(u.speaker==3)
	var responses={}
	var moments={}
	for k in 28:
		s.tick=k
		for i in u.people.size():
			var m=u.people[i]
			Pose.sample(s,u,m,i)
			if m.accents.y>.5:
				assert(i!=u.speaker and i>=3 and k>6 and k<20)
				if not responses.has(i):
					responses[i]=k
					moments[k]=true
		if k==8:assert(u.people[u.speaker].gesture>.8)
	assert(responses.size()==u.people.size()-4 and moments.size()>=3)
	for m in u.people:assert(m.accents.y==0. and m.accents.w==0.)
	print("PASS gesture, delayed replies, range and task exclusions ",responses)

func _initialize():
	var s=Match.new()
	s.start(194407)
	turn_test(s.units[5].people[3])
	reply_test(s,s.units[1])
	quit()
