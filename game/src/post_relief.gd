extends RefCounted
## Local decision to leave a quiet post. A weapon report gives direction
## only. Neither the observer nor his replacement receives a target here.
var post=-1
var occupied=-1
var since=-1
var next_check=-1
var started=-1
var partner=-1
var goal=Vector2.INF
var taking_over=-1
var watching=-1
var until=-1
var next_look=-1
var raised=-1
var fold=false
var guarded=-1
var blind_since=-1
var sample_after=-1
var rating=.0
var blocked=false
var limit=.0
var direction=Vector2.ZERO

func clear():
	post=-1
	occupied=-1
	since=-1
	next_check=-1
	started=-1
	partner=-1
	goal=Vector2.INF
	taking_over=-1
	watching=-1
	until=-1
	next_look=-1
	raised=-1
	fold=false
	guarded=-1
	blind_since=-1
	sample_after=-1
	rating=.0

func cancel(m):
	if started>=0 and m.spread_at==started and m.spread_goal==goal:
		m.spread_until=-1
		m.movement.bound_after=-1
	clear()

func watch(s,m):
	if s.tick>=until:watching=-1
	var seat=m.seat if m.settled else -1
	if seat!=post:
		occupied=s.tick
		watching=-1
		guarded=-1
	if seat!=post or s.tick-m.fired<=1 or m.aim_at.is_finite():
		post=seat
		since=s.tick
		blind_since=-1
		sample_after=-1
		rating=.0
	if seat<0:return
	if m.pressure.pinned or m.avoiding() or m.refill_left or m.cover_for>=0:since=s.tick

func crossing(s,m)->bool:
	if started<0 or s.tick-started>=62:return false
	if fold:return m.seat<0 and m.spread_at==started and s.tick<m.spread_until and m.spread_goal==goal
	return m.seat>=0 and not m.settled and s.behavior.spots[m.seat]==goal

func covering(s,u,m)->bool:
	if taking_over<0:return false
	var other=s.contact_system.actors.get(taking_over)
	if not other or not u.people.has(other) or not s.Coordination.standing(other) or not other.mind.exchange.crossing(s,other) or other.mind.exchange.partner!=m.identity:
		taking_over=-1
		return false
	if not ready(s,u,m):
		taking_over=-1
		return false
	return true

static func ready(s,u,m)->bool:
	if not s.contact_system.eligible(u,m):return false
	if m.seat>=0:
		if not s.Default.covered(s,m):return false
	elif m.motion.y<.76 or (s.tick-m.fired>10 and m.relay_role!=s.Relay.SUPPORT):
		return false
	if m.at.distance_squared_to(m.prev)>.002 or m.preference!=s.Pose.FREE or m.decision.under_fire(s,m) or m.hand:return false
	if m.ammo<=0 or m.refill_left or m.cast or m.pressure.value>=s.Suppression.ALERT:return false
	return m.notice_until<=s.tick and not u.element.movers.has(m.identity) and m.spread_until<=s.tick

# Use the partner's visible stance and the LAST discharge. A turned,
# masked, empty or packing-up weapon cannot cover the next step.
static func support(s,u,m,other,focus:Vector2,forward:Vector2)->float:
	if m==other or other.at.distance_squared_to(m.at)>20.**2:return -INF
	if not ready(s,u,other) or other.cover_for>=0 or other.sense.holding(s,u,other):return -INF
	var eye=s.behavior.Corner.origin(s,m)
	if not s.Mind.can_look(s,m,eye,other.at) or not s.sight.observed(eye,other.at):return -INF
	if s.behavior.Corner.screened(s,other,eye):return -INF
	var ahead=(other.at-m.at).dot(forward)
	if ahead<.8:return -INF
	var point=s.behavior.Corner.origin(s,other)
	var front=point.direction_to(focus)
	if Vector2.from_angle(other.heading).dot(front)<.8:return -INF
	if other.seat>=0 and not s.behavior.faces(other,focus):return -INF
	if not s.sight.observed(point,focus):return -INF
	if not s.Assault.Command.channel(s,point,focus,other.seat):return -INF
	if not u.element.clear_shot(s,u,other,point,focus):return -INF
	var firing=s.tick-other.fired<=10 and other.fired_at.is_finite() and point.direction_to(other.fired_at).dot(front)>.94
	if firing:return 30.+ahead
	# On a quiet approach, keep the step behind a visibly posted rifle.
	# An observer can cover a short approach without firing at a report.
	if other.mind.exchange.occupied>s.tick-5 or other.lift<.36:return -INF
	if s.tick-m.pressure.last<32 or s.tick-m.movement.impact_tick<27:return -INF
	if other.at.distance_to(focus)>s.Gear.effective_reach(other) and m.at.distance_to(focus)<=s.Gear.effective_reach(m):return -INF
	return ahead

