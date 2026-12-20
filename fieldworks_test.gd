extends SceneTree
const Sim=preload("res://src/simulation.gd")
const Fort=preload("res://src/fieldworks.gd")

# No incoming round or squad report is needed for a guard to look out.
# An observation must not bypass an opaque obstruction or a pinned state.
func isolated_watch():
	var s=Sim.new()
	s.start()
	var u=s.groups[1][0]
	var m=u.people[2]
	var slot=m.seat
	s.sight.add(Rect2(-45.,-106.,2.,212.))
	var observed=false
	for i in 80:
		s.step()
		s.events.clear()
		assert(m.fired<0 and m.mark<0 and m.watching<0 and m.seat==slot)
		if m.rise>.74:observed=true
	assert(observed)
	u.alert=s.tick+50
	m.pressure.pinned=true
	m.pressure.value=100.
	m.pressure.last=s.tick
	for i in 6:
		s.step()
		s.events.clear()
		assert(m.pressure.pinned and m.expose_at==0)
	assert(m.rise==.0 and m.seat==slot)
	print("Quiet perimeter, obstructed sight and pinned guard PASS")

func _initialize():
	var s=Sim.new()
	s.start()
	assert(s.groups[0].size()==4 and s.groups[1].size()==4)
	assert(s.owner==[1] and s.control==[-1.] and s.heads==[[0],[9]])
	assert(s.behavior.garrison.size()==27 and s.behavior.taken.size()==27)
	var occupied={}
	var counts=[0,0]
	for i in 3:
		var attack=s.groups[0][i]
		var guard=s.groups[1][i]
		assert(attack.mission.post==0 and not attack.mission.defending and attack.auto)
		assert(attack.pos==Fort.ATTACK[i] and attack.pos.x<guard.pos.x)
		assert(guard.auto and guard.mission.defending and guard.mission.entered)
		assert(guard.mission.center==Fort.SECTORS[i] and guard.path.is_empty())
		var line=[0,0,0]
		for m in guard.people:
			var bay=s.behavior.garrison.find(m.seat)
			assert(bay>=i*9 and bay<i*9+9)
			var row=Fort.SECTIONS[floori(bay/3.)]
			line[floori((bay%9)/3.)]+=1
			counts[int(row.w>0.)]+=1
			var p=m.at
			assert(m.settled and m.cover and m.at==m.prev and s.valid(p))
			assert(p==s.behavior.spots[m.seat] and s.behavior.taken.has(m.seat))
			assert(guard.mission.contains(p) and s.walls.by_slot.has(m.seat))
			assert(s.behavior.source[m.seat]==(Fort.BAGS if row.w==0. else Fort.TRENCH))
			assert(cos(m.heading)<-.98 and s.behavior.faces(m,attack.pos))
			assert(not s.behavior.faces(m,p+Vector2.DOWN*20.) and not s.behavior.faces(m,p+Vector2.RIGHT*20.))
			assert(is_equal_approx(Fort.ground(p),-row.w))
			for point in occupied:assert(p.distance_to(point)>1.8)
			occupied[p]=m
			# Gunfire into the parapet stops at its front. A shot above
			# the crest must pass. Both checks use the live scene index.
			var top=Fort.TOP-row.w
			var a=Vector3(row.x-1.,top-.12,p.y)
			var b=Vector3(p.x,top-.12,p.y)
			var strike=s.grenades.obstruction(a,b)
			assert(strike!=null and strike[2]==s.Grenades.EARTH)
			assert(s.grenades.obstruction(a+Vector3.UP*.24,b+Vector3.UP*.24)==null)
		assert(line==[3,3,3])
	assert(counts==[12,15] and occupied.size()==27)
	assert(s.groups[1][3].pos==Fort.REAR and s.groups[1][3].mission==null)
	var origins={}
	var covered=0
	var rests={}
	var posts=[{},{},{},{},{},{},{},{},{}]
	var first={}
	for t in 60:
		s.step()
		for e in s.events:
			if e[0]!="shot" or e[3]!=1:continue
			var m=s.contact_system.actors[e[9]]
			if m.seat in s.behavior.garrison and m.settled:
				assert(m.rise>=.74 and s.sight.clear(e[1],e[2]))
				var post=floori(s.behavior.garrison.find(m.seat)/3.)
				posts[post][m.identity]=true
				if not first.has(m.identity):first[m.identity]=s.tick
				origins[s.behavior.source[m.seat]]=true
				covered+=1
				if m.action.mode==s.ShotPose.MANTLE:
					var top=s.walls.support(m)
					assert(top>0. and is_equal_approx(m.action.level+Fort.ground(m.at),top))
					rests[s.behavior.source[m.seat]]=true
		s.events.clear()
		for i in 3:
			var u=s.groups[1][i]
			assert(u.mission.defending and u.mission.center==Fort.SECTORS[i])
			if t<10:assert(u.pos==u.mission.center)
	assert(rests.has(Fort.BAGS) and rests.has(Fort.TRENCH))
	# Previously the centre squad alone could satisfy both terrain checks
	# while the other eighteen riflemen never even lifted their weapons.
	for post in posts:assert(post.size()>=2)
	for lane in 3:
		var times={}
		for m in s.groups[1][lane].people:
			if first.has(m.identity):times[first[m.identity]]=true
		assert(times.size()>=3)
	print("First six seconds, active shooters by position ",posts.map(func(post):return post.size()))
	assert(covered>0 and origins.has(Fort.TRENCH) and origins.has(Fort.BAGS))
	assert(s.contact_system.rounds.min()>0 and s.score[0]==0 and s.winner<0)
	# A fresh player order must release the initial claims.
	s=Sim.new()
	s.start()
	var moved=s.groups[1][0]
	var held=s.groups[1][1].mission
	assert(s.set_objective([moved],Vector2(43,-26),1)==1)
	assert(not moved.mission.defending and held==s.groups[1][1].mission)
	for m in moved.people:assert(m.seat<0)
	print("Village defence PASS. 27 separate positions, 5 trenches and 4 sandbag walls. Shots from cover ",covered)
	isolated_watch()
	quit()
