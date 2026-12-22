extends SceneTree
## Production geometry, personal orders and live combat. No rendering required.
const S=preload("res://src/simulation.gd")
const Corner=preload("res://src/cover_corner.gd")

func depressions(s):
	var usable={}
	var b=s.behavior
	for id in b.pits:
		var hole=b.pits[id]
		var p=b.spots[id]
		var c=Vector2(hole.x,hole.y)
		assert(s.site.ground(p)<-.65 and s.valid(p) and not s.walls.by_slot.has(id))
		assert(b.screens(id,p,c+Vector2.RIGHT*16.) and b.screens(id,p,c+Vector2.LEFT*16.))
		assert(not b.screens(id,p,c))
		usable[hole]=true
	for row in s.site.CRATERS:
		var c=Vector3(row.x,.09,row.y)
		var outside=c+Vector3.RIGHT*row.z*1.26
		var low=s.site.earth_hit(outside,c)
		assert(low and low[0].x>c.x and low[0].x<outside.x,"Missed rim at "+str(row))
		assert(usable.has(row),"No usable floor at "+str(row))
	var a=Vector3(-80.,.09,-11.)
	var b0=Vector3(-76.,.09,-11.)
	var dirt=s.grenades.obstruction(a,b0)
	assert(dirt and dirt[2]==s.Grenades.EARTH)
	assert(s.grenades.obstruction(a+Vector3.UP,b0+Vector3.UP)==null)
	var m=s.groups[0][0].people[1]
	m.at=Vector2(-76.,-11.)
	s.groups[0][0].pos=m.at
	m.prev=m.at
	m.aim_at=m.at+Vector2.RIGHT*48.
	s.spacing.prepare(s)
	assert(b.choose(s,s.groups[0][0],m,m.at))
	assert(b.pits.has(m.seat))
	var id=m.seat
	m.at=b.spots[id]
	m.settled=true
	m.barrier=1
	m.rise=.0
	m.motion.x=1.
	# Taking cover clears the current target, retaining the incoming direction.
	assert(m.shelter_focus.is_finite() and Corner.screened(s,m,m.shelter_focus))
	assert(s.Contact.Landing.shield(s,m,Vector3(-48.,1.6,-11.))!=null)
	m.rise=1.
	assert(not Corner.screened(s,m,m.shelter_focus))
	b.release(m)
	assert(not b.taken.has(id))
	print(usable.size()," traversable craters, intercepted low ray, clear high ray, occupation and release PASS")

func walls(s):
	var b=s.behavior
	var good=0
	for id in b.corner.exits:
		var root=b.spots[id]
		var exit=b.corner.exits[id]
		var front=-b.normals[id]
		var side=root.direction_to(exit)
		var at=root+front*8.
		if not b.corner.usable(s,b,id,front) or not b.screens(id,root,at):continue
		# A torso behind the corner and a clear line only through the lean.
		assert(not s.sight.clear(exit,exit+front*8.))
		for sign0 in [-1.,1.]:assert(not s.sight.clear(root+side*sign0*.49,at))
		var eye=exit+side*(Corner.EYE_SHIFT*.94)
		assert(s.sight.clear(eye,eye+front*6.))
		var m=S.Trooper.new()
		m.at=exit+side*.23
		m.seat=id
		m.settled=true
		m.edge=Corner.LOOK
		m.edge_axis=side
		b.corner.limit_lean(s,m)
		assert(m.at.distance_to(exit)<.001)
		good+=1
	assert(good>0)
	print(good," protected corners with exposed sights on ",s.site.TITLE," PASS")

func routes(s):
	for u in s.groups[0].slice(0,3):
		assert(s.Assault.applies(s,u))
		assert(u.mission.wing==u.lane-1 and u.mission.contains(u.dest))
		var outside=false
		for p in u.path:
			if p.y*u.mission.wing>32. and p.x>0.:outside=true
		assert(outside==(u.lane!=1))
	var u=s.groups[0][0]
	assert(s.set_objective([u],Vector2(-66.,-16.),0,true)==1)
	assert(not s.Assault.applies(s,u) and not s.Assault.wing(u))
	assert(s.set_objective([u],Vector2(-60.,-12.),0,false,true)==1)
	assert(not s.Assault.applies(s,u) and not s.Assault.wing(u))
	print("Independent flanks converge on the objective, new orders take priority PASS")

func battle():
	var s=S.new(S.RIDGE)
	s.start()
	var bounds=0
	var overlaps=0
	var hidden=0
	var craters=0
	var gun_teams={}
	var cross_cover=0
	var gun=s.groups[0][1].people[4]
	var spent=0
	var relays=0
	for i in 160:
		s.step()
		var running={}
		for u in s.groups[0].slice(0,3):
			for m in u.people:
				if m.relay_role==S.Relay.TRAVEL and s.tick>=m.relay_depart and m.at.distance_squared_to(m.prev)>.003:
					assert(m.fired!=s.tick)
					running[u.id]=true
					bounds+=1
		for e in s.events:
			if e[0]!="shot" or e[3]!=0:continue
			var m=s.contact_system.actors[e[9]]
			if s.behavior.pits.has(m.seat):craters+=1
			if not s.Assault.gun(s,m):continue
			var owner=s.contact_system.owners[e[9]]
			gun_teams[owner.id]=true
			if running.has(owner.id):overlaps+=1
			if m==gun:
				spent+=1
				if running.has(s.groups[0][0].id) or running.has(s.groups[0][2].id):cross_cover+=1
			if m.pressing:
				assert(m.observed_at>=0 and s.tick-m.observed_at<=owner.mission.command.MEMORY)
				assert(e[10]==-1 and not e[5] and e[12].surface!=s.Contact.Landing.ACTOR)
				hidden+=1
		s.events.clear()
	assert(cross_cover>0 and spent>0 and gun.exchanges==spent)
	assert(s.contact_system.actions[0][S.Roster.US_SUPPORT]==spent)
	print("Central gun rounds ",spent," during wing bounds ",cross_cover)
	for u in s.groups[0].slice(0,3):relays+=u.relay.handoffs
	print("moving samples ",bounds," MG teams ",gun_teams," covering rounds ",overlaps," last sighted ",hidden," craters ",craters," swaps ",relays)
	assert(craters>0 and overlaps>0 and bounds>0 and gun_teams.size()>=2 and relays>0 and hidden>0)
	print("Active covering fire and handoffs PASS")

func _initialize():
	var s=S.new(S.RIDGE)
	s.start()
	depressions(s)
	walls(s)
	walls(S.new())
	routes(s)
	battle()
	quit()
