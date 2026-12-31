extends RefCounted
## First bounds from exposed ground. The order owns the terrain hints,
## the soldier owns his destination. A hint never occupies a distant wall.
const HORIZON=64.
const FRONT=54.
const OPEN_RUN=44.
var trees=PackedVector2Array()
var candidates=PackedInt32Array()
var surveyed=Vector2.INF
var next_check=0
var legs={}
var posts={}

func vanguard(s,u,m)->bool:
	if m.decision.gun or m.pressure.pinned or u.link.gap<=s.Coordination.HOLD:return false
	var count=0
	for buddy in u.people:
		if claimed(buddy) and buddy.movement.long_dash and not buddy.settled:count+=1
	return count<2

func claimed(m)->bool:
	return m.seat>=0 and posts.get(m.identity,-1)==m.seat

func index(s,u):
	surveyed=u.pos
	candidates.clear()
	var b=s.behavior
	var axis=u.pos.direction_to(u.mission.center)
	for i in b.spots.size():
		var delta=b.spots[i]-u.pos
		if delta.length_squared()>HORIZON**2 or delta.dot(axis)<-4.:continue
		if absf(delta.cross(axis))<24.:candidates.append(i)

# Nearby places are selected and claimed by the ordinary footprint solver.
# For a longer gap look towards the next screen without claiming it yet.
func bearing(s,u,m,forward:Vector2)->Vector2:
	var focus=s.behavior.cover_focus(s,u,m)
	if not focus.is_finite():focus=u.mission.center
	var best=INF
	var goal=forward
	var b=s.behavior
	for i in candidates:
		if b.taken.has(i) or b.corner.reserved.has(i):continue
		var p=b.spots[i]
		var d=p-m.at
		var along=d.dot(forward)
		if along<6. or absf(d.cross(forward))>17.:continue
		var cost=d.length()+absf(d.cross(forward))*.48
		if cost>=best or not b.screens(i,p,focus) or not s.valid(p):continue
		if not s.Assault.corridor(u,p) or not s.sight.clear(m.at,p):continue
		best=cost
		goal=d.normalized()
	return goal

func clear_trees(a:Vector2,b:Vector2)->bool:
	for tree in trees:
		if tree.distance_squared_to(Geometry2D.get_closest_point_to_segment(tree,a,b))<.62**2:return false
	return true

func bound(s,u,m,forward:Vector2)->Vector2:
	var axis=bearing(s,u,m,forward)
	var lateral=u.spread.flank(u,m,forward)
	var danger=m.mind.terrain.bearing(s,m)
	# The objective only sets a direction to check before contact.
	if not danger.is_finite():danger=u.mission.center
	var length=15.+4.*m.decision.initiative
	var best=-INF
	var goal=m.at
	for spread in [.26,.0,.56,-.37,.85,-.8]:
		var dir=(axis+lateral*spread).normalized()
		if dir.dot(forward)<.55:continue
		for fraction in [1.,.65]:
			var p=m.at+dir*length*fraction
			if p.distance_squared_to(u.pos)>22.**2 or not s.Assault.corridor(u,p):continue
			if not s.valid(p) or not s.spacing.clear_landing(p,m.collision_radius()):continue
			var room=s.spacing.room(u.team,m.identity,p,true,m.collision_radius(),2.25**2)
			if room<2.25**2:continue
			var score=length*fraction*dir.dot(axis)+.24*minf(room,16.)-m.movement.risk(s.tick,m.at,p)
			if score<=best or not clear_trees(m.at,p) or not s.walls.clear_leg(s,m.at,p):continue
			score-=m.mind.terrain.exposure(s,m,p,danger)
			if score<=best:continue
			best=score
			goal=p
	return goal

func dispatch(s,u):
	if not s.Assault.applies(s,u) or u.path.is_empty() or u.stance!=s.Pose.FREE:return
	if u.mission.catch_up or u.link.breach or u.link.blocked:return
	if u.link.gap<=s.Coordination.HOLD or s.tick<next_check:return
	if u.pos.distance_to(u.mission.center)<s.Coordination.HOLD:return
	if u.pos.distance_squared_to(surveyed)>16.**2:index(s,u)
	var forward=u.pos.direction_to(u.mission.center)
	var available=[]
	var capacity=clampi(u.alive/3,1,3 if u.link.hold else 4)
	var posted=0
	for m in u.people:
		if not s.Coordination.standing(m):continue
		if m.settled and m.seat>=0:
			posted+=1
			continue
		if m.spread_until>s.tick or s.Default.seeking(m) or m.relay_role==s.Relay.TRAVEL:
			capacity-=1
			continue
		if m.relay_role!=s.Relay.FREE or m.preference!=s.Pose.FREE or m.cast or m.cover_for>=0 or m.refill_left:continue
		if not s.Relay.available(m,s.tick) or s.Relay.in_burst(s,m) or m.pressure.value>=s.Suppression.ALERT:continue
		if m.fired>=s.tick-4 or m.movement.bound_after>s.tick or not u.element.room(s,u,m):continue
		if m.at.distance_squared_to(u.pos)>25.**2:continue
		var cost=legs.get(m.identity,0)*2.-(m.at-u.pos).dot(forward)-m.decision.initiative
		if m.decision.gun:cost+=16.
		if m.decision.scout:cost-=3.
		available.append([cost,m])
	# Once a fire base has been reached the normal relay owns further moves.
	if posted>=maxi(2,ceili(u.alive*.33)) or capacity<=0:return
	next_check=s.tick+2
	available.sort_custom(func(a,b):return a[0]<b[0] if a[0]!=b[0] else a[1].identity<b[1].identity)
	for item in available:
		var m=item[1]
		if not u.element.room(s,u,m):continue
		var q=m.at
		if s.behavior.choose(s,u,m,m.at+forward*8.,false,Vector2.INF,true,s.behavior.APPROACH):
			q=s.behavior.spots[m.seat]
			posts[m.identity]=m.seat
			if q.distance_squared_to(m.at)<.2:continue
		else:
			if not s.sight.clear(m.at,m.at+forward*10.):continue
			if m.decision.gun or m.energy<.35 or u.element.guards.has(m.identity):continue
			q=bound(s,u,m,forward)
			if q==m.at or not u.element.depart(s,u,m,false):continue
			s.spacing.claim(u.team,m.identity,q)
		m.field_offset=(q-u.pos).limit_length(9.)
		u.spread.rush(s,u,m,q,m.identity%3)
		m.movement.bound_after=s.tick+15+m.identity%6
		m.space_after=m.spread_until
		legs[m.identity]=legs.get(m.identity,0)+1
		capacity-=1
		if capacity<=0:break
