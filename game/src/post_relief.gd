extends RefCounted
## Local decision to leave a quiet post. A weapon report gives direction
## only. Neither the observer nor his replacement receives a target here.
const VISUAL_LINK=22.
var post=-1
var occupied=-1
var since=-1
var next_check=-1
var started=-1
var partner=-1
var attached=false
# Direction of the original covering weapon, not an enemy position.
var sector=Vector2.ZERO
var replacements=0
var goal=Vector2.INF
var taking_over=-1
var watching=-1
var until=-1
var next_look=-1
var raised=-1
var fold=false
var settle_until=-1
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
	attached=false
	sector=Vector2.ZERO
	replacements=0
	goal=Vector2.INF
	taking_over=-1
	watching=-1
	until=-1
	next_look=-1
	raised=-1
	fold=false
	settle_until=-1
	guarded=-1
	blind_since=-1
	sample_after=-1
	rating=.0

func cancel(m):
	if started>=0 and m.spread_at==started and m.spread_goal==goal:
		m.spread_until=-1
		m.movement.bound_after=-1
	clear()

# The last animation step can stop short. Check the actual feet, not
# the planned point. A low pocket confers no slot or combat modifier.
func protected_knee(s,m)->bool:
	if m.seat>=0 or not fold or m.at.distance_squared_to(goal)>.49:return false
	if m.preference!=s.Pose.FREE or m.relay_role!=s.Relay.FREE or m.job or m.hand or m.helping or m.yielding or m.escape or m.vault:return false
	if m.decision.under_fire(s,m) or m.pressure.value>=s.Suppression.ALERT or m.notice_until>s.tick:return false
	var source=m.mind.terrain.bearing(s,m)
	if not source.is_finite():return false
	return m.mind.terrain.shields(s,m.at,source,.54) and not m.mind.terrain.shields(s,m.at,source,1.12)

func arrive(s,u,m):
	if not crossing(s,m) or not u.element.engaged(s,u) or not protected_knee(s,m):return
	settle_until=s.tick+10+roundi(5.*(1.-m.decision.initiative))
	m.coast_ticks=0

func watch(s,m):
	if s.tick<settle_until and (m.spread_until>s.tick or not protected_knee(s,m)):settle_until=-1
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
	if started<0 or not goal.is_finite() or s.tick-started>=62:return false
	if fold:return m.seat<0 and m.spread_at==started and s.tick<m.spread_until and m.spread_goal==goal
	return m.seat>=0 and not m.settled and s.behavior.spots[m.seat]==goal

# Do not abandon the last protected stretch solely because a distant
# bearing drifted across the edge of a parapet. A close or personally
# observed threat and physical obstructions always take priority.
func keep_leg(s,m,focus:Vector2)->bool:
	if not crossing(s,m) or fold or not m.shelter_focus.is_finite():return false
	if m.rival>=0 or s.tick-m.sense.observed<=8 or s.tick-m.pressure.last<14:return false
	if m.at.distance_squared_to(focus)<s.Gear.effective_reach(m)**2:return false
	if goal.direction_to(m.shelter_focus).dot(goal.direction_to(focus))<.94:return false
	return s.behavior.screens(m.seat,goal,m.shelter_focus)

func release_watch():
	if watching==taking_over:watching=-1
	taking_over=-1
	guarded=-1

func covering(s,u,m)->bool:
	if taking_over<0:return false
	var other=s.contact_system.actors.get(taking_over)
	if taking_over!=u.element.relieving or not other or not u.people.has(other) or not s.Coordination.standing(other) or not other.mind.exchange.crossing(s,other) or other.mind.exchange.partner!=m.identity:
		release_watch()
		return false
	if not ready(s,u,m,true) or not serving(s,u,m,other):
		release_watch()
		return false
	return true

