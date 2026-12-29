extends SceneTree
## The ray tests use the actual two fields, without moving a unit or mutating
## the map. A crest can hide a man, but a high arc must still cross it.
const Sim=preload("res://src/simulation.gd")

func profile(s):
	var map=s.site
	var top=map.survey.peak
	var low=Array(map.survey.heights).min()
	assert(low<-.48 and top>1.56 and top+.19<map.RIM)
	var blind=0
	var clear=0
	for z in range(-36,37,3):
		var a=Vector2(-305,z)
		var b=Vector2(-75,z)
		var eye=map.ground(a)+1.49
		var head=map.ground(b)+1.49
		var t=map.horizon(a,b,eye,head)
		var p=Vector3(a.x,eye,a.y)
		var q=Vector3(b.x,head,b.y)
		var hit=map.earth_hit(p,q)
		if t<1.:
			assert(not s.sight.clear(a,b))
			if hit!=null:
				assert(s.grenades.obstruction(p,q)!=null)
				assert(absf(hit[0].y-map.ground(Vector2(hit[0].x,hit[0].z)))<.02)
				blind+=1
		elif hit==null and s.sight.clear(a,b):clear+=1
		assert(map.horizon(a,b,6.,6.)==1.)
		assert(map.earth_hit(Vector3(a.x,6.,z),Vector3(b.x,6.,z))==null)
	assert(blind>0 and clear>0)
	for rect in s.blockers:assert(is_zero_approx(map.grade(rect.get_center())))
	for row in map.SECTIONS:assert(is_zero_approx(map.grade(Vector2(row.x,row.y))))
	print(map.TITLE," grade ",snappedf(low,.01)," to ",snappedf(top,.01)," m. Long sight lines screened ",blind," clear ",clear," PASS")

func barriers(s):
	var supported={}
	for id in s.walls.by_slot:
		var wall=s.walls.by_slot[id]
		supported[wall.at]=wall
	var natural=0
	var first=null
	for item in s.roadside:
		if item.z<4:continue
		var rect=Sim.Road.footprint(item)
		var p=Vector2(item.x,item.y)
		assert(not s.walls.room_for_feet(p) and supported.has(p),str(item))
		var w=supported[p]
		var cap=s.elevation(p)+Sim.Road.HEIGHTS[item.z]
		assert(is_equal_approx(w.base+w.height(p),cap))
		var hit=s.grenades.obstruction(Vector3(p.x,cap+2.,p.y),Vector3(p.x,cap-.5,p.y))
		assert(hit!=null and is_equal_approx(hit[0].y,cap),str(item))
		assert(s.support.weak.has(p)!=Sim.Road.hard(item))
		if not Sim.Road.hard(item) and first==null:first=p
		natural+=1
	assert(natural>0 and first!=null)
	var fallen=supported[first]
	s.support.lose_cover(s,first)
	assert(s.walls.room_for_feet(first) and not s.walls.by_slot.values().has(fallen))
	assert(s.grenades.obstruction(Vector3(first.x,fallen.base+2.,first.y),Vector3(first.x,fallen.base+.35,first.y))==null)
	print(s.site.TITLE," new cover faces, material, cap and destruction ",natural," PASS")

func _initialize():
	for stage in [Sim.VILLAGE,Sim.RIDGE]:
		var s=Sim.new(stage)
		s.start(194407,Sim.Opening.DISTANCE,true)
		profile(s)
		barriers(s)
	var coast=Sim.new(Sim.COAST)
	assert(coast.site==Sim.Coast and coast.sight.terrain==Sim.Coast)
	assert(coast.roadside==Sim.Coast.BREAKERS and coast.land.trees.is_empty())
	print("Independent beach profile PASS")
	quit()
