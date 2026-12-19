extends SceneTree
const Sim=preload("res://src/simulation.gd")
const L=Sim.Contact.Landing
const R=Sim.Roster
const PAIRS=[[R.SEMI,R.LONG],[R.US_COMPACT,R.COMPACT],[R.AUTO,R.SUPPORT],[R.LIGHT,R.US_SUPPORT]]

# Isolate the firing code on clear terrain. The real simulation still
# controls movement, suppression, firing poses, reloads and incapacitation.
func pair(gap,seed_value,category):
	var s=Sim.new()
	s.rng.seed=seed_value
	for t in 2:
		var u=s.spawn(t,R.INF,Vector2((t-.5)*gap,-96.),0)
		u.auto=false
		for i in u.people.size():
			var m=u.people[i]
			m.lost=i!=0
			if m.lost:continue
			m.slot=Vector2.ZERO
			m.at=u.pos
			m.prev=m.at
			m.grenades=0
			Sim.Gear.equip(m,PAIRS[category][t])
	s.refresh_numbers()
	return s

func occlusion():
	var s=pair(24,155,0)
	var c=s.contact_system
	var u=s.units[0]
	var m=u.people[0]
	var target=s.units[1].people[0]
	s.tick=50
	c.prepare(s)
	m.aim_at=target.at
	m.mark=target.identity
	m.rival=target.identity
	m.rival_pos=target.at
	m.heading=m.at.angle_to_point(m.aim_at)
	m.lift=1.
	m.until=65
	m.ready=50
	m.sequence_left=1
	m.sight_ticks=15
	var tip=L.muzzle(s,m,m.at,24.,.0)
	assert(L.visible_level(s,m.at,tip,target.at,1.2,.0)==1.2)
	# The plan-view line is clear. A thin obstacle is in the shot's
	# actual path, including when the barrel itself goes through it.
	assert(c.legal(s,m.at,target.at,24.))
	s.grenades.add(Rect2(10.,-97.,.4,2.),1.31,Sim.Grenades.STONE)
	assert(L.visible_level(s,m.at,tip,target.at,1.2,.0)>1.31)
	assert(L.visible_level(s,m.at,tip,target.at,.36,1.)<0.)
	s.grenades.add(Rect2(-.5,-97.,1.,2.),1.85,Sim.Grenades.STONE)
	assert(L.visible_level(s,m.at,tip,target.at,1.2,.0)<0.)
	var path=L.flight(s,m,tip,Vector4(target.at.x,1.2,target.at.y,L.ACTOR))
	assert(path.surface==L.WALL and is_equal_approx(path.end.x,-.5))
	var ammo=m.ammo
	c.advance(s,u)
	assert(c.rounds==[0,0] and m.ammo==ammo and m.mark<0 and target.hp==1.)
	assert(c.masked(s,m,target.identity) and m.sight_ticks==0)
	var neighbor=s.units[1].people[1]
	neighbor.lost=false
	neighbor.at=target.at+Vector2.DOWN*6.
	assert(c.find_infantry(s,0,m.at,80.,0,null,Vector2.ZERO,m)==neighbor.identity)
	target.at.y+=3.
	assert(not c.masked(s,m,target.identity))
	assert(L.visible_level(s,m.at,tip,target.at,1.2,.0)>0.)
	s.grenades.add(Rect2(m.at.x+.5,-97.,.3,2.),1.91,Sim.Grenades.TIMBER)
	assert(L.visible_level(s,m.at,tip,target.at,1.2,.0)<0.)

func passing():
	var s=pair(24,171,1)
	var m=s.units[0].people[0]
	m.aim_at=s.units[1].people[0].at
	var tip=L.muzzle(s,m,m.at,24.,.0)
	var hit=Vector4(12.,.045,-95.4,L.FLOOR)
	var a=L.flight(s,m,tip,hit,1.2)
	assert(a.surface==L.FLOOR and a.end.x>14. and a.shoulder.y>.89)
	assert(a.at(1.).is_equal_approx(a.end))
	var short=L.flight(s,m,tip,Vector4(9.,.045,-96.,L.FLOOR),1.2)
	assert(short.surface==L.FLOOR and is_equal_approx(short.end.x,9.))
	# Continuing past a silhouette does not imply passing through
	# the building on the far side.
	s.grenades.add(Rect2(14.,-97.,.5,4.),4.,Sim.Grenades.HOUSE)
	var b=L.flight(s,m,tip,hit,1.2)
	assert(b.surface==L.WALL and is_equal_approx(b.end.x,14.) and b.material==Sim.Grenades.HOUSE)

func duel(gap):
	var times=[]
	var quick=0
	var wounded=0
	var lost=0
	var misses=0
	for n in 32:
		var s=pair(gap,101+n,n%PAIRS.size())
		var first=-1
		for t in 200:
			s.step()
			for e in s.events:
				if e[0]!="shot":continue
				if first<0:first=s.tick
				assert(e[5]==(e[12].surface==L.ACTOR))
				if not e[5]:misses+=1
			s.events.clear()
			if s.injuries.max()>0 or s.fallen.max()>0:break
		assert(first>0)
		var down=s.injuries.max()+s.fallen.max()>0
		if down:
			wounded+=s.injuries.max()
			lost+=s.fallen.max()
			if s.tick-first<=50:quick+=1
		times.append(s.tick-first if down else 201)
	times.sort()
	var median=(times[15]+times[16])*.5*Sim.STEP
	print("Opening separation ",gap," median after first shot ",median," s, down by 5s ",quick,"/32, wounded ",wounded,", lost ",lost,", misses ",misses)
	assert(wounded>0 and lost>0 and misses>0)
	assert(quick>=20 and median<4. and wounded+lost>=29)
	return median

func _initialize():
	occlusion()
	passing()
	for kit in R.BAG:
		var c=Sim.Contact
		assert(c.hit_score(kit,.8,20.)>c.hit_score(kit,.8,35.))
		assert(c.hit_score(kit,.8,35.)>c.hit_score(kit,.8,45.))
		assert(is_equal_approx(c.hit_score(kit,.8,70.),c.chance(kit,.8)*c.DISTANT[kit]))
	var short=duel(20)
	assert(short<duel(35))
	print("Close fire, alternative targets, carry and time to first casualty PASS")
	quit()