# An assigned guard keeps facing the approach. He can watch his sector
# while his partner passes behind him, but not through walls or smoke.
static func serving(s,u,m,peer)->bool:
	var eye=s.behavior.Corner.origin(s,m)
	if eye.distance_squared_to(peer.at)>VISUAL_LINK*VISUAL_LINK or not s.sight.observed(eye,peer.at):return false
	var forward=Vector2.from_angle(m.heading)
	if forward.dot(peer.mind.exchange.sector)<.68:return false
	var aim=m.mind.terrain.bearing(s,m)
	if not aim.is_finite():aim=eye+forward*s.Coordination.BUFFER
	return sector_clear(s,u,m,eye,aim,peer.mind.exchange.sector)

# Recheck a personal firing line, not the mover's distant bearing. A
# blocked target can only be replaced by another visible, legal contact
# in the same sector. Finding one does not change aim or start a burst.
static func sector_clear(s,u,m,eye:Vector2,aim:Vector2,sector_axis:Vector2)->bool:
	if eye.direction_to(aim).dot(sector_axis)<.68:return false
	if lane(s,u,m,eye,aim):return true
	return alternate(s,u,m,eye,aim,sector_axis)>=0

static func alternate(s,u,m,eye:Vector2,aim:Vector2,sector_axis:Vector2)->int:
	if not aim.is_finite() or m.cover_for>=0 or m.sequence_left>0:return -1
	var reach=s.Gear.effective_reach(m)
	var target=s.contact_system.search_patch(s,u,m,eye,reach,aim,14.,true)
	if target<0:return -1
	var p=s.contact_system.point(s,u.team,target,eye)
	if not p.is_finite() or eye.direction_to(p).dot(sector_axis)<.68:return -1
	return target if lane(s,u,m,eye,p) else -1

static func lane(s,u,m,eye:Vector2,aim:Vector2)->bool:
	if not aim.is_finite() or eye.distance_squared_to(aim)<.25:return false
	var watch=eye.move_toward(aim,s.Gear.effective_reach(m))
	if not s.Mind.can_look(s,m,eye,watch) or not s.sight.observed(eye,watch):return false
	if m.seat>=0 and not s.behavior.faces(m,watch):return false
	if not s.Assault.Command.channel(s,eye,watch,m.seat):return false
	return u.element.clear_shot(s,u,m,eye,watch)

static func ready(s,u,m,continuing=false)->bool:
	if not s.contact_system.eligible(u,m):return false
	if m.seat>=0:
		if not s.Default.covered(s,m):return false
	elif m.motion.y<.76:return false
	elif s.tick-m.fired>10 and m.relay_role!=s.Relay.SUPPORT:
		# A prone rifle can still track while the action cycles. The
		# previous discharge alone cannot keep an idle observer assigned.
		if not continuing or not m.aim_at.is_finite() or m.lift<.68:return false
		if s.tick-m.fired>maxi(10,s.Gear.CYCLE[m.kit]+4) and m.mark<0:return false
	if m.at.distance_squared_to(m.prev)>.002 or m.preference!=s.Pose.FREE or m.decision.under_fire(s,m) or m.hand:return false
	if m.ammo<=0 or m.refill_left or m.cast or m.pressure.value>=s.Suppression.ALERT:return false
	return m.notice_until<=s.tick and not u.element.movers.has(m.identity) and m.spread_until<=s.tick

static func can_take_watch(s,m)->bool:
	return m.ammo>=2 and not s.Tactics.running_low(s,m)

