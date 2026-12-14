extends SceneTree
const Match=preload("res://src/simulation.gd")
func _initialize():
	for j in 3:
		var s=Match.new()
		s.start(2,300,0)
		var a=s.fleet.car(0,0)
		var b=s.fleet.car(1,0) if j==0 else s.fleet.car(0,1)
		for v in s.fleet.cars:v.auto=false
		s.fleet.order(s,a,"move",Vector2(-78.,0))
		s.fleet.order(s,b,"move",Vector2(-34. if j==0 else -66.,0))
		s.editing=false
		s.fleet.order(s,a,"move",Vector2(-34.,0))
		s.fleet.order(s,b,"move",Vector2(-78. if j==0 else (-22. if j==1 else -34.),0))
		var closest=100.
		for k in 200:
			s.fleet.step(s)
			closest=minf(closest,a.body.distance_to(b.body))
			assert(s.fleet.separate(a,b)==Vector2.ZERO)
			if a.path.is_empty() and b.path.is_empty():break
		print("ROAD ",j, " min ",closest," final ",a.pos," and ",b.pos)
		assert(a.path.is_empty() and b.path.is_empty())
		assert(closest>=3.15 and a.body.distance_to(b.body)>7.1)
		if j==1:assert(closest>6.9)
	print("ROAD PASS")
	quit()
