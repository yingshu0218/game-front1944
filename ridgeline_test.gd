extends SceneTree
## Exercise the production map constructors concurrently. Switching the
## view must not change an existing match's ground or projectile data.
const Sim=preload("res://src/simulation.gd")
const FX=preload("res://src/fire_trails.gd")
const Landing=Sim.Contact.Landing

class View:
	var focus=Vector2.ZERO
	var zoom=6.
	var season={"winter":false}
	var ranks={"subject":null}
	var lite=false
	func point(p:Vector2,h:float):return Vector3(p.x,h,p.y)

func mist_test():
	var view=View.new()
	var fx=FX.new()
	root.add_child(fx)
	var f=Landing.Flight.new()
	f.surface=Landing.ACTOR
	# Keep muzzle smoke outside the close and squad cameras.
	f.muzzle=Vector3(-52.,1.,0.)
	f.end=Vector3(0.,1.,0.)
	f.duration=.04
	f.lead=.04
	f.hit_weight=.76
	f.visual_offset=Vector3(.0,.17,.2)
	var e=["shot",Vector2(-52.,0.),Vector2.ZERO,0,.0,true,10,0,0,8,20,Vector4.ZERO,f]
	for dist in [6.,24.,78.]:
		fx.reset()
		view.zoom=dist
		view.lite=dist>6.
		fx.remember(e,false)
		fx.sync(view,.998)
		assert(fx.clouds.visible_instance_count==0)
		fx.sync(view,1.091)
		var clouds=fx.clouds.visible_instance_count
		assert(clouds==(4 if dist<10. else 3 if dist<31. else 2))
		fx.sync(view,1.091)
		assert(fx.next_drop==1 and fx.clouds.visible_instance_count==clouds)
		fx.sync(view,1.414)
		assert(fx.clouds.visible_instance_count==0 and fx.chips.visible_instance_count==0)
	fx.reset()
	for material in [Landing.WALL,Landing.FLOOR]:
		f.surface=material
		fx.mist(f,.11,.5,false,72.)
	f.surface=Landing.ACTOR
	f.hit_weight=0.
	fx.mist(f,.11,.45,false,8.)
	assert(fx.clouds.visible_instance_count==0)
	fx.free()
	print("Mist timing, three zoom levels, repeated frames and false impacts PASS")

func encounter():
	var old=Sim.new()
	var s=Sim.new(Sim.RIDGE)
	old.start()
	s.start()
	assert(s.site.TARGET=="中垒" and old.site.TARGET=="村口")
	assert(s.roadside!=old.roadside and s.blockers.size()==s.site.SHELTERS.size())
	assert(s.initial==[38,29] and s.initial==old.initial)
	assert(s.behavior.garrison.size()==27)
	for i in 3:
		var u=s.groups[1][i]
		assert(u.mission.defending and u.mission.center==s.site.SECTORS[i])
		assert(s.groups[0][i].mission.center==s.POSTS[0])
		for m in u.people:
			assert(s.valid(m.at) and m.settled and s.walls.by_slot.has(m.seat))
			assert(u.mission.contains(m.at) and s.behavior.taken.has(m.seat))
			assert(is_equal_approx(s.walls.by_slot[m.seat].height(m.at)-s.site.ground(m.at),s.Works.TOP))
	var p=Vector2(-3.69,-23.)
	assert(s.site.ground(p)<-.5 and old.site.ground(p)==.0)
	assert(old.site.ground(Vector2(-30.69,-17.))<-.5 and s.site.ground(Vector2(-30.69,-17.))==.0)
	for rect in s.blockers:
		var c=rect.get_center()
		assert(not s.valid(c))
		# Start outside even the widest rotated shelter.
		var half=rect.size.length()*.5+1.
		var a=Vector3(c.x-half,1.,c.y)
		var hit=s.grenades.obstruction(a,Vector3(c.x,1.,c.y))
		assert(hit!=null and hit[2]==s.Grenades.HOUSE)
	var squads={}
	var hits=0
	for j in 85:
		s.step()
		for e in s.events:
			if e[0]!="shot":continue
			squads[e[9]/Sim.Roster.BLOCK]=true
			if e[5]:
				assert(e[12].surface==Landing.ACTOR and e[12].hit_weight>0.)
				hits+=1
		s.events.clear()
	assert(hits>0 and squads.size()==6 and old.tick==0)
	print("Ridge geometry and deployment, both platoons in contact, hits ",hits," PASS")

func outcome():
	var s=Sim.new(Sim.RIDGE)
	s.start()
	for u in s.groups[1]:
		for m in u.people:m.at=Vector2(40.,0.)
	for m in s.groups[0][1].people:m.at=Vector2.ZERO
	s.groups[0][1].pos=Vector2.ZERO
	for j in 300:
		s.capture()
		if s.score[0]>=s.HOLD_TIME:break
	s.finish_if_ready()
	assert(s.winner==0 and s.ended_by=="美军占领中垒")
	s=Sim.new(Sim.RIDGE)
	s.start()
	s.age=s.FIGHT_TIME
	s.finish_if_ready()
	assert(s.winner==1 and s.ended_by.ends_with("中垒"))
	print("Both ridge victory conditions PASS")

func _initialize():run.call_deferred()
func run():
	mist_test()
	encounter()
	outcome()
	quit()
