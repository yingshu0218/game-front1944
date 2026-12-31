extends RefCounted
## A short dogleg back to a visible line. The squad permits only one
## return at a time. Its final destination stays claimed through the turn.
var bend=Vector2.INF
var landing=Vector2.INF
var issued=-1

static func passable(s,u,m,a:Vector2,b:Vector2,radius:float)->bool:
	if not s.walls.clear_leg(s,a,b):return false
	if u.mission.approach and not u.mission.approach.clear_trees(a,b):return false
	var steps=ceili(a.distance_to(b)/.4)
	for i in range(1,steps+1):
		var p=a.lerp(b,float(i)/steps)
		if not s.spacing.clear_landing(p,radius) or s.spacing.room(u.team,m.identity,p,false,radius)<.0:return false
	return true

# Search only if straight bounds failed. The visible file sets a hard
# limit on progress, including at the bend. Test both legs before leaving.
static func around(s,u,m,toward:Vector2,reach:float,backed:bool,via:PackedVector2Array)->Vector2:
	var side=toward.orthogonal()
	var radius=m.collision_radius()
	var best=Vector2.INF
	var turn=Vector2.INF
	var score=-INF
	var cell=s.cell(m.at)
	for x in range(-3,4):
		for y in range(-3,4):
			var corner=s.world(cell+Vector2i(x,y))
			var step=corner-m.at
			var across=step.dot(side)
			var gain=step.dot(toward)
			if absf(across)<1.2 or gain< -2.8 or gain>minf(3.5,reach-1.5) or step.length_squared()>6.5**2:continue
			if not s.Assault.corridor(u,corner) or not s.valid(corner):continue
			if not passable(s,u,m,m.at,corner,radius):continue
			for length in [reach,reach*.7]:
				if length<gain+1.5:continue
				for offset in [.0,1.5,-1.5]:
					var lateral=across+offset*signf(across)
					var p=m.at+toward*length+side*lateral
					var travel=step.length()+corner.distance_to(p)
					if travel>13. or absf(lateral)>6.5 or not s.Assault.corridor(u,p) or not s.valid(p):continue
					if m.at.distance_to(u.pos)-p.distance_to(u.pos)<2.:continue
					var space=s.spacing.room(u.team,m.identity,p,true,radius,2.2**2)
					if space<2.2**2:continue
					var risk=m.movement.risk(s.tick,m.at,p,PackedVector2Array([corner]))
					if risk>(1.6 if backed else .5):continue
					var value=length-.54*travel-.24*absf(lateral)+.08*minf(space,16.)-risk
					if value<=score or not passable(s,u,m,corner,p,radius):continue
					score=value
					best=p
					turn=corner
	if best.is_finite():via.append(turn)
	return best

func commit(m,via:PackedVector2Array):
	bend=via[0] if not via.is_empty() else Vector2.INF
	if not bend.is_finite():return
	issued=m.spread_at
	landing=m.spread_goal
	var travel=m.at.distance_to(bend)+bend.distance_to(landing)
	m.spread_until=issued+ceili(travel*3.4)+8

func turning(m)->bool:
	return bend.is_finite() and issued==m.spread_at and landing==m.spread_goal

func waypoint(s,u,m)->Vector2:
	if not turning(m):return m.spread_goal
	# Crowd separation may push the runner past the ideal bend. Once the
	# rest of the route opens, never double back to touch a grid centre.
	var gap=m.at.distance_squared_to(bend)
	if gap>1.85**2:return bend
	if gap>.48**2:
		if not passable(s,u,m,m.at,landing,m.collision_radius()):return bend
		if m.movement.risk(s.tick,m.at,landing)>.5:return bend
	elif not s.walls.clear_leg(s,m.at,landing):return bend
	bend=Vector2.INF
	return landing
