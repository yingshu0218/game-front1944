extends SceneTree
const Match = preload("res://src/simulation.gd")
func _initialize():
	for mode in 3:
		var s=Match.new()
		s.start(mode,500,0)
		assert(s.troops==([230,230] if mode==0 else [250,250]))
		if mode==0:
			assert(s.build(0,0,Vector2(-118,28))=="")
			assert(s.build(0,1,Vector2(-131,28))=="")
			assert(not s.recruit(0,0).is_empty())
		if mode==2:
			s.move([s.units[0]],Vector2(-18,-45))
			assert(s.units[0].pos.is_equal_approx(Vector2(-18,-45)))
		s.editing=false
		s.command(s.units,"auto")
		var t=Time.get_ticks_msec()
		for j in 6200:
			if j==90 and mode==0:assert(s.recruit(0,0)=="")
			if j==40 and mode==1:assert(s.boost([s.units[1]])=="")
			s.step()
			s.events.clear()
			if j%500==0:
				print("t=",s.age," ms=",Time.get_ticks_msec()-t," living=",s.troops," points=",s.score," med=",s.rescued," lost=",s.fallen)
				for u in s.units:
					for m in u.people:
						assert(s.valid(m.at))
			if s.winner>=0:break
		print("MODE ",mode," winner=",s.winner," time=",s.age," duration_ms=",Time.get_ticks_msec()-t)
		assert(s.winner>=0)
	quit()

