extends SceneTree
var Patrol=load(get_script().resource_path.get_base_dir().path_join("encounter_fixture.gd"))
const Sim=preload("res://src/simulation.gd")
const Pose=Sim.ShotPose

# Check actual displacements after the last neighbour correction.
func check_crossing(s,m):
	if m.at==m.prev or m.lost or m.wounded>0. or m.down>.1 or m.arc.w>.0 or m.on_bed:return
	var walls=s.walls.nearby.get(Vector2i((m.prev/s.walls.CELL).floor()))
	if walls==null:return
	for wall in walls:
		var a=(m.prev-wall.at).dot(wall.normal)
		var b=(m.at-wall.at).dot(wall.normal)
		if a*b<.0:assert(absf((m.at-wall.at).dot(wall.along))>wall.half)

# No injected cues, camera, orders or actor placements in this match.
func check_match(seed_value:int):
	var s=Sim.new()
	Patrol.crossing(s,seed_value)
	var modes={}
	var carriers={}
	var scattered={}
	var squads=0
	var arrived=0
	var crossing=[0,0]
	var stride=0
	var air=0
	var braced=0
	var wide=0
	var stable=0
	for j in 2400:
		s.step()
		s.events.clear()
		for u in s.units:
			if u.kind!=Sim.Roster.INF:continue
			for m in u.people:
				var a=m.action
				check_crossing(s,m)
				if m.spread_until>s.tick:
					scattered[m]=true
					assert(m.spread_goal.is_finite() and m.fired!=s.tick)
				if m.vault!=null:
					assert(m.fired!=s.tick and a.mode==Pose.NONE and m.vault in s.walls.lanes)
					assert(s.valid(m.vault.end) and m.job==0)
					if s.tick==m.vault.since:crossing[u.team]+=1
					if m.arc.y>.66:air+=1
				if m.lost or m.wounded>0.:continue
				var weight=a.high+a.low
				assert(weight.x+weight.y+weight.z+weight.w<1.001)
				if m.fired!=s.tick:continue
				var mode=a.mode
				assert(mode!=Pose.NONE and m.relay_role not in [Sim.Relay.TRAVEL,Sim.Relay.WAIT])
				assert(a.pose(m,.5).is_finite() and is_finite(a.depth(m)))
				modes[mode]=modes.get(mode,0)+1
				if not carriers.has(m):carriers[m]={}
				carriers[m][mode]=true
				if mode in [Pose.WALK,Pose.CROSS]:
					assert(m.at.distance_squared_to(m.prev)>.002)
					stride+=1
				if mode==Pose.MANTLE:
					assert(m.barrier==1 and s.walls.by_slot.has(m.seat))
					assert(is_equal_approx(a.level+Sim.Works.ground(m.at),s.walls.support(m)) and m.rise>=.74)
					if a.low.x>.9:braced+=1
				if mode==Pose.CORNER:assert(absf(m.peek)>.74 and m.edge==s.behavior.Corner.LOOK)
				if mode==Pose.SQUAT and a.high.z>.9:wide+=1
				if mode==Pose.STAND and a.high.x>.9:stable+=1
		if s.winner>=0:break
	for u in s.units:
		if u.spread.starts:squads+=1
		arrived+=u.spread.arrivals
	var varied=0
	for person in carriers:
		if carriers[person].size()>=3:varied+=1
	assert(s.winner>=0 and squads==6 and scattered.size()>20 and arrived>6)
	assert(s.walls.landed>2 and air>10)
	assert(s.walls.began==s.walls.landed+s.walls.interrupted+s.walls.lanes.size())
	assert(braced>0 and wide>0 and stable>0 and stride>0 and varied>12)
	print("Dispersal ",scattered.size()," soldiers in ",squads," squads. Arrivals ",arrived,". Crossings ",crossing," landed ",s.walls.landed," interrupted ",s.walls.interrupted)
	print("Shots by pose ",modes,". Three or more poses ",varied," actors. Full wall contact ",braced,", moving ",stride," PASS")
	return [crossing,modes]

# An advance can miss every tree. Use a real trunk to check the lean
# and the delay before the rifle clears cover, independently of routes.
func tree_shelter():
	var s=Sim.new()
	s.start()
	var u=s.groups[0][0]
	var b=s.behavior
	var slot=b.source.find("树旁")
	assert(slot>=0 and b.bounds.has(slot))
	var leans=0
	for i in u.people.size():
		var m=u.people[i]
		m.seat=slot
		m.at=b.spots[slot]
		m.prev=m.at
		m.settled=true
		m.aim_at=s.groups[1][0].people[0].at
		m.mark=s.groups[1][0].people[0].identity
		m.heading=m.at.angle_to_point(m.aim_at)
		m.lift=1.
		for step in 16:
			s.tick+=1
			m.was_peek=m.peek
			b.Corner.low_pose(s,u,m,i)
			m.action.sample(s,u,m,i)
			assert(m.barrier==2)
			if m.rise<.74:assert(m.action.mode==Pose.NONE)
		assert(absf(m.peek)>.7 and m.action.mode!=Pose.NONE)
		if m.action.mode==Pose.TREE:leans+=1
		m.seat=-1
		m.settled=false
	assert(leans>0)
	print("Trunk exposure, shoulder offset and tree stances ",leans," PASS")

# Exercise planted shooters on both teams even if their actual route
# only calls for prone or supported shots. Let the controller pick knees.
func planted_low(side:int):
	var s=Sim.new()
	var u=s.spawn(side,0,Vector2.ZERO,1)
	var other=s.spawn(1-side,0,Vector2(40.,0.),1)
	var reverse=0
	for i in u.people.size():
		var m=u.people[i]
		m.nerve=1.
		m.prev=m.at
		m.preference=Sim.Pose.LOW
		m.aim_at=other.people[0].at
		m.mark=other.people[0].identity
		m.heading=m.at.angle_to_point(m.aim_at)
		m.lift=1.
		var first=Pose.NONE
		for step in 6:
			s.tick+=1
			m.action.sample(s,u,m,i)
			if step==0:first=m.action.mode
			assert(first in Pose.LOW and m.action.mode==first)
		if first==Pose.REVERSE:
			assert(m.action.low.y>.9 and m.action.pose(m,.5).x>.85)
			reverse+=1
	assert(reverse>0)
	print("Team ",side," planted low kneeling poses ",reverse," PASS")

func _initialize():
	for side in 2:planted_low(side)
	tree_shelter()
	var first=check_match(194407)
	var second=check_match(194409)
	for team in 2:assert(first[0][team]+second[0][team]>0)
	# Route-dependent poses also have isolated checks above and in
	# cover_test.corner_recovery. Require movement and 12 poses per
	# match, plus all 13 from real shots across the two routes.
	for modes in [first[1],second[1]]:
		assert(modes.size()>=Pose.LABEL.size()-2)
		for mode in range(1,Pose.LABEL.size()):
			if mode not in [Pose.WALK,Pose.CROSS,Pose.TREE,Pose.CORNER,Pose.REVERSE]:assert(modes.has(mode),Pose.LABEL[mode])
	for mode in range(1,Pose.LABEL.size()):
		assert(first[1].has(mode) or second[1].has(mode),Pose.LABEL[mode])
	print("Both routes and all firing poses PASS")
	quit()
