extends SceneTree
## The frame of the hit, the ground contact and final rest share the game
## clock. A camera update may repeat any of those samples without effects.
const Sim=preload("res://src/simulation.gd")
const FX=preload("res://src/fire_trails.gd")
const Ranks=preload("res://src/ranks.gd")
const Landing=Sim.Contact.Landing
var sounds=0

class View:
	var focus=Vector2.ZERO
	var zoom=7.
	var season={"winter":true}
	var ranks={"subject":null}
	var lite=false
	func point(p:Vector2,h:float):return Vector3(p.x,h,p.y)

func row(m,t,down):
	var buf=PackedByteArray()
	buf.resize(Ranks.ROW_BYTES)
	buf.fill(255)
	Sim.Reactions.write_pose(buf,0,m,m.at,m.heading,t,down,m.identity,1.)
	Sim.Injury.write_strike(buf,0,m,t,down)
	return buf

func timing():
	var s=Sim.new()
	s.start()
	var u=s.groups[0][0]
	s.tick=31
	var flight=Landing.Flight.new()
	flight.lead=.06
	flight.duration=.28
	for i in 8:
		var m=u.people[i]
		m.wound_zone=i%4
		m.wound_side=-1 if i<4 else 1
		m.heading=PI*.5
		m.notice_origin=m.at+Vector2.RIGHT*4.*m.wound_side
		m.notice_until=s.tick+5
		m.preview_form=i
		if i==Sim.Response.Shape.ELBOW:m.motion=Vector4(1.,1.,0.,0.)
		s.apply_pressure(u,m,3.,false,.47,false,.0,false,flight)
		assert(is_equal_approx(m.hit_delay,2.2))
		var before=row(m,s.tick+2.,.0)
		var shock=row(m,s.tick+3.,.0)
		var lag=row(m,s.tick+4.,.0)
		var still=row(m,s.tick+21.,1.)
		assert(before[44]==0 and before[97]==0 and shock[44]>lag[44])
		assert(shock[97]<lag[97] and lag[97]>200 and lag[96]==i%4)
		assert(lag[98]==127 and lag[99]==127+127*m.wound_side)
		assert(still[44]==0 and still[97]==0)
		var prev=.0
		var collision=Sim.Response.contact_phase(m)
		for j in 201:
			var phase=j/200.
			var pose=Sim.Response.visible_fall(m,phase)
			assert(pose>=prev and pose<=phase+.0001)
			if phase*m.fall_ticks<2.2:assert(pose==0.)
			if phase>=collision:assert(pose==phase)
			prev=pose
		assert(prev==1.)
	var blast=u.people[8]
	s.apply_pressure(u,blast,.4,false,.5,false,.0,true)
	assert(blast.hit_delay==0. and row(blast,s.tick+1.,0.)[44]>0)
	print("Flight delay, local direction, four regions, delayed grip, eight ground contacts and blast PASS")

func presentation():
	var s=Sim.new()
	s.start()
	var fx=FX.new()
	root.add_child(fx)
	fx.striking.connect(func(_view,_time,path):
		assert(path.surface==Landing.ACTOR)
		sounds+=1)
	var view=View.new()
	var hit=[]
	# Inspect only one real hit in the existing encounter.
	for i in 200:
		s.step()
		for e in s.events:
			if e[0]=="shot" and e[5]:
				hit=e
				break
		s.events.clear()
		if hit.size()>0:break
	assert(hit.size()>0)
	fx.remember(hit,true)
	var path=hit[12]
	view.focus=Vector2(path.end.x,path.end.z)
	var stamp=hit[6]*Sim.STEP+path.duration-path.lead
	var rng=s.rng.state
	fx.sync(view,stamp-.002)
	assert(sounds==0)
	for i in 3:
		fx.sync(view,stamp+.02)
		assert(sounds==1 and fx.next_scar==0 and fx.chips.visible_instance_count>0)
	fx.sync(view,stamp+.32)
	assert(fx.chips.visible_instance_count==0 and fx.clouds.visible_instance_count==0)
	assert(rng==s.rng.state)
	var drop=[]
	for i in 160:
		s.step()
		for e in s.events:
			if e[0]=="drop":drop=e
		s.events.clear()
		if drop.size()>0:break
	assert(not drop.is_empty())
	var casualty=null
	for u in s.units+s.resting:
		for m in u.people:
			if m.identity==drop[2]:casualty=m
	assert(casualty!=null)
	# With a ragdoll the first point to touch the ground (e.g. the foot)
	# is independent of where the projectile hit. Check both locations.
	if casualty.body!=null and not casualty.dragged and not casualty.on_bed:
		var body=casualty.body
		var touch=body.landing_point
		assert(drop[1].is_equal_approx(Vector2(touch.x,touch.z)))
		var wound=body.x[body.struck]
		assert(drop[5].mark.is_equal_approx(Vector2(wound.x,wound.z)))
	else:
		assert(drop[1].distance_to(drop[5].mark)<.7)
	fx.ground_mark(drop)
	var mark=fx.marks.get_instance_transform(0)
	assert(fx.next_mark==1 and fx.marks.visible_instance_count==1)
	# A wound may precede the first final loss by several seconds.
	while s.resting.is_empty() and s.tick<600:
		s.step()
		s.events.clear()
	assert(not s.resting.is_empty())
	var first=s.resting[0].people[0]
	for i in 480:
		s.step()
		s.events.clear()
	assert(s.resting.size()==s.fallen[0]+s.fallen[1] and s.resting.size()>0)
	assert(s.resting[0].people[0]==first and first.lost_at<s.tick-450 and first.down==1.)
	# The same retained pose is available to the existing local steering.
	var cell=Vector2i((first.at/s.traffic.CELL).floor())
	var found=false
	for offset in s.traffic.NEIGHBORS:
		for segment in s.traffic.bodies.get(cell+offset,[]):
			if first.at.distance_to((segment[0]+segment[1])*.5)<.45:found=true
	assert(found)
	assert(mark==fx.marks.get_instance_transform(0))
	fx.reset()
	assert(fx.next_mark==0 and fx.marks.visible_instance_count==0)
	fx.queue_free()
	print("One impact, no masonry scar, stationary mark, persistent resting poses and restart PASS")

func _initialize():run.call_deferred()

func run():
	timing()
	presentation()
	quit()
