extends SceneTree
const Match=preload("res://src/simulation.gd")
const Street=preload("res://src/street.gd")
const Layout=preload("res://src/street_props.gd")
func encounter():
	var s=Match.new()
	s.start(Match.LAB,300,0,781)
	var d=Street.new()
	d.setup(s,0)
	var b=s.behavior
	var entrants={}
	var all_types={}
	var used=0
	var moving=0
	var visible_locations=0
	for i in range(b.street_start,b.spots.size()):
		var p=b.spots[i]
		var close=false
		for row in Layout.ROWS:
			if b.source[i]!=Layout.TYPES[row[2]]:continue
			var margin=absf(p.x-row[0])-.32
			if margin>=.48 and margin<1.55 and absf(p.y-row[1])<row[3]*Layout.PITCH*.5:close=true
		assert(close and s.valid(p))
		visible_locations+=1
	assert(visible_locations>=16)
	var history=[]
	for j in 108:
		d.advance(s)
		var unique={}
		for u in d.squads:
			for m in u.people:
				if not d.available(m):
					assert(m.seat<0 and not m.settled)
					continue
				assert(b.clamp_street(m.at,u.team).is_equal_approx(m.at))
				if m.seat<0:continue
				assert(not unique.has(m.seat) and b.taken.has(m.seat))
				unique[m.seat]=true
				if m.settled:
					assert(m.at.distance_to(b.spots[m.seat])<1.35)
					var index0=u.id*16+u.people.find(m)
					if not entrants.has(index0):entrants[index0]=s.tick
					if m.seat>=b.street_start:all_types[b.source[m.seat]]=true
					used+=1
				else:
					moving+=1
					assert(m.fired!=s.tick)
		history.append(unique.keys())
		assert(unique.size()==b.taken.size())
		s.events.clear()
	assert(all_types.size()==3 and entrants.size()==21 and used>920 and moving>48)
	var ally=d.squads[0]
	var before=ally.people[0].at
	var claimed=ally.people.filter(func(m):return m.seat>=0)
	assert(claimed.size()>=4)
	var worker=claimed[0]
	var previous=worker.seat
	worker.job=1
	b.adjust(s,ally,worker,ally.pos,0)
	assert(worker.seat<0 and not b.taken.has(previous))
	worker.job=0
	assert(d.steer(s,Vector2(-39.,-3.)))
	assert(ally.people.all(func(m):return not m.settled and m.seat<0))
	for j in 13:d.advance(s)
	assert(ally.people[0].at.distance_to(before)>1.)
	print("Street PASS slots=",visible_locations," arrivals=",entrants.size()," types=",all_types.keys()," progressive=",moving)
	return history
func fall_clip(crouch,prone,run,index):
	var s=Match.new()
	s.start(Match.LAB,300,0,781)
	var d=Street.new()
	d.setup(s,0)
	var u=d.squads[0]
	var m=u.people[index]
	m.wounded=16.
	m.hp=0.
	m.hit_tick=4
	m.motion=Vector4(crouch,prone,0.,0.)
	m.walking=Vector3(run,run,0.)
	m.cover=false
	s.events.clear()
	var last=0.
	var final_tick=0
	for i in 12:
		s.tick=i+5
		s.follow(u,m,index)
		Match.Pose.sample(s,u,m,index)
		if i==0:
			assert(m.down>0. and m.down<.23)
			assert(m.impact_pose.x==crouch and m.impact_pose.y==prone)
			if run>.5:assert(m.impact_pose.z>.7 and m.impact_pose.w==1.)
			if prone>.5:assert(m.impact_pose.w==1.)
		assert(m.motion.x==crouch and m.motion.y==prone)
		assert(m.down>=last and m.down-last<.215 and m.down<=1.)
		if m.down>.999 and final_tick==0:final_tick=i+1
		last=m.down
	var drops=s.events.filter(func(e):return e[0]=="drop")
	assert(drops.size()==1)
	assert(final_tick==m.fall_ticks and drops[0][3]==m.hit_tick+ceili(m.fall_ticks*.66))
	m.wounded=0.
	m.hp=.5
	for i in 8:
		s.tick+=1
		s.follow(u,m,index)
		Match.Pose.sample(s,u,m,index)
		assert(m.down<=last and last-m.down<.16)
		last=m.down
	assert(m.down==0. and s.events.filter(func(e):return e[0]=="drop").size()==1)
	return final_tick
func _initialize():
	var initial=encounter()
	assert(encounter()==initial)
	var upright=fall_clip(0.,0.,0.,0)
	var running=fall_clip(0.,0.,1.,1)
	var kneeling=fall_clip(1.,0.,0.,2)
	var prone=fall_clip(1.,1.,0.,3)
	assert(prone<kneeling and kneeling<mini(upright,running))
	print("Fall PASS transition, pose, one ground contact and recovery. Ticks ",[upright,running,kneeling,prone])
	quit()