# Let a passing friend clear the lane before penalising the post.
# Cache only a ranking. A departure always tests the geometry again.
func watch_value(s,u,m)->float:
	if post<0 or not m.settled or s.tick-since<18 or m.aim_at.is_finite():return .0
	if s.tick<sample_after:return rating
	sample_after=s.tick+3
	var focus=s.behavior.cover_focus(s,u,m)
	if not focus.is_finite():
		blind_since=-1
		rating=.0
		return rating
	if masked(s,u,m,focus):
		if blind_since<0:blind_since=s.tick
		rating=-6. if s.tick-blind_since>=6 else .0
	else:
		blind_since=-1
		rating=-3. if m.at.distance_to(focus)>s.Gear.effective_reach(m) else 1.
	return rating

static func masked(s,u,m,focus:Vector2)->bool:
	var eye=s.behavior.Corner.origin(s,m)
	if not s.behavior.faces(m,focus) or not s.sight.observed(eye,focus):return true
	return not s.Assault.Command.channel(s,eye,focus,m.seat) or not s.Assault.Command.clear_lane(s,u,m,eye,INF,focus)

func urgency(s,u,m)->float:
	if post<0 or post!=m.seat or s.tick<next_check or not ready(s,u,m):return -INF
	if watching>=0 or taking_over>=0 or guarded<0 or s.tick-guarded>30:return -INF
	var age=s.tick-maxi(since,m.fired)
	if age<25+roundi((1.-m.decision.initiative)*10.) or s.tick-started<50:return -INF
	if m.aim_at.is_finite() or m.mark>=0 or m.watching>=0 or m.relay_role!=s.Relay.FREE:return -INF
	if not u.element.eligible(s,u,m) or not m.decision.willing(s,m,true) or not s.Relay.available(m,s.tick):return -INF
	if m.edge or m.cover_for>=0 or m.tracking_step or m.turn.post>=0 or m.parapet.sliding or m.bypass:return -INF
	if s.Assault.posted(s,u,m) or m.sense.holding(s,u,m) or m.movement.bound_after>s.tick:return -INF
	return age+10.*m.mind.advance_bias+(5. if u.element.guards.has(m.identity) else .0)

# The ordinary cover search checks ownership, walls, spacing, danger and
# bends. Narrow it to a real improvement with a clear view of this sector.
func usable(s,u,m,p:Vector2,i:int,focus:Vector2)->bool:
	var depth=(p-m.at).dot(direction)
	if depth>limit or depth<(-.45 if blocked else 2.):return false
	if not blocked and m.at.distance_to(focus)-p.distance_to(focus)<1.5:return false
	if p.distance_squared_to(m.at)<2.25 or not s.Assault.corridor(u,p):return false
	if p.distance_squared_to(focus)<s.Coordination.BUFFER**2:return false
	if m.movement.risk(s.tick,m.at,p)>.55:return false
	if u.mission.approach and not u.mission.approach.clear_trees(m.at,p):return false
	if not s.behavior.low_cover(i) and not s.behavior.corner.exits.has(i):return false
	var eye=s.behavior.corner.exits.get(i,p)
	return s.sight.observed(eye,focus) and s.Assault.Command.channel(s,eye,focus,i) and s.Assault.Command.clear_lane(s,u,m,eye,INF,focus)

# A dip or berm can protect the chest at a crouch yet leave a view
# from a knee. Never abandon a real wall for a bare rally point.
func fold_step(s,u,m,focus:Vector2)->Vector2:
	var best=-INF
	var dest=Vector2.INF
	var side=direction.orthogonal()
	var size=m.collision_radius(true)
	for gain in [2.5,4.,6.,8.,.0]:
		if gain>limit or (gain==.0 and not blocked):continue
		for offset in [.0,2.5,-2.5,4.,-4.]:
			if gain==.0 and offset==.0:continue
			var p=m.at+direction*gain+side*offset
			if not s.valid(p) or p.distance_squared_to(u.pos)>s.behavior.KEEP_COVER**2:continue
			if not blocked and p.distance_to(focus)>m.at.distance_to(focus)-1.5:continue
			if p.distance_squared_to(focus)<s.Coordination.BUFFER**2 or not s.Assault.corridor(u,p):continue
			if not m.mind.terrain.shields(s,p,focus,.54) or m.mind.terrain.shields(s,p,focus,1.12):continue
			if not s.spacing.clear_landing(p,size) or not s.walls.room_for_feet(p,size):continue
			if s.spacing.room(u.team,m.identity,p,true,size,2.2**2)<2.2**2:continue
			if m.movement.risk(s.tick,m.at,p)>.55 or m.movement.obstructed(s.tick,m,p):continue
			if m.movement.backtrack_cost(s,u,m,p)>1.:continue
			if not s.walls.clear_leg(s,m.at,p) or not m.sense.lane.crossing_clear(s,u,m,p,size):continue
			if u.mission.approach and not u.mission.approach.clear_trees(m.at,p):continue
			if not s.sight.observed(p,focus) or not m.sense.lane.knee_clear(s,u,m,p,1.04):continue
			var score=minf(gain,5.)*.7-.26*absf(offset)-m.mind.terrain.exposure(s,m,p,focus)
			if score>best:
				best=score
				dest=p
	return dest