# Use the partner's visible stance and the LAST discharge. A turned,
# masked, empty or packing-up weapon cannot cover the next step.
const FIRING=40.
static func support(s,u,m,other,focus:Vector2,forward:Vector2)->float:
	if m==other or other.at.distance_squared_to(m.at)>20.**2:return -INF
	if not ready(s,u,other) or other.cover_for>=0 or other.sense.holding(s,u,other):return -INF
	# Decline a new watch on the last round or at the end of a belt.
	# A weapon already covering keeps working until the reload starts.
	if not can_take_watch(s,other):return -INF
	var eye=s.behavior.Corner.origin(s,m)
	if not s.Mind.can_look(s,m,eye,other.at) or not s.sight.observed(eye,other.at):return -INF
	if s.behavior.Corner.screened(s,other,eye):return -INF
	var ahead=(other.at-m.at).dot(forward)
	# A weapon level with us can cover a lateral move but cannot
	# pull us forward to an imaginary line.
	if ahead< -6.:return -INF
	var point=s.behavior.Corner.origin(s,other)
	var front=point.direction_to(focus)
	if Vector2.from_angle(other.heading).dot(front)<.8:return -INF
	if other.seat>=0 and not s.behavior.faces(other,focus):return -INF
	var firing=s.tick-other.fired<=10 and other.fired_at.is_finite() and point.direction_to(other.fired_at).dot(front)>.94
	# A distant bearing beyond BOTH weapons is a direction. A sentry
	# may watch the near approach, but that never counts as covering
	# fire at the distant contact or permission to pass the sentry.
	# An active shooter covers his own line in that sector. Two men
	# looking around different sides of a wall need not see the same man.
	var watch=other.fired_at if firing else focus
	if not firing and other.at.distance_to(focus)>s.Gear.effective_reach(other) and m.at.distance_to(focus)>s.Gear.effective_reach(m):
		watch=point.move_toward(focus,s.Coordination.BUFFER)
	if not s.sight.observed(point,watch):return -INF
	if not s.Assault.Command.channel(s,point,watch,other.seat):return -INF
	if not u.element.clear_shot(s,u,other,point,watch):return -INF
	# The original support bid and the continuing watch must agree.
	var own=other.mind.terrain.bearing(s,other)
	if own.is_finite() and not sector_clear(s,u,other,point,own,Vector2.from_angle(other.heading)):return -INF
	if firing:return FIRING+maxf(.0,ahead)
	if ahead< -1.5:return -INF
	# On a quiet approach, keep the step behind a visibly posted rifle.
	# An observer can cover a short approach without firing at a report.
	if other.mind.exchange.occupied>s.tick-5 or other.lift<.36:return -INF
	if s.tick-m.pressure.last<32 or s.tick-m.movement.impact_tick<27:return -INF
	if other.at.distance_to(focus)>s.Gear.effective_reach(other) and m.at.distance_to(focus)<=s.Gear.effective_reach(m):return -INF
	return ahead

# A replacement has to see the crossing himself. An existing volunteer
# for that very man can step in; a different duty cannot be stolen.
func bid(s,u,m,runner)->float:
	if m==runner or taking_over>=0 or not ready(s,u,m) or not can_take_watch(s,m):return -INF
	if m.cover_for>=0 or m.parapet.sliding or m.mind.resting(s,u,m):return -INF
	if m.relay_role not in [s.Relay.FREE,s.Relay.SUPPORT] or m.lift<.36:return -INF
	if m.sense.holding(s,u,m) and m.sense.buddy!=runner.identity:return -INF
	var eye=s.behavior.Corner.origin(s,m)
	var gap=eye.distance_squared_to(runner.at)
	if gap>VISUAL_LINK**2 or not s.Mind.can_look(s,m,eye,runner.at):return -INF
	if not s.sight.observed(eye,runner.at) or s.behavior.Corner.screened(s,runner,eye):return -INF
	var aim=m.mind.terrain.bearing(s,m)
	if not aim.is_finite():return -INF
	var axis=eye.direction_to(aim)
	var alignment=axis.dot(runner.mind.exchange.sector)
	if alignment<.68 or Vector2.from_angle(m.heading).dot(axis)<.8:return -INF
	var firing=s.tick-m.fired<=10 and m.fired_at.is_finite() and eye.direction_to(m.fired_at).dot(axis)>.94
	# Beyond conversational distance require direct evidence in the
	# rifleman's forward view, along a lane he is already firing into.
	if gap>s.Mind.RANGE**2 and (not firing or eye.direction_to(runner.at).dot(axis)<.8):return -INF
	if not sector_clear(s,u,m,eye,aim,runner.mind.exchange.sector):return -INF
	var score=alignment*3.+s.Tactics.readiness(s,m)+m.mind.guard_bias-sqrt(gap)*.08
	if m.sense.buddy==runner.identity or watching==runner.identity:score+=1.
	if firing:score+=2.
	if m.seat>=0:score+=1.
	return score

