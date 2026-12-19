extends SceneTree
const Sim=preload("res://src/simulation.gd")
const Flight=Sim.Contact.Landing

func houses(s):
	assert(s.sight.turned.size()==17)
	var checked=0
	for r in s.sight.turned:
		var h=s.sight.turned[r]
		var axis=Vector2.RIGHT.rotated(h.angle)
		var a=h.center-axis*(r.size.x*.5+.48)
		var b=h.center
		assert(not s.sight.clear(a,b))
		var clip=s.sight.clip(a,b)
		assert(clip.distance_to(a+axis*.48)<.001)
		var hit=s.grenades.obstruction(Vector3(a.x,2.,a.y),Vector3(b.x,2.,b.y))
		assert(hit!=null and hit[2]==Sim.Grenades.HOUSE)
		assert(Vector2(hit[0].x,hit[0].z).distance_to(clip)<.001)
		assert(Vector2(hit[1].x,hit[1].z).dot(axis)<-.999)
		assert(not s.valid(h.center))
		# Both points lie beside the actual facade, even where the
		# broad-phase world rectangle extends over the street.
		var side=axis.orthogonal()*r.size.y*.4
		assert(s.sight.clear(a-side,a+side))
		checked+=1
	print("Rotated buildings, facade gaps, sight and impact normals ",checked)

func bracing(s):
	var m=s.groups[1][1].people[2]
	assert(s.behavior.source[m.seat]==s.Works.BAGS)
	m.aim_at=m.at+Vector2.LEFT*30.
	m.heading=PI
	m.lift=1.
	m.rise=1.
	m.mark=0
	m.action.mode=m.action.MANTLE
	m.action.fixed_seat=m.seat
	assert(s.walls.steadiness(m)==0.)
	m.action.low.x=.65
	assert(s.walls.steadiness(m)>.0 and s.walls.steadiness(m)<1.)
	m.action.low.x=1.
	assert(s.walls.steadiness(m)==1.)
	m.heading=PI*.5
	m.aim_at=m.at+Vector2.DOWN*30.
	assert(s.walls.steadiness(m)==.0)
	m.heading=PI
	m.aim_at=m.at+Vector2.LEFT*30.
	m.prev=m.at+Vector2.DOWN*.1
	assert(s.walls.steadiness(m)==.0)
	m.prev=m.at
	m.rise=.4
	assert(s.walls.steadiness(m)==.0)
	m.rise=1.
	for k in Sim.Roster.BAG:
		Sim.Gear.equip(m,k)
		m.series_step=Sim.Gear.TRAIN[k]
		var factor=Sim.Contact.accuracy_factor(m,s.walls.steadiness(m))
		assert(factor>Sim.Contact.accuracy_factor(m,.0))
		var loose=Flight.deviation(40.,.9,1.,1.,m)
		var fixed=Flight.deviation(40.,.9,1.,1.,m,1.)
		assert(fixed.length()<loose.length())

# Matched quantiles isolate accuracy from reaction time, target choice,
# ammunition and random rolls. Only count impacts whose path reaches the actor.
func series(s,m,target,rest:float)->Vector2i:
	var d=m.at.distance_to(target.at)
	var score=Sim.Contact.hit_score(m.kit,.9,d)*Sim.Contact.accuracy_factor(m,rest)
	var counts=Vector2i.ZERO
	var tip=Flight.muzzle(s,m,m.at,d,.0)
	for i in 1000:
		var draw=(float(i)+.5)/1000.
		var hit=Flight.sample(s,m.at,target.at,score,draw,m.identity,1.40,false,m,rest)
		var impact=Flight.intercept(s,target,tip,hit,draw/score)
		var path=Flight.flight(s,m,tip,impact,1.40)
		if path.surface==Flight.ACTOR:counts.x+=1
		elif path.surface==Flight.WALL:counts.y+=1
	return counts

func compare():
	var s=Sim.new()
	var m=s.spawn(0,0,Vector2(-17.5,-96.),0).people[0]
	var target=s.spawn(1,0,Vector2(17.5,-96.),0).people[0]
	s.grenades=Sim.Grenades.new()
	m.at=Vector2(-17.5,-96.)
	target.at=Vector2(17.5,-96.)
	m.aim_at=target.at
	Sim.Gear.equip(m,Sim.Roster.SEMI)
	var open=series(s,m,target,.0)
	var steady=series(s,m,target,1.)
	s.grenades.add(Rect2(target.at+Vector2(-1.79,-2.),Vector2(.96,4.)),1.22,Sim.Grenades.EARTH)
	var covered=series(s,m,target,.0)
	assert(covered.x<open.x and covered.x>0 and covered.y>=open.x-covered.x)
	assert(steady.x>open.x)
	s.grenades=Sim.Grenades.new()
	s.grenades.add(Rect2(target.at+Vector2(-2.,1.),Vector2(4.,.96)),1.22,Sim.Grenades.EARTH)
	var flank=series(s,m,target,.0)
	assert(flank.x==open.x)
	print("M1, 35 units, 1000 draws. Standing ",open.x,", supported ",steady.x,", target behind bags ",covered.x,", bags beside target ",flank.x)

func _initialize():
	var s=Sim.new()
	s.start()
	houses(s)
	bracing(s)
	compare()
	print("Directional cover and fore-end support PASS")
	quit()
