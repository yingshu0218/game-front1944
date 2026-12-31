extends RefCounted
## A rifleman only commits after personally seeing the casualty. His
## squad's destination is neither an observation nor an evacuation point.
const Evac=preload("res://src/evacuation.gd")
const RANGE=11.
const MAX_HAUL=18.

static func available(s,u,m)->bool:
	if not s.Relay.available(m,s.tick) or m.job or m.hand or m.relay_role!=s.Relay.FREE:return false
	if m.preference!=s.Pose.FREE or m.decision.under_fire(s,m) or m.pressure.value>=s.Suppression.ALERT:return false
	if m.notice_until>s.tick or m.escape or m.cast or m.cover_for>=0 or m.refill_left or m.edge:return false
	if m.yielding or m.parapet.sliding or m.tracking_step or m.sense.holding(s,u,m):return false
	if m.mind.exchange.taking_over>=0 or m.mind.exchange.shielding(s,u,m):return false
	if u.element.movers.has(m.identity) or m.mind.exchange.crossing(s,m):return false
	if s.Relay.in_burst(s,m) or m.aim_at.is_finite() or s.tick-m.fired<=6:return false
	if m.decision.gun and u.contact and u.alive>2:return false
	return true

static func sees(s,m,patient)->bool:
	var eye=s.behavior.Corner.origin(s,m)
	if eye.distance_squared_to(patient.at)>RANGE*RANGE:return false
	if not s.Mind.can_look(s,m,eye,patient.at) or not s.sight.observed(eye,patient.at):return false
	var height=lerpf(1.52,1.06,m.motion.x)
	height=lerpf(height,.52,m.motion.y)
	var a=Vector3(eye.x,s.field_level(eye)+height,eye.y)
	var b=Vector3(patient.at.x,s.field_level(patient.at)+.42,patient.at.y)
	return s.grenades.obstruction(a,b)==null

static func source(s,m,p)->Vector2:
	var own=m.mind.terrain.bearing(s,m)
	if own.is_finite():return own
	# A nearby casualty can indicate a rough incoming bearing. No lookup
	# of distant opponents, no new target and no relay of enemy identity.
	if p.notice_origin.is_finite() and (p.notice_until>s.tick or (p.hit_tick>=0 and s.tick-p.hit_tick<80)):
		var angle=snappedf(p.at.angle_to_point(p.notice_origin),TAU/24.)
		return p.at+Vector2.from_angle(angle)*32.
	return Vector2.INF

static func screened_by_friend(s,u,m,source_at:Vector2)->bool:
	for ally in u.people:
		if ally==m or not s.Coordination.standing(ally) or ally.mind.exchange.taking_over>=0:continue
		if m.at.distance_squared_to(ally.at)>s.Mind.RANGE**2 or not s.Mind.can_look(s,m,m.at,ally.at) or not s.sight.observed(m.at,ally.at):continue
		if not ally.mind.exchange.ready(s,u,ally) or not ally.mind.exchange.can_take_watch(s,ally):continue
		var view=ally.mind.terrain.bearing(s,ally)
		if not view.is_finite() or ally.lift<.45:continue
		if ally.at.direction_to(view).dot(ally.at.direction_to(source_at))<.8:continue
		if ally.mind.exchange.lane(s,u,ally,s.behavior.Corner.origin(s,ally),view):return true
	return false

static func choose(s,u,p):
	var chosen=null
	var best=INF
	for m in u.people:
		if m==p or not available(s,u,m) or not sees(s,m,p):continue
		var d=m.at.distance_to(p.at)
		var danger=source(s,m,p)
		var exposed=danger.is_finite() and not Evac.sheltered(s,p.at,danger)
		# Never peel off the only covering rifle for a dash under fire.
		# A very short reach during a lull can go ahead without a sentry.
		var guarding=u.element.active and u.element.guards.has(m.identity) and not u.element.movers.is_empty()
		if guarding or (exposed and (s.tick-m.pressure.last<24 or (d>4. and s.tick-m.fired<20))):
			if not danger.is_finite() or not screened_by_friend(s,u,m,danger):continue
		var cost=d+3.*(1.-m.energy)+m.pressure.value*.12+float(m.decision.gun)*4.+float(m.number==u.lead)*2.
		if cost>=best or Evac.blast_zone(s,m.at):continue
		chosen=m
		best=cost
	return chosen