func take_watch(s,u,m,runner):
	taking_over=runner.identity
	watching=runner.identity
	guarded=s.tick
	raised=s.tick
	until=s.tick+9+m.number%4
	u.element.guards[m.identity]=true
	runner.mind.exchange.partner=m.identity
	runner.mind.exchange.replacements+=1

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

# When the line is quiet, walking around the same lip does not create
# a new post. Verify both the persistent obstruction and its remedy.
func opens_lane(s,u,m,p:Vector2,i:int,focus:Vector2)->bool:
	if blind_since<0 or s.tick-blind_since<6 or not focus.is_finite():return false
	if not masked(s,u,m,focus) or not s.sight.observed(p,focus):return false
	return s.Assault.Command.channel(s,p,focus,i) and s.Assault.Command.clear_lane(s,u,m,p,INF,focus)

func urgency(s,u,m)->float:
	if post<0 or post!=m.seat or s.tick<next_check or not ready(s,u,m):return -INF
	if watching>=0 or taking_over>=0:return -INF
	# A blocked rifle can lose its guard ranking before it has the
	# opportunity to move. It still needs a real replacement.
	if guarded<0 and (blind_since<0 or s.tick-blind_since<6):return -INF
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
	if m.movement.risk(s.tick,m.at,p)>.55 or m.movement.backtrack_cost(s,u,m,p)>1.:return false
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
	# Probe narrow breaks along the lip inside the supported distance.
	# A longer approach also needs protection partway across.
	for row in range(0 if blocked else 2,1+mini(12,floori(limit))):
		var gain=float(row)
		for col in [0,1,-1,2,-2,3,-3,4,-4]:
			var offset=col*1.25
			if gain*gain+offset*offset<2.25:continue
			var p=m.at+direction*gain+side*offset
			if not s.valid(p) or p.distance_squared_to(u.pos)>s.behavior.KEEP_COVER**2:continue
			if not blocked and p.distance_to(focus)>m.at.distance_to(focus)-1.5:continue
			if p.distance_squared_to(focus)<s.Coordination.BUFFER**2 or not s.Assault.corridor(u,p):continue
			if not m.mind.terrain.shields(s,p,focus,.54) or m.mind.terrain.shields(s,p,focus,1.12):continue
			if p.distance_squared_to(m.at)>7.**2 and not m.mind.terrain.shields(s,m.at.lerp(p,.5),focus,.93):continue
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

# A scheduled cover-to-cover run already has a destination. When the
# departing man was holding a post, get a specific local rifle to stay
# on watch for him as well. Do not delay, redirect or launch a runner.
func accompany(s,u,m,end:Vector2,focus:Vector2):
	var team=u.element
	if not team.active or team.relieving>=0 or team.relief_after>s.tick or not team.engaged(s,u):return
	if not focus.is_finite() or not s.Default.covered(s,m) or m.preference!=s.Pose.FREE:return
	if m.avoiding() or m.refill_left or m.cast or m.vault or m.job or m.hand or m.pressure.pinned:return
	if m.at.distance_squared_to(end)<2.25 or m.at.distance_squared_to(end)>s.behavior.COVER_REACH**2:return
	var axis=s.Assault.direction(u)
	if axis.is_zero_approx() or (end-m.at).dot(axis)<1. or axis.dot(m.at.direction_to(focus))<.35:return
	var best=-INF
	var helper=null
	for other in u.people:
		var rank=support(s,u,m,other,focus,axis)
		if rank<=best:continue
		if rank<FIRING and (end-other.at).dot(axis)>0.:continue
		best=rank
		helper=other
	if helper:pair(s,u,m,helper,end,false,true)

