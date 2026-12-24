extends SceneTree
# Match time, contacts and the two mesh densities must agree off camera too.
const Match=preload("res://src/simulation.gd")
const Gear=preload("res://src/gear.gd")
const Ranks=preload("res://src/ranks.gd")
const Feet=preload("res://src/footing.gd")

func reloads():
	for kit in 8:
		var m=Match.Trooper.new()
		Gear.equip(m,kit)
		m.ammo=1
		Gear.spend(m)
		var total=Gear.REFILL[kit]
		var tick=100
		var clicks=[]
		var previous=.0
		assert(m.refill_left==total and m.ammo==0)
		for count in range(1,total+1):
			if count==int(total*.5):
				m.brace=1.
				for pause in 7:
					tick+=1
					Gear.advance(m,tick,clicks)
					for a in [.0,.25,.5,1.]:
						assert(is_equal_approx(Ranks.reload_phase(m,a),previous))
				m.brace=.0
			tick+=1
			Gear.advance(m,tick,clicks)
			if count==total:break
			assert(is_equal_approx(Ranks.reload_phase(m,0.),previous))
			for a in [.1,.3,.6,1.]:
				var progress=Ranks.reload_phase(m,a)
				assert(progress>previous and progress<1.)
				previous=progress
			if count==4:assert(is_equal_approx(previous,.18))
			if count==total-4:assert(is_equal_approx(previous,.82))
		assert(m.ammo==Gear.CAPACITY[kit] and Ranks.reload_phase(m,1.)==.0)
		assert(clicks.size()==2 and not clicks[0][5] and clicks[1][5])
		assert(clicks[0][3]==104 and clicks[1][3]==100+total-4+7)
	print("8 reload clocks, sound cues, interruption and resumption PASS")

func planted():
	var data=PackedByteArray()
	data.resize(4)
	for side in [-1,1]:
		var m=Match.Trooper.new()
		m.step_cycle=PI if side==-1 else .0
		m.heading=PI-.08
		for i in 6:
			Feet.brake(m,true)
			m.step_cycle+=PI
			assert(m.wall_step.y==side)
			Feet.write_brake(data,0,m,m.heading,.5)
			assert(data[1]==(255 if side>0 else 0))
			assert(absf(data[0]/255.-(m.wall_step.x+m.was_wall_step.x)*.5)<.002)
		var base=m.wall_step
		assert(base.x==1.)
		for i in 18:
			m.heading=wrapf(base.z+.258*sin(i),-PI,PI)
			m.rise=float(i%2)
			Feet.brake(m,true)
			Feet.write_brake(data,0,m,m.heading,1.)
			assert(m.wall_step==base)
			assert(absf(angle_difference(m.heading+(data[2]-127.)/127.,base.z))<.004)
		m.heading=base.z-1.
		Feet.brake(m,true)
		assert(m.wall_step.z==base.z and m.wall_step.w<base.w)
		for i in 5:Feet.brake(m,false)
		assert(m.wall_step.x==.0)
	print("Two leading feet, sight corrections across +/- pi, pivot and departure PASS")

func approach():
	var sim=Match.new()
	sim.start()
	var m=sim.groups[1][1].people[2]
	var lip=sim.walls.by_slot[m.seat]
	var p=lip.at+lip.normal*(lip.width+.63)
	var facing=(-lip.normal).angle()
	var data=PackedByteArray()
	data.resize(4)
	Ranks.write_lip(data,0,sim,m,p,facing+.69)
	assert(data[0]==255 and data[1]<48 and data[2]>80)
	Ranks.write_lip(data,0,sim,m,p,facing+PI)
	assert(data[0]==0)
	Ranks.write_lip(data,0,sim,m,p+lip.along*(lip.half+.5),facing)
	assert(data[0]==0)
	Ranks.write_lip(data,0,sim,m,p+lip.normal*2.,facing)
	assert(data[0]==0)
	print("Incoming angle, reversed facing, wall end and distance PASS")

func parts():
	for index in 16:
		var mesh=load("res://assets/company/prop_%d.res"%index)
		assert(mesh.get_surface_count()==1)
		var ids={}
		for uv in mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]:
			ids[roundi(uv.x)]=true
		var kit=index%8
		assert(ids.has(24))
		assert(ids.has(26)==(kit in [2,3,4,6]))
		assert(ids.has(27)==(index in [8,9]))
		assert(ids.has(28)==(kit in [5,7]))
		assert(ids.has(29)==(index in [13,15]))
		assert(ids.has(30)==(index==9))
		assert(ids.has(31)==(kit>=2))
		assert(ids.has(32)==(index>=8))
		if kit>=2:
			var surface=mesh.surface_get_arrays(0)
			var sign_side=-1 if kit in [3,4] else 1
			var knob=0
			for i in surface[Mesh.ARRAY_VERTEX].size():
				if roundi(surface[Mesh.ARRAY_TEX_UV2][i].x)!=31:continue
				assert(surface[Mesh.ARRAY_VERTEX][i].z*sign_side>0.)
				knob+=1
			assert(knob>12)
	print("16 instanced props and moving part tags PASS")

