extends RefCounted
## Use only the current order, the map and observed contacts. No timers tied
## to the start of a match. A direct or defensive order takes precedence.
static func applies(s,u)->bool:
	return s.scenario==s.RIDGE and u.team==s.Roster.US and u.kind==s.Roster.INF and not u.detachment and u.mission and u.mission.post>=0 and s.Default.attacking(u)

# A fire base is also useful on the village approach. Route geometry
# and the assignment of north/south flanks remain specific to Grey Ridge.
static func fire_base(s,u)->bool:
	return (s.scenario==s.RIDGE or u.link.covering>=0 or u.mission and u.mission.plan_state.active) and u.kind==s.Roster.INF and not u.detachment and u.mission and u.mission.post>=0 and s.Default.attacking(u)

static func wing(u)->bool:
	return u.mission!=null and u.mission.wing!=0 and not u.mission.entered and not u.mission.catch_up and u.retreat<=0. and not u.waiting

static func direction(u)->Vector2:
	var guided=u.mission and not u.mission.direct and not u.mission.defending and (u.mission.plan_state.active or u.mission.ridge.in_pursuit(u) or u.relay.handoffs>0)
	if (wing(u) or guided) and not u.path.is_empty() and u.retreat<=0.:
		var next=u.pos
		for p in u.path:
			next=p
			if u.pos.distance_squared_to(p)>64.:break
		return u.pos.direction_to(next)
	return u.pos.direction_to(u.dest)

# Evaluate lateral approaches using real, unoccupied depressions along
# the outer belt. Replanning cannot send a squad back to a passed bend.
static func route(s,u,q:Vector2,normal:PackedVector2Array)->PackedVector2Array:
	var order=u.mission
	var side=signi(u.lane-1)
	if not side or u.alive<2 or order.contains(u.pos) or order.plan_state.turned:return normal
	var start=u.pos-order.center
	var end_line=side*order.radius*3.08
	var flank=order.center+Vector2(15.,end_line)
	var bends=[]
	for portion in [.24,.51,.76]:
		var desired=s.site.ATTACK[u.lane].lerp(flank,portion)
		desired.y=flank.y
		if desired.x<=u.pos.x+5.:continue
		var choice=Vector2.INF
		var best=-INF
		for hole in s.site.CRATERS:
			var p=Vector2(hole.x,hole.y)
			if p.x<=u.pos.x+4. or side*(p.y-order.center.y)<order.radius*2.2 or not s.valid(p):continue
			if not bends.is_empty() and p.x<=bends[-1].x+6.:continue
			var score=hole.z*1.5-p.distance_to(desired)
			if u.link.other.is_finite():score+=minf(6.,p.distance_to(u.link.other)*.16)
			for id in s.behavior.taken:
				if p.distance_squared_to(s.behavior.spots[id])<hole.z*hole.z:score-=5.
			if score>best:
				choice=p
				best=score
		if choice.is_finite() and choice.distance_to(desired)<15.:bends.append(choice)
	# Once the flank is gained the same order turns back toward the
	# actual capture area. A new order inside it never sends troops out.
	if start.x<flank.x-order.center.x-4. and (start.x< -14. or absf(start.y)>order.radius*1.55):
		bends.append(s.nearest(flank))
	if bends.is_empty():return normal
	# Carry the approach around the return instead of cutting diagonally
	# across the forward trench. One reverse-slope pit per wing.
	var rear=Vector2.INF
	var gap=INF
	for hole in s.site.CRATERS:
		var p=Vector2(hole.x,hole.y)
		if p.x<flank.x or side*p.y<order.radius*1.3 or side*p.y>order.radius*2.1:continue
		var length=p.distance_to(flank)+p.distance_to(q)
		if length<gap and s.valid(p):
			rear=p
			gap=length
	if rear.is_finite():bends.append(rear)
	var path=PackedVector2Array([s.world(s.cell(u.pos))])
	bends.append(q)
	for p in bends:
		var step=s.grid.get_point_path(s.cell(path[-1]),s.cell(p))
		if step.is_empty():return normal
		path.append_array(step.slice(1))
	if path.size()>normal.size()*2.35+9:return normal
	order.wing=side
	return path

# The normal frontal stand-off cannot veto a sideways move past a post.
# Keep the close-entry gate and the minimum spacing around a visible enemy.
static func passing(u)->bool:
	if not u.mission or not u.mission.wing or u.mission.entered or u.retreat>0. or u.waiting:return false
	var delta=u.pos-u.mission.center
	return u.mission.plan_state.turned or delta.y*u.mission.wing>u.mission.radius*1.42 or delta.x>=.0

# Do not snap back to an obsolete firing lane when following a bend.
# An individual can still dive toward a nearby impact shelter.
static func corridor(u,p:Vector2)->bool:
	if not wing(u) or u.mission.plan_state.turned or u.pos.x>=u.mission.center.x+6.:return true
	return (p.y-u.pos.y)*u.mission.wing>=-5.

static func buffer(u,ordinary:float)->float:
	if u.mission:
		ordinary=u.mission.plan_state.spacing(u,ordinary)
		if u.mission.catch_up and not u.mission.opposed and not u.mission.defending and not u.mission.direct:
			ordinary=minf(ordinary,21.)
	if u.mission and u.mission.ridge.in_pursuit(u):return 17.
	if not passing(u):return ordinary
	return 15. if u.link.guns or u.link.covered_by>=0 else 18.

static func gun(s,m)->bool:
	return m.kit==s.Roster.AUTO or m.kit==s.Roster.US_SUPPORT

static func posted(s,u,m)->bool:
	if not gun(s,m) or not fire_base(s,u) or u.alive<3 or u.mission.catch_up:return false
	if m.at.distance_squared_to(u.pos)>13.*13. and not u.mission.ridge.anchor(s,u):return false
	if not m.settled and m.motion.y<.75:return false
	return s.Relay.in_burst(s,m) or (s.tick-m.fired<=20 and (m.ammo>0 or m.refill_left>0))

static func providing(s,u)->bool:
	for m in u.people:
		if gun(s,m) and s.tick-m.fired<=12 and s.Coordination.provides_fire(s,u,m):return true
	return false

# Choose an observed firing position covering a friendly bound, not an
# omniscient nearest enemy. Recheck visibility from the gun's own position.
static func threat(s,u,m,origin:Vector2,reach:float)->int:
	var best=-INF
	var pick=-1
	var contacts=s.contact_system
	for peer in s.groups[u.team]:
		if peer.kind!=s.Roster.INF or not peer.mission or peer.mission.center!=u.mission.center:continue
		if peer!=u and peer.link.center.distance_squared_to(u.link.center)>(96.*96. if applies(s,u) else 55.*55.):continue
		for member in peer.people:
			if not s.Coordination.standing(member):continue
			var tag=member.rival
			if tag<0 or contacts.masked(s,m,tag):continue
			var actor=contacts.actors.get(tag)
			if not actor or s.tick-actor.fired>22:continue
			var p=contacts.point(s,u.team,tag,origin)
			if not p.is_finite() or not contacts.legal(s,origin,p,reach):continue
			if m.settled and not s.behavior.faces(m,p):continue
			var score=actor.fired-s.tick-.09*origin.distance_to(p)
			if member.relay_role==s.Relay.TRAVEL:score+=14.
			if actor.kit==s.Roster.SUPPORT:score+=8.
			if peer.id==u.link.covering:score+=7.
			if score>best:
				pick=tag
				best=score
	return pick
