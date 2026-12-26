extends RefCounted
## Use only the current order, the map and observed contacts. No timers tied
## to the start of a match. A direct or defensive order takes precedence.
const Routes=preload("res://src/approach_routes.gd")
const Command=preload("res://src/platoon_command.gd")

static func applies(s,u)->bool:
	return u.kind==s.Roster.INF and not u.waiting and not u.aboard and s.Default.attacking(u)

static func fire_base(s,u)->bool:
	return applies(s,u) and u.alive>=2

static func wing(u)->bool:
	return u.mission!=null and u.mission.wing!=0 and not u.mission.entered and not u.mission.catch_up and u.retreat<=0. and not u.waiting

static func direction(u)->Vector2:
	var guided=u.mission and not u.mission.direct and not u.mission.defending and (u.mission.plan_state.active or u.mission.command.in_pursuit(u) or u.relay.handoffs>0)
	if (wing(u) or guided) and not u.path.is_empty() and u.retreat<=0.:
		var next=u.pos
		for p in u.path:
			next=p
			if u.pos.distance_squared_to(p)>64.:break
		return u.pos.direction_to(next)
	return u.pos.direction_to(u.dest)

# The normal frontal stand-off cannot veto a sideways move past a post.
# Keep the close-entry gate and the minimum spacing around a visible enemy.
static func passing(u)->bool:
	if not u.mission or not u.mission.wing or u.mission.entered or u.retreat>0. or u.waiting:return false
	var frame=u.mission.command
	return u.mission.plan_state.turned or frame.width(u.pos)*u.mission.wing>u.mission.radius*1.42 or frame.depth(u.pos)>=.0

# Do not snap back to an obsolete firing lane when following a bend.
# An individual can still dive toward a nearby impact shelter.
static func corridor(u,p:Vector2)->bool:
	if not wing(u) or u.mission.plan_state.turned or u.mission.command.depth(u.pos)>=6.:return true
	return (p-u.pos).dot(u.mission.command.right)*u.mission.wing>=-5.

# A flanking order can give the marker a nearly lateral first leg.
# Keep the approach on this squad's side of the gap between squads.
static func inside_edge(s,u,m,p:Vector2)->bool:
	if not wing(u) or not s.Default.attacking(u) or u.mission.catch_up:return false
	var axis=u.mission.command.forward
	var step=p-m.at
	if step.dot(axis)<5. or absf(step.cross(axis))>6. or step.length_squared()>s.behavior.COVER_REACH**2:return false
	var width=absf((p-u.pos).cross(axis))
	if width>10. or p.distance_squared_to(u.pos)>s.behavior.REFUGE_REACH**2:return false
	for peer in s.groups[u.team]:
		if peer==u or peer.kind!=s.Roster.INF or peer.alive==0 or peer.aboard:continue
		if absf((peer.pos-u.pos).dot(axis))>s.behavior.CROSSING_REACH:continue
		if absf((p-peer.pos).cross(axis))<width+2.:return false
	return true

# A flank is a route for the squad. An exposed member may shelter
# just inside it, still on his side and closest to his own squad.
static func local_refuge(s,u,m,p:Vector2)->bool:
	var gap=u.pos.distance_squared_to(p)
	if gap>100. or m.at.distance_squared_to(p)>144.:return false
	if wing(u) and u.mission.command.width(p)*u.mission.wing<.0:return false
	for peer in s.groups[u.team]:
		if peer==u or peer.kind!=s.Roster.INF or peer.alive==0 or peer.aboard:continue
		if peer.pos.distance_squared_to(p)<gap:return false
	return true

static func buffer(u,ordinary:float)->float:
	if u.mission:
		ordinary=u.mission.plan_state.spacing(u,ordinary)
		if u.mission.catch_up and not u.mission.opposed and not u.mission.defending and not u.mission.direct:
			ordinary=minf(ordinary,21.)
	if u.mission and u.mission.command.in_pursuit(u):return 17.
	if not passing(u):return ordinary
	return 15. if u.link.guns or u.link.covered_by>=0 else 18.

static func gun(s,m)->bool:
	return m.kit in [s.Roster.AUTO,s.Roster.US_SUPPORT,s.Roster.SUPPORT]

static func posted(s,u,m)->bool:
	if u.mission and u.mission.support.posting(s,u,m):return true
	if not gun(s,m) or not fire_base(s,u) or u.alive<3 or u.mission.catch_up:return false
	if m.at.distance_squared_to(u.pos)>13.*13. and not u.mission.command.anchor(s,u):return false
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
			if not s.Mind.in_view(m,origin,p) or not contacts.legal(s,origin,p,reach):continue
			if m.settled and not s.behavior.faces(m,p):continue
			var score=actor.fired-s.tick-.09*origin.distance_to(p)
			if member.relay_role==s.Relay.TRAVEL:score+=14.
			if gun(s,actor):score+=8.
			if peer.id==u.link.covering:score+=7.
			if score>best:
				pick=tag
				best=score
	return pick
