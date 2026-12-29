extends RefCounted
## Only DEFAULT has rules. No per-team overrides, camera inputs or extra RNG.
enum Style { DEFAULT, AGGRESSIVE, CAUTIOUS }
const ACTIVE=Style.DEFAULT
const NAME="默认"
const MAX_GAP_SQ=1.17

static func guarding(u)->bool:
	return u.mission!=null and u.mission.defending

# Only a lone sentry can use his unit's last survey unambiguously
# as his own sighting. Verify that he still has that view.
static func watch_front(s,u,m)->Vector2:
	if m.rival_pos.is_finite():return m.rival_pos
	if u.alive==1 and u.link.other.is_finite() and m.at.distance_squared_to(u.link.other)<=s.Coordination.RELEASE**2:
		if s.Mind.can_look(s,m,m.at,u.link.other) and s.sight.clear(m.at,u.link.other):return u.link.other
	return m.mind.bearing(m,s.tick)

# A far crossing contact alone should not draw a sentry away from
# a nearer approach observed by his squad. This report is for cover
# selection only. The shooter still needs his own line of sight.
static func hold_sector(s,u,m,target:Vector2)->bool:
	if not m.settled or m.seat<0 or not guarding(u) or not u.auto or not target.is_finite():return false
	if s.tick<m.notice_until or m.cover_for>=0 or m.cover_mark>=0 or s.Relay.in_burst(s,m):return false
	var front=watch_front(s,u,m)
	if not front.is_finite() or not u.mission.contains(m.at):return false
	var gap=m.at.distance_to(target)
	if gap<=s.Contact.CLOSE or m.at.distance_to(front)+8.>=gap:return false
	return s.behavior.faces(m,front) and not s.behavior.faces(m,target)

static func attacking(u)->bool:
	return u.auto and u.mission and not u.mission.direct and not u.mission.defending and not u.mission.entered and u.retreat<=0. and u.order not in ["撤回","重整"]

# Use the soldier's own position when the order ended. Repeated target
# changes must not advance a line that has no attack assignment.
const LOCAL_REACH=10.
const EXPOSED_REACH=14.
const LOCAL_CLOSE=3.

static func local_watch(s,u)->bool:
	return u.auto and u.kind==s.Roster.INF and u.mission==null and u.path.is_empty() and not u.waiting and not u.aboard and not u.dug and u.entrench<=0. and u.retreat<=0. and u.order not in ["撤回","重整"]

static func nearby(m,p:Vector2)->bool:
	var origin:Vector2=m.movement.watch_at
	return not origin.is_finite() or p.distance_squared_to(origin)<=EXPOSED_REACH*EXPOSED_REACH

static func local_screen(s,m,index:int,p:Vector2)->bool:
	if not nearby(m,p) or not s.behavior.screens(index,p,m.rival_pos):return false
	var origin:Vector2=m.movement.watch_at if m.movement.watch_at.is_finite() else m.at
	return p.distance_to(m.rival_pos)>=maxf(16.,origin.distance_to(m.rival_pos)-LOCAL_CLOSE)

# A defender already inside the assigned area can return to a nearby
# parapet even when the attacking line has advanced inside the halt range.
static func guard_screen(s,u,m,index:int,p:Vector2)->bool:
	if not guarding(u) or not u.mission.contains(m.at) or not u.mission.contains(p):return false
	if not m.rival_pos.is_finite():return false
	return p.distance_squared_to(m.rival_pos)>=s.Coordination.ENTRY_BUFFER**2 and s.behavior.screens(index,p,m.rival_pos)

static func engaged(s,u)->bool:
	return u.kind==s.Roster.INF and u.auto and not u.waiting and not u.aboard and not u.dug and u.retreat<=0. and u.entrench<=0. and (u.contact or u.shock>s.tick or u.alert>s.tick)

static func covered(s,m)->bool:
	if m.seat<0 or not m.settled or not s.behavior.taken.has(m.seat):return false
	if m.aim_at.is_finite() and not s.behavior.faces(m,m.aim_at):return false
	if m.edge==s.behavior.Corner.LOOK:return true
	return m.at.distance_squared_to(s.behavior.spots[m.seat])<=MAX_GAP_SQ

static func seeking(m)->bool:
	return m.seat>=0 and not m.settled

static func warned(s,u,m)->bool:
	if m.rival>=0 or m.mind.aware(m,s.tick) or m.pressure.last>=s.tick-4:return true
	var call=m.decision
	return call.squad==u.id and call.heard<=s.tick and call.order in [s.Orders.CONTACT,s.Orders.COVER,s.Orders.BOUND,s.Orders.RELIEVE]

static func exposed(s,u,m)->bool:
	if not engaged(s,u) or m.preference!=s.Pose.FREE or m.seat>=0 or m.spread_until>s.tick:return false
	if m.relay_role in [s.Relay.WAIT,s.Relay.TRAVEL]:return false
	if attacking(u) and not warned(s,u,m) and s.tick-m.movement.alerted>15:return false
	if m.job or m.vault or m.avoiding():return false
	# Begin lowering on the final short step instead of waiting for a
	# perfect stop. A squad on the move still has to finish its stride.
	return m.at.distance_squared_to(m.prev)<(.0225 if u.contact_hold or u.path.is_empty() else .002)

static func can_act(s,u,m,velocity:float)->bool:
	if not u.auto or u.kind!=s.Roster.INF or m.preference!=s.Pose.FREE:return true
	if m.seat>=0:return covered(s,m)
	# Allow existing moving animations only while actually changing position.
	# A stopped actor with no place must first finish going to ground.
	if velocity>.002 and m.tracking_step and not guarding(u):return true
	if m.sense.lane.raised(s.tick):
		return velocity<.0016 and m.motion.x>.78 and m.motion.y<.08
	if velocity<.0016 and m.motion.x>.7 and u.element.kneeling(s,m):return true
	return m.motion.y>=.76

static func pace(s,u)->float:
	if not engaged(s,u) or not u.mission or u.mission.direct or u.mission.defending:return 1.
	if u.link.breach:return .9
	return .86 if u.relay.active else .8
