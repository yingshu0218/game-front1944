extends SceneTree
const Match=preload("res://src/simulation.gd")
func _initialize():
	var s=Match.new()
	s.start(1,500,0,194407)
	var count=0
	var deep=0
	var waiting=0
	var total=0
	var time=Time.get_ticks_msec()
	for k in 200:
		s.step()
		s.events.clear()
		var ranked={}
		for u in s.units:
			if u.aboard:continue
			for i in range(u.front,u.people.size()):
				var m=u.people[i]
				if m.lost or m.down>.1 or m.wounded>0.:continue
				total+=1
				if "passing" in m and m.passing>.27:waiting+=1
				var b=Vector2i((m.at/1.5).floor())
				for x in [-1,0,1]:
					for y in [-1,0,1]:
						var p=b+Vector2i(x,y)
						if ranked.has(p):
							for point in ranked[p]:
								var d=m.at.distance_squared_to(point)
								if d<.36:count+=1
								if d<.1024:deep+=1
				if not ranked.has(b):ranked[b]=[]
				ranked[b].append(m.at)
	print("500 over first 200 ticks ",total," pairs at 0.6 ",count," at 0.32 ",deep," turning ",waiting," elapsed ",Time.get_ticks_msec()-time)
	quit()