func try_step(s,u,m)->bool:
	next_check=s.tick+7+m.identity%5
	var focus=s.behavior.cover_focus(s,u,m)
	if not focus.is_finite():return false
	direction=s.Assault.direction(u)
	if direction.is_zero_approx():direction=m.at.direction_to(u.mission.center)
	if direction.is_zero_approx() or direction.dot(m.at.direction_to(focus))<.35:return false
	var far=m.at.distance_to(focus)>s.Gear.effective_reach(m)
	blocked=blind_since>=0 and s.tick-blind_since>=6 and masked(s,u,m,focus)
	var late=(u.pos-m.at).dot(direction)>4.5
	if not (far or blocked or late):return false
	var buddy=null
	var best=-INF
	for other in u.people:
		var value=support(s,u,m,other,focus,direction)
		if value>best:
			best=value
			buddy=other
	if buddy==null:return false
	var lead=(buddy.at-m.at).dot(direction)
	var hold=u.link.hold or u.contact_hold or u.link.blocked or u.mission.command.anchor(s,u)
	limit=lead-1. if hold or best<30. else lead+3.
	if hold:limit=minf(limit,maxf(.0,(u.pos-m.at).dot(direction)+1.))
	if limit<2. and not blocked:return false
	var offer=s.behavior.Offer.new()
	s.behavior.find_cover(s,u,m,m.at+direction*minf(limit,7.),false,Vector2.INF,false,s.behavior.RELIEF,offer)
	var end=offer.point if offer.slot>=0 else fold_step(s,u,m,focus)
	if not end.is_finite():return false
	# The old assignment remains intact until the destination is checked.
	# The replacement is held for the crossing only, never through a reload.
	var team=u.element
	var assigned=team.guards.has(m.identity)
	team.guards.erase(m.identity)
	if offer.slot<0:
		if not team.depart(s,u,m,true):
			if assigned:team.guards[m.identity]=true
			return false
		m.movement.previous_post=m.at
		m.movement.left_at=s.tick
		s.behavior.release(m)
		s.spacing.claim(u.team,m.identity,end)
	elif not s.behavior.reserve(s,u,m,offer,Vector2.INF,s.behavior.RELIEF):
		if assigned:team.guards[m.identity]=true
		return false
	team.guards[buddy.identity]=true
	buddy.mind.exchange.taking_over=m.identity
	buddy.mind.exchange.guarded=s.tick
	partner=buddy.identity
	started=s.tick
	fold=offer.slot<0
	goal=end
	u.spread.rush(s,u,m,goal,0)
	m.movement.bound_after=m.spread_until+7
	return true

# A nearby man moving out of cover is a cue to bring up the weapon,
# never to aim at an unseen enemy. Confirm the man with the observer's
# own view. A crossing friend between the muzzle and the sector still
# inhibits firing and never becomes a source of enemy coordinates.
func attend(s,u,m):
	guarded=s.tick
	if not ready(s,u,m) or m.seat<0 or m.relay_role!=s.Relay.FREE or m.parapet.sliding or m.job or m.cover_for>=0 or m.sense.holding(s,u,m):
		watching=-1
		return
	if s.tick>=until:watching=-1
	if s.tick<next_look or u.element.movers.is_empty():return
	next_look=s.tick+3+m.number%3
	var focus=m.mind.bearing(m,s.tick)
	if not focus.is_finite() or not s.behavior.faces(m,focus):return
	var eye=s.behavior.Corner.origin(s,m)
	if not s.Mind.can_look(s,m,eye,focus) or not s.sight.observed(eye,focus):return
	if not s.Assault.Command.channel(s,eye,focus,m.seat):return
	for id in u.element.movers:
		var peer=s.contact_system.actors.get(id)
		if not peer or not s.Coordination.standing(peer) or peer.avoiding() or peer.job or peer.hand:continue
		if peer.at.distance_squared_to(peer.prev)<.004 or m.at.distance_squared_to(peer.at)>s.Mind.RANGE**2:continue
		if (peer.at-m.at).dot(eye.direction_to(focus))< -1.:continue
		if not s.Mind.can_look(s,m,eye,peer.at) or not s.sight.observed(eye,peer.at):continue
		if s.behavior.Corner.screened(s,peer,eye):continue
		if watching<0:raised=s.tick
		watching=id
		until=s.tick+9+m.number%4
		return

func shielding(s,u,m)->bool:
	if (taking_over<0 and (watching<0 or s.tick>=until)) or guarded!=s.tick:return false
	if not u.element.active or not u.element.guards.has(m.identity) or m.preference!=s.Pose.FREE:return false
	if m.decision.under_fire(s,m) or m.refill_left or m.cast or m.helping or m.job or m.hand or m.ammo<=0:return false
	if not s.Coordination.standing(m) or m.avoiding() or m.vault or m.yielding:return false
	if m.seat<0 and (taking_over<0 or m.motion.y<.76):return false
	if m.seat>=0 and not m.settled:return false
	return m.notice_until<=s.tick and m.pressure.value<s.Suppression.ALERT
