extends SceneTree
## Keep the shipped geometry and navigation. Hold the infantry in place to
## isolate standby from the first casualty, then exercise actual callouts.
const S=preload("res://src/simulation.gd")
const Aid=S.AidFollow

func quiet(map_id):
	var s=S.new(map_id)
	s.start()
	for u in s.units:
		if u.kind==S.Roster.INF:u.waiting=true
		s.contact_system.stop(u,10000)
	return s

func tick(s,n):
	for t in n:
		s.step()
		s.events.clear()

func standby(map_id):
	var s=quiet(map_id)
	tick(s,64)
	var posts={}
	for side in 2:
		var u=s.groups[side][3]
		assert(u.link.aid_gap>6. and not u.care and u.medwork==0)
		# The ridge now has protected rear posts on both sides.
		var sheltered=side==1 or map_id==S.RIDGE
		assert(Aid.status(u)==("隐蔽待命" if sheltered else "卧倒待命"))
		assert(u.people[0].at.distance_to(u.people[1].at)>1.3)
		for m in u.people:
			posts[m.identity]=m.at
			if sheltered:
				assert(m.settled and s.behavior.taken.has(m.seat))
				assert(Aid.protects(s,m.seat,m.at,m.shelter_focus))
				assert(m.motion.x>.6)
			else:
				assert(m.seat==-1 and not m.settled and m.motion.y>.9)
	tick(s,31)
	for side in 2:
		for m in s.groups[side][3].people:
			assert(m.at.distance_to(posts[m.identity])<.02)
	print("Stationary protected and open-ground standby, map ",map_id," PASS")
	return s

func hazards(s):
	var u=s.groups[1][3]
	var m=u.people[0]
	var old=m.at
	var seat=m.seat
	# A new shot arrives on the exposed side of a previously safe post.
	m.notice_origin=old+s.behavior.normals[seat]*17.
	m.notice_until=s.tick+20
	assert(not Aid.protects(s,seat,old,m.notice_origin))
	Aid.plan(s,u)
	# A nearby, differently oriented face can shelter both shoulders.
	# Confirm actual protection at the feet after the medic settles.
	assert(m.seat>=0 and m.seat!=seat and m.aid_post.distance_to(old)>.1)
	assert(Aid.protects(s,m.seat,m.aid_post,m.notice_origin))
	for i in 16:
		tick(s,1)
		if m.settled and Aid.protects(s,m.seat,m.at,m.notice_origin):break
	assert(m.settled and m.seat!=seat and Aid.protects(s,m.seat,m.at,m.notice_origin))
	assert(m.at.distance_to(u.people[1].at)>1.3)
	assert(not s.behavior.taken.has(seat) or u.people[1].seat==seat)
	print("Reversed fire invalidates the old reservation PASS")
	var other=u.people[1]
	var g=S.Grenades.Flight.new()
	g.warned=true
	g.position=Vector3(other.at.x,.1,other.at.y)
	g.due=s.tick+15
	s.grenades.live.append(g)
	assert(Aid.Evac.blast_zone(s,other.at))
	Aid.plan(s,u)
	assert(not Aid.Evac.blast_zone(s,other.aid_post))
	s.grenades.live.clear()
	print("Warned blast excludes the previous post PASS")

func single_call(s):
	var u=s.groups[1][3]
	var patient=s.groups[1][0].people[0]
	patient.hp=0.
	patient.wounded=16.
	patient.down=1.
	s.refresh_numbers()
	Aid.plan(s,u)
	assert(u.care and u.link.patient==patient.identity)
	var runner=u.people[0] if u.people[0].aid_call==patient.identity else u.people[1]
	var partner=u.people[1-runner.number]
	var stay=partner.at
	var seat=partner.seat
	var old=runner.at
	assert(seat>=0 and runner.seat<0 and Aid.idle(u,partner) and not Aid.idle(u,runner))
	tick(s,12)
	assert(partner.at.distance_to(stay)<.05 and partner.seat==seat and partner.settled)
	assert(runner.at.distance_to(old)>1.)
	print("One distant call dispatches one runner and leaves the partner under cover PASS")
	# A cancelled call releases the route even if the runner has moved.
	patient.wounded=.0
	patient.lost=true
	s.refresh_numbers()
	tick(s,80)
	assert(not u.care and runner.aid_call<0 and u.link.patient<0)
	assert(Aid.status(u)=="隐蔽待命" and runner.settled and runner.seat!=partner.seat)
	print("Crew returns to separate protected posts after cancellation PASS")

func line_moved(s):
	var u=s.groups[0][3]
	var here=u.people[0].at
	# Move the infantry to the same test line west of the objective.
	# The longer approach now starts farther from that line.
	var advance=-47.-s.site.ATTACK[1].x
	for v in s.groups[0]:
		if v.kind!=S.Roster.INF:continue
		for m in v.people:m.at+=Vector2.RIGHT*advance
	S.Coordination.survey(s)
	Aid.plan(s,u)
	var rear=Aid.Rear.new()
	rear.survey(s,u)
	for m in u.people:
		assert(m.aid_post.x>here.x+8. and rear.clear_of_line(m.aid_post,Aid.GAP))
		assert(m.seat>=0 and Aid.protects(s,m.seat,m.aid_post,m.shelter_focus))
	print("Moved line selects new rear cover using current infantry positions PASS")

func multiple_calls(s):
	var u=s.groups[1][3]
	var north=s.groups[1][0].people[1]
	var south=s.groups[1][2].people[0]
	for patient in [north,south]:
		patient.wounded=16.
		patient.down=1.
		patient.hp=.0
	s.refresh_numbers()
	Aid.plan(s,u)
	var a=u.people[0]
	var b=u.people[1]
	assert(a.aid_call!=b.aid_call)
	var assigned=[a.aid_call,b.aid_call]
	assert(north.identity in assigned and south.identity in assigned)
	Aid.plan(s,u)
	assert(assigned==[a.aid_call,b.aid_call])
	print("Two simultaneous calls keep distinct responders PASS")

func _initialize():
	var village=standby(0)
	hazards(village)
	var ridge=standby(1)
	single_call(ridge)
	line_moved(ridge)
	multiple_calls(ridge)
	quit()
