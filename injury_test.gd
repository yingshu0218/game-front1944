extends SceneTree
const Sim=preload("res://src/simulation.gd")
const Injury=Sim.Injury
const Ranks=preload("res://src/ranks.gd")

# Sample the same row used by both shaders. Reuse a non-zero row so
# transitions also exercise erasing a previous actor's pose channels.
func sample(buf,m,t:float,down=1.):
	var w=Ranks.ROW_BYTES
	Sim.Reactions.write_pose(buf,w,m,m.at,m.heading,t,down,m.identity,1.)
	Injury.write_pose(buf,w,m,t)
	return buf.slice(w+83,w+88)

func _initialize():
	var s=Sim.new()
	s.start()
	var rng_before=s.rng.state
	var u=s.units[0]
	var m=u.people[3]
	var buf=PackedByteArray()
	buf.resize(Ranks.ROW_BYTES*2)
	var idle=PackedByteArray([0,0,0,0,0])
	m.hit_tick=8
	m.down=1.
	m.wounded=11.
	m.heading=.0
	var labels={}
	for zone in 4:
		for side in [-1,1]:
			var contact=Vector4(m.at.x,.9+[.0,.0,-.11,.10][zone],m.at.y+side*(.19 if zone==Injury.ARM else .05),2.)
			Injury.record(m,contact,m.at,.9)
			assert(m.wound_zone==zone and m.wound_side==side)
			labels[s.Pose.label(u,m)]=true
			var peak=0
			var low=255
			for i in 60:
				var t=24.+i*.75
				var row=sample(buf,m,t)
				assert(row==sample(buf,m,t))
				assert(row[0]>0)
				for j in 4:assert((row[1+j]>0)==(j==zone))
				peak=maxi(peak,row[zone+1])
				low=mini(low,row[zone+1])
			assert(peak-low>100)
			assert(buf[Ranks.ROW_BYTES+82]==(255 if side==1 else 0))
	assert(labels.size()==7)
	var free=sample(buf,m,38.)
	m.attended=true
	assert(sample(buf,m,38.)[4]<free[4])
	m.attended=false
	m.height=1.
	assert(sample(buf,m,38.)==idle)
	m.height=.0
	m.wounded=.0
	m.rise_tick=40
	assert(sample(buf,m,42.,.7)[4]>0 and sample(buf,m,46.,.13)==idle)
	m.rise_tick=-1
	m.lost=true
	m.lost_at=8
	assert(sample(buf,m,18.)==idle and sample(buf,m,60.)==idle)
	m.lost_at=85
	assert(sample(buf,m,85.)[4]>0 and sample(buf,m,92.)==idle)
	assert(sample(buf,m,140.)==idle and buf[Ranks.ROW_BYTES+55]==0)
	assert(s.Pose.label(u,m)=="阵亡" and s.rng.state==rng_before)
	print("Four wound regions, mirrored sides, changing effort, care, lift, recovery and stillness PASS")
	quit()