func shuffle():
	var data=PackedByteArray([0,0,0,0])
	for side in [-1,1]:
		for direction in [-1,1]:
			var m=Match.Trooper.new()
			m.step_cycle=PI if side<0 else .0
			m.heading=direction*(PI-.09)
			for step in 6:Feet.brake(m,true)
			m.heading=wrapf(m.heading+direction*.99,-PI,PI)
			var moved={}
			for step in 9:
				Feet.brake(m,true)
				var before=m.was_wall_step
				var after=m.wall_step
				assert(before.z==after.z or before.w==after.w)
				var swing=signi(Feet.write_brake(data,0,m,m.heading,.5)-127)
				if swing!=0:moved[swing]=true
				assert(swing==(1 if before.z!=after.z else (-1 if before.w!=after.w else 0)))
				for sample in 21:
					var a=sample/20.
					var lift=Feet.write_brake(data,0,m,m.heading,a)-127
					if sample in [0,20] or swing==0:assert(lift==0)
					if sample==10 and swing!=0:assert(abs(lift)>110)
					for i in [2,3]:
						if sample in [0,20] or before[i]==after[i]:
							var expected=after[i] if sample==20 else before[i]
							assert(absf(angle_difference(m.heading+(data[i]-127.)/127.,expected))<.004)
			assert(moved.size()==2 and m.was_wall_step==m.wall_step and m.wall_step.x==1.)
			Feet.brake(m,false)
			assert(Feet.write_brake(data,0,m,m.heading,.5)==127)
	print("Front and rear corrections, signed swing and planted soles across both angle seams PASS")

func action_clocks():
	var m=Match.Trooper.new()
	Gear.equip(m,Gear.Roster.LONG)
	m.fired=10
	Gear.spend(m)
	var s=Match.new()
	s.tick=10
	var last=0.
	for step in 13:
		for sample in 11:
			var a=sample/10.
			var phase=Ranks.wrist_phase(m,s.tick,a)
			assert(phase>=last or step==12)
			last=phase
		s.tick+=1
		Gear.cycle_bolt(s,m,false)
		for a in [.0,.47,1.]:assert(is_equal_approx(Ranks.wrist_phase(m,s.tick,a),last))
		s.tick+=1
		Gear.cycle_bolt(s,m,true)
		assert(is_equal_approx(Ranks.wrist_phase(m,s.tick,.0),last))
	assert(m.bolt==-1 and last==.0)
	Gear.equip(m,Gear.Roster.SUPPORT)
	m.series_step=3
	m.fired=s.tick
	for a in [.0,.125,.25,.375]:
		assert(is_equal_approx(Ranks.response_phase(m,s.tick,a),Ranks.response_phase(m,s.tick,a+.5)))
	print("Bolt freezes between ticks and both automatic impulses share the shot clock PASS")

func _initialize():
	reloads()
	planted()
	shuffle()
	action_clocks()
	approach()
	parts()
	ledge_contacts()
	quit()

func ledge_contacts():
	# Both faces of a finite wall. At the left end the barrel still
	# clears the wall but the palm would be past its last stone.
	var s=Match.new()
	s.start()
	var m=Match.Trooper.new()
	m.seat=181818
	var buf=PackedByteArray()
	buf.resize(Ranks.ROW_BYTES)
	# A tapered sandbag course presents different faces. Verify the
	# visual correction on either side without changing the footprint.
	var defender=s.groups[1][1].people[1]
	var sack=s.walls.by_slot[defender.seat]
	assert(sack.cap_inset>0. and sack.cap_shift<0.)
	for sign0 in [-1.,1.]:
		var p=sack.at+sack.normal*sign0*(sack.width+.83)
		Ranks.write_lip(buf,108,s,defender,p,(-sign0*sack.normal).angle(),116)
		var actual=.83+sack.cap_inset-sign0*sack.cap_shift
		assert(absf(buf[116]/127.-actual)<.005 and buf[119]==255)
	for horizontal in [false,true]:
		var size=Vector2(4.,.7) if horizontal else Vector2(.7,4.)
		var wall=s.walls.add(Vector2(-115.,-75.),size,.35,[.87,.99,1.15,1.29],false)
		s.walls.by_slot[m.seat]=wall
		for side in [-1,1]:
			var normal=wall.normal*side
			var left=normal.orthogonal()
			var at=wall.at-normal*(wall.width+.83)
			var heading=normal.angle()
			Ranks.write_lip(buf,108,s,m,at,heading,116)
			assert(absf(buf[116]/127.-.83)<.005 and buf[117]==255 and buf[119]==255)
			assert(absf(buf[118]/127.-wall.height(at+left*.22))<.005)
			# Decode the palm in the actor frame, including a turn over
			# the +/- pi seam. Its wall projection stays at one point.
			for swing in [-.31,.0,.31]:
				var yaw=wrapf(heading+swing,-PI,PI)
				Ranks.write_lip(buf,108,s,m,at,yaw,116)
				var inward=Vector2.from_angle(yaw+(buf[109]-127)/127.)
				var anchor=at+inward*buf[116]/127.+inward.orthogonal()*.22
				assert(anchor.distance_to(wall.at-normal*wall.width+left*.22)<.009)
			Ranks.write_lip(buf,108,s,m,at+left*1.79,heading,116)
			assert(buf[117]==0 and buf[119]==255)
			Ranks.write_lip(buf,108,s,m,at-normal*.4,heading,116)
			assert(buf[117]==0 and buf[119]==255)
			Ranks.write_lip(buf,108,s,m,at,heading+PI,116)
			assert(buf.slice(116,120)==PackedByteArray([0,0,0,0]))
			Ranks.write_lip(buf,108,s,m,at,heading,116)
			m.seat=-1
			Ranks.write_lip(buf,108,s,m,at,heading,116)
			assert(buf.slice(116,120)==PackedByteArray([0,0,0,0]))
			m.seat=181818
	print("Finite palm and barrel contacts, steps, rotation, reach and row reuse PASS")