func pair(s,u,m,buddy,end:Vector2,terrain:bool,planned:bool):
	var team=u.element
	team.relieving=m.identity
	team.relief_after=s.tick+15
	team.guards[buddy.identity]=true
	buddy.mind.exchange.taking_over=m.identity
	buddy.mind.exchange.guarded=s.tick
	partner=buddy.identity
	started=s.tick
	fold=terrain
	attached=planned
	sector=Vector2.from_angle(buddy.heading)
	replacements=0
	goal=end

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
	# A burst from the flank can cover a short bound even when
	# the gun is behind the departing rifle. A quiet watch cannot.
	limit=lead-1. if hold or best<FIRING else maxf(6.,lead+3.)
	if hold:limit=minf(limit,maxf(.0,(u.pos-m.at).dot(direction)+1.))
	if blocked:limit=maxf(.0,limit)
	elif limit<2.:return false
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
	pair(s,u,m,buddy,end,offer.slot<0,false)
	u.spread.rush(s,u,m,goal,0)
	m.movement.bound_after=m.spread_until+7
	return true

# A nearby man moving out of cover is a cue to bring up the weapon,
# never to aim at an unseen enemy. Confirm the man with the observer's
# own view. A crossing friend between the muzzle and the sector still
# inhibits firing and never becomes a source of enemy coordinates.
func attend(s,u,m):
	guarded=s.tick
	if taking_over>=0:return
	if not ready(s,u,m) or m.seat<0 or m.relay_role!=s.Relay.FREE or m.parapet.sliding or m.job or m.cover_for>=0 or m.sense.holding(s,u,m):
		watching=-1
		return
	if s.tick>=until:watching=-1
	if s.tick<next_look or (u.element.movers.is_empty() and watching<0):return
	next_look=s.tick+3+m.number%3
	# Finish watching the same man while he is still on the move.
	# If he is visibly posted and able to take over, reconsider now
	# instead of waiting for an unrelated squad clock to expire.
	if watching>=0 and not u.element.movers.has(watching):
		var buddy=s.contact_system.actors.get(watching)
		if buddy and u.people.has(buddy) and buddy.settled and buddy.seat>=0:
			var front=s.behavior.cover_focus(s,u,m)
			var axis=s.Assault.direction(u)
			if front.is_finite() and not axis.is_zero_approx() and is_finite(support(s,u,m,buddy,front,axis)):
				watching=-1
				next_check=s.tick
	if u.element.movers.is_empty():return
	var focus=m.mind.bearing(m,s.tick)
	if not focus.is_finite() or not s.behavior.faces(m,focus):return
	var eye=s.behavior.Corner.origin(s,m)
	if not s.Mind.can_look(s,m,eye,focus) or not s.sight.observed(eye,focus):return
	if not s.Assault.Command.channel(s,eye,focus,m.seat):return
	for id in u.element.movers:
		if watching>=0 and watching!=id and u.element.movers.has(watching) and id!=u.element.relieving:continue
		var peer=s.contact_system.actors.get(id)
		if not peer or not s.Coordination.standing(peer) or peer.avoiding() or peer.job or peer.hand:continue
		if peer.at.distance_squared_to(peer.prev)<.004 or m.at.distance_squared_to(peer.at)>s.Mind.RANGE**2:continue
		if (peer.at-m.at).dot(eye.direction_to(focus))< -1.:continue
		if not s.Mind.can_look(s,m,eye,peer.at) or not s.sight.observed(eye,peer.at):continue
		if s.behavior.Corner.screened(s,peer,eye):continue
		if watching<0:raised=s.tick
		watching=id
		until=s.tick+9+m.number%4
		# A posted rifle that sees the actual crossing can fill a gap.
		# Only its own bearing is used. Never copy a peer's aim or target.
		if u.element.relieving==id and peer.mind.exchange.partner<0 and is_finite(bid(s,u,m,peer)):
			take_watch(s,u,m,peer)
		return

func shielding(s,u,m)->bool:
	if (taking_over<0 and (watching<0 or s.tick>=until)) or guarded!=s.tick:return false
	if not u.element.active or not u.element.guards.has(m.identity) or m.preference!=s.Pose.FREE:return false
	if m.decision.under_fire(s,m) or m.refill_left or m.cast or m.helping or m.job or m.hand or m.ammo<=0:return false
	if not s.Coordination.standing(m) or m.avoiding() or m.vault or m.yielding:return false
	if m.seat<0 and (taking_over<0 or m.motion.y<.76):return false
	if m.seat>=0 and not m.settled:return false
	return m.notice_until<=s.tick and m.pressure.value<s.Suppression.ALERT
