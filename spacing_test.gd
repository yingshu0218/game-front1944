extends SceneTree
var Patrol=load(get_script().resource_path.get_base_dir().path_join("encounter_fixture.gd"))
const Sim=preload("res://src/simulation.gd")

# A path may still contain earlier cells after a sidestep. This member
# must keep advancing without requiring the exact centre of a wall tile.
func route_progress():
	var s=Sim.new()
	s.start()
	var u=s.groups[0][0]
	var m=u.people[0]
	m.detour=PackedVector2Array([Vector2(-22,18),Vector2(-20,18),Vector2(-18,18),Vector2(-16,18)])
	m.at=Vector2(-20.1,17.23)
	m.retry=-1.
	var origin=m.at
	var waypoint=u.mission.waypoint(s,m,Vector2(-14,18))
	assert(waypoint==Vector2(-18,18) and m.at==origin)
	var ally=s.groups[0][1].people[1]
	s.spacing.prepare(s)
	var free=Vector2(0,-94)
	s.spacing.claim(0,m.identity,free)
	assert(s.spacing.room(0,ally.identity,free)==0.)
	assert(s.spacing.room(0,m.identity,free)>16.)
	assert(s.spacing.room(1,ally.identity,free)>16.)
	m.wounded=5.
	s.spacing.prepare(s)
	assert(s.spacing.room(0,ally.identity,free)>16.)
	print("Shared destination, claim expiry and route progress PASS")

# Only exempt neighbours who have actually reached distinct, non-overlapping
# positions on one face. Running toward the same wall still counts as crowding.
func posted_face(b,m):
	if not m.settled or not b.windows.has(m.seat):return null
	if m.at.distance_squared_to(b.spots[m.seat])>m.arrival_sq(.0):return null
	return b.windows[m.seat].front

# Measure the feet after avoidance, including neighbours in other squads.
# The opening and the ongoing fight must both work with no new orders.
func match_spacing():
	var s=Sim.new()
	Patrol.crossing(s)
	var met={}
	var arrived={}
	var renewed={}
	var samples=[0,0]
	var crowded=[0,0]
	var lined_up=[0,0]
	var covered=[0,0]
	var shared=[0,0]
	for step in 2400:
		s.step()
		s.events.clear()
		for u in s.units:
			if not s.Default.engaged(s,u):continue
			if not met.has(u.id):met[u.id]=s.tick
			var elapsed=s.tick-met[u.id]
			if elapsed<30:continue
			var phase=0 if elapsed<80 else 1
			for m in u.people:
				if not s.Coordination.standing(m):continue
				if m.spread_until>s.tick and m.spread_at>=met[u.id]+30:renewed[u.id]=true
				if step%3!=0:continue
				samples[phase]+=1
				if m.settled and m.seat>=0:
					var pos=s.behavior.spots[m.seat]
					if m.edge==s.behavior.Corner.LOOK:pos=s.behavior.corner.exits[m.seat]
					if m.at.distance_squared_to(pos)<1.18 and s.behavior.faces(m,m.shelter_focus):
						covered[phase]+=1
						arrived[u.id]=true
				var close=0
				var adjacent=0
				var face=posted_face(s.behavior,m)
				var other_squad=false
				for ally in s.groups[u.team]:
					if ally.kind!=s.Roster.INF or ally.aboard:continue
					for peer in ally.people:
						if peer==m or not s.Coordination.standing(peer):continue
						var d=m.at.distance_squared_to(peer.at)
						if d<6.25:
							if face!=null and face==posted_face(s.behavior,peer):
								assert(peer.seat!=m.seat and sqrt(d)>=peer.collision_radius()+m.collision_radius()-.001)
								adjacent+=1
							else:close+=1
						if d<9. and ally!=u:other_squad=true
				if close>=2:crowded[phase]+=1
				elif close+adjacent>=2:lined_up[phase]+=1
				if other_squad:shared[phase]+=1
		if s.winner>=0:break
	print("Opening and later sampling. Total ",samples," two neighbours within 2.5 ",crowded," lined up in cover ",lined_up," other squad within 3 ",shared," arrived in cover ",covered)
	assert(s.winner>=0 and met.size()==6 and arrived.size()==6 and renewed.size()>=4)
	for phase in 2:
		assert(samples[phase]>100 and crowded[phase]*4<samples[phase])
		assert(shared[phase]*4<samples[phase] and covered[phase]*5>samples[phase])
	print("Encounter spacing and actual cover arrivals PASS")

func _initialize():
	route_progress()
	match_spacing()
	quit()
