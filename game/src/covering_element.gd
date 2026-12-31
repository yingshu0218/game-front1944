extends RefCounted
## The same people may be offered runs by several independent decisions.
## Count reservations when they are made, including delayed departures.
## Keep IDs only. Nothing here discovers or passes on a target.
const LONG_WAIT=60
var active=false
var movers={}
var guards={}
var braced={}
var landed={}
var capacity=0
var departures=0
var backed_runs=0
var shelter_runs=0
var takeovers=0
var screened={}
var waiting_since={}
var relieving=-1
var relief_after=-1
var returning=-1
var route=preload("res://src/return_route.gd").new()
var retry=-1
var returns=0

func reset():
	active=false
	movers.clear()
	guards.clear()
	screened.clear()
	waiting_since.clear()
	relieving=-1
	relief_after=-1
	returning=-1
	retry=-1
	braced.clear()
	landed.clear()

func engaged(s,u)->bool:
	return u.alive>=3 and u.stance==s.Pose.FREE and s.Default.attacking(u) and not u.link.breach and not u.mission.catch_up and s.Default.engaged(s,u)

func eligible(s,u,m)->bool:
	return active and m.preference==s.Pose.FREE and not (m.job or m.hand or m.escape or m.vault or m.yielding or m.helping) and (s.Default.warned(s,u,m) or s.tick-m.movement.alerted<14)

# A fading alarm ends new assignments, not the final steps of a run.
# Reassess the order, actual runner and both end points every tick.
func finishing(s,u)->bool:
	if not active or relieving<0 or not s.Default.attacking(u) or u.link.breach or u.mission.catch_up:return false
	if u.stance!=s.Pose.FREE or u.aboard or u.waiting or u.dug or u.entrench>0. or u.alive<2:return false
	var m=s.contact_system.actors.get(relieving)
	if not m or not u.people.has(m) or not s.Coordination.standing(m):return false
	var leg=m.mind.exchange
	return leg.crossing(s,m) and s.tick-leg.started<36 and m.at.distance_squared_to(leg.goal)<6.*6.

func prepare(s,u):
	if not engaged(s,u) and not finishing(s,u):
		if active:
			for member in u.people:member.mind.exchange.clear()
			reset()
		return
	active=true
	capacity=clampi(u.alive/3,1,4)
	screened.clear()
	var running={}
	var idle={}
	var candidates=[]
	for m in u.people:
		if not s.Coordination.standing(m) or m.job or m.hand:
			m.mind.exchange.settle_until=-1
			continue
		m.mind.exchange.watch(s,m)
		# A runner's place is occupied through his entire leg, including
		# corners, reserved cover and the last steps after a handoff.
		var travelling=m.spread_until>s.tick or s.Default.seeking(m) or m.relay_role==s.Relay.TRAVEL
		if travelling or (movers.get(m.identity,-1)>s.tick and not m.settled and m.at.distance_squared_to(m.prev)>.01):
			running[m.identity]=s.tick+2 if travelling else movers[m.identity]
			continue
		if movers.has(m.identity):
			# Give the new position time to acquire a target before
			# another movement request can pull its occupant away.
			landed[m.identity]=s.tick+9+m.number%5
			if not m.settled:braced[m.identity]=s.tick+12+m.number%7
		if not eligible(s,u,m) or m.pressure.pinned or m.refill_left or not m.ammo or m.cast or m.avoiding():continue
		var score=s.Relay.fire_value(s,m)
		# A man actually covering the crossing outranks a silent gun.
		if s.Coordination.provides_fire(s,u,m):score+=7.
		if m.decision.gun:score+=5. if m.aim_at.is_finite() or s.tick-m.fired<=15 else 1.
		if m.seat<0 and m.relay_role==s.Relay.FREE and m.at.distance_squared_to(m.prev)<.002 and s.tick-m.fired>10:
			var trailing=m.at.distance_squared_to(u.pos)>100. and m.mark<0 and m.watching<0
			if trailing or m.sense.obstructed(s,m):
				idle[m.identity]=waiting_since.get(m.identity,s.tick)
		if s.Default.covered(s,m):
			score+=7.+m.mind.exchange.watch_value(s,u,m)
			if landed.get(m.identity,-1)>s.tick:score+=4.
		if m.fired>=s.tick-9:score+=4.
		if guards.has(m.identity):score+=2.
		if m.rival>=0:score+=1.5
		if m.relay_role==s.Relay.WAIT:score-=3.
		candidates.append([score,m.identity])
	movers=running
	waiting_since=idle
	if not movers.has(returning):returning=-1
	var prior=guards
	guards={}
	candidates.sort_custom(func(a,b):return a[0]>b[0] if a[0]!=b[0] else a[1]<b[1])
	for i in mini(candidates.size(),clampi(u.alive/4,1,3)):
		var id=candidates[i][1]
		if not prior.is_empty() and not prior.has(id):takeovers+=1
		guards[id]=true
	if relieving>=0:
		var runner=s.contact_system.actors.get(relieving)
		if not runner or not u.people.has(runner) or not s.Coordination.standing(runner) or not runner.mind.exchange.crossing(s,runner):
			relieving=-1
		var incumbent=null
		for peer in u.people:
			if peer.mind.exchange.covering(s,u,peer):
				guards[peer.identity]=true
				incumbent=peer
		# Seek overlap on the last rounds. If nobody has a safe lane,
		# retain the current rifle until it actually becomes unavailable.
		if relieving>=0 and (not incumbent or not incumbent.mind.exchange.can_take_watch(s,incumbent)):
			if not incumbent:runner.mind.exchange.partner=-1
			# Normal guard rankings and the periodic look timer must not
			# hide a better-placed witness. Evaluate once, then commit one.
			var best=-INF
			var relief=null
			for peer in u.people:
				var score=peer.mind.exchange.bid(s,u,peer,runner)
				if score>best or (relief and score==best and peer.identity<relief.identity):
					best=score
					relief=peer
			if relief:
				if incumbent:incumbent.mind.exchange.release_watch()
				relief.mind.exchange.take_watch(s,u,relief,runner)
	for id in guards:
		var observer=s.contact_system.actors.get(id)
		if observer:observer.mind.exchange.attend(s,u,observer)
	# Men about to move can take a knee briefly and shoot. An actor
	# already prone stays down until his own run actually begins.
	var waiting=0
	for item in candidates:
		var id=item[1]
		var m=s.contact_system.actors.get(id)
		if not m or m.seat>=0 or m.motion.y>.24 or m.decision.gun or m.pressure.value>=s.Suppression.ALERT:continue
		if not braced.has(id):braced[id]=s.tick+12+roundi(12.*m.decision.initiative)
		if not guards.has(id):waiting+=1
		if waiting>=2:break

# A moving squad marker does not move a rifleman's feet. Outside the
# usual formation allow a scan only after actually taking a firing stance.
# This never supplies a target, line of sight or permission to fire.
func firing_position(s,u,m)->bool:
	if u.path.is_empty() or m.at.distance_squared_to(u.pos)<82.:return true
	if not eligible(s,u,m) or m.seat>=0 or m.tracking_step or movers.has(m.identity):return false
	if m.spread_until>s.tick or m.relay_role in [s.Relay.WAIT,s.Relay.TRAVEL]:return false
	var step=m.at.distance_squared_to(m.prev)
	return step<.0016 and s.Default.can_act(s,u,m,step)

func kneeling(s,m)->bool:
	if not active or m.seat>=0 or m.avoiding() or m.motion.y>=.31:return false
	if m.pressure.pinned or m.pressure.value>=s.Suppression.ALERT or m.near_peak>=.6 or m.hide_until>s.tick:return false
	return s.tick<m.mind.exchange.settle_until or (braced.get(m.identity,-1)>s.tick and not movers.has(m.identity))

# A guard can take a nearer firing position. He cannot leave a real
# parapet for an open lane just because his formation marker moved.
func posted(s,u,m)->bool:
	return eligible(s,u,m) and guards.has(m.identity) and m.settled and m.seat>=0 and m.at.distance_squared_to(u.pos)<s.behavior.KEEP_COVER**2

# Do not release the current wall for a formation correction that the
# team could not start. Real replacement slots are still tried first.
func keep_cover(s,u,m)->bool:
	if not eligible(s,u,m) or not s.Default.covered(s,m):return false
	if m.at.distance_squared_to(u.pos)>s.behavior.KEEP_COVER**2:return false
	if not room(s,u,m) or m.pressure.pinned or m.refill_left or m.cast:return true
	if s.Relay.in_burst(s,m) or m.sense.holding(s,u,m) or m.cover_for>=0:return true
	if m.notice_until>s.tick or m.pressure.value>=s.Suppression.ALERT:return true
	if m.aim_at.is_finite() or s.tick-m.fired<=12:
		return m.decision.gun or not supported(s,u,m)
	return false

func supported(s,u,m)->bool:
	if screened.has(m.identity):return screened[m.identity]
	var focus=s.behavior.cover_focus(s,u,m)
	var ok=false
	if focus.is_finite():
		for buddy in u.people:
			if buddy==m or movers.has(buddy.identity) or buddy.pressure.pinned:continue
			if buddy.fired<s.tick-10 or not s.Coordination.standing(buddy):continue
			if buddy.movement.backs(s,u,buddy,focus):
				# Pin the actual shooter to this handoff for the rest of
				# the turn, even if his update comes after the runner.
				guards[buddy.identity]=true
				ok=true
				break
		if not ok and s.support:ok=s.support.covers(s,u.team,m.at,focus)
		if not ok and u.link.covered_by>=0:
			for ally in s.groups[u.team]:
				if ally.id!=u.link.covered_by or ally.link.covering!=u.id or not ally.link.hold:continue
				for buddy in ally.people:
					if buddy.fired>=s.tick-10 and buddy.movement.backs(s,ally,buddy,focus):
						ok=true
						break
	screened[m.identity]=ok
	return ok

func room(s,u,m)->bool:
	if s.tick<m.mind.exchange.settle_until:return false
	if active and relieving>=0 and m.mind.exchange.taking_over==relieving:return false
	if not eligible(s,u,m) or movers.has(m.identity):return true
	return not posted(s,u,m) and movers.size()<capacity and (not m.settled or landed.get(m.identity,-1)<=s.tick)

# Reserve an actual post or one exposed bound. The first pair can
# break to nearby shelter before anyone has a clear shot. In open
# ground a new bound waits for real fire in the soldier's own sector.
func depart(s,u,m,shelter:bool,emergency=false)->bool:
	if not eligible(s,u,m) or movers.has(m.identity):return true
	if not room(s,u,m):return false
	var guard=guards.has(m.identity)
	if guard and (not shelter or m.settled or s.Relay.in_burst(s,m) or m.fired>=s.tick-5):return false
	var cover=supported(s,u,m)
	# A second man at a protected post waits for the exposed runner.
	# Never impose this wait on someone already out in the open.
	if not cover and not emergency and relieving>=0 and s.Default.covered(s,m):
		var first=s.contact_system.actors.get(relieving)
		if first and first.mind.exchange.partner<0 and first.mind.exchange.crossing(s,first):return false
	if not cover:
		if not shelter and not emergency:return false
		if movers.size()>=mini(2,capacity):return false
	if not shelter and not emergency and (m.decision.gun or m.pressure.pinned):return false
	reserve(s,m,shelter,cover)
	return true

func reserve(s,m,shelter:bool,backed:bool):
	movers[m.identity]=s.tick+4
	departures+=1
	if shelter:shelter_runs+=1
	elif backed:backed_runs+=1

# One short return to the rear of the line, never a new advance. A
# formation marker alone is insufficient. Find a real, stationary member
# ahead and end short of him, leaving room for his next movement.
func return_point(s,u,m,backed:bool,via=PackedVector2Array())->Vector2:
	var toward=m.at.direction_to(u.pos)
	var eye=s.behavior.Corner.origin(s,m)
	var anchor=.0
	var blocking=INF
	for mate in u.people:
		if mate==m or movers.has(mate.identity) or not s.Coordination.standing(mate):continue
		if mate.job or mate.hand or mate.at.distance_squared_to(mate.prev)>.003:continue
		var delta=mate.at-m.at
		var ahead=delta.dot(toward)
		if ahead<7. or absf(delta.cross(toward))>maxf(10.,ahead*.38):continue
		# A gunner can fall well behind while covering the last rush.
		# Use his own sight, including smoke and the far side of a wall.
		if not s.Mind.can_look(s,m,eye,mate.at):continue
		if s.behavior.Corner.screened(s,mate,eye) or not s.sight.observed(eye,mate.at):continue
		# A visible man in another file confirms our line, but do
		# not stop abreast of him if our own route is still open.
		anchor=maxf(anchor,ahead)
		if absf(delta.cross(toward))<2.2:blocking=minf(blocking,ahead)
	anchor=minf(anchor,blocking)
	if anchor<7.:return Vector2.INF
	var reach=minf(anchor-3.,minf(m.at.distance_to(u.pos)-4.,8.5 if backed else 6.))
	var best=Vector2.INF
	var score=-INF
	var radius=m.collision_radius()
	var side=toward.orthogonal()
	var focus=s.behavior.cover_focus(s,u,m)
	for length in [reach,reach*.7]:
		for offset in [.0,2.4,-2.4]:
			var p=m.at+length*toward+offset*side
			if not s.Assault.corridor(u,p) or not s.valid(p):continue
			if not s.spacing.clear_landing(p,radius):continue
			var space=s.spacing.room(u.team,m.identity,p,true,radius,2.2**2)
			if space<2.2**2:continue
			var risk=m.movement.risk(s.tick,m.at,p)
			if risk>(1.6 if backed else .5):continue
			var value=length+.14*minf(space,16.)-risk-absf(offset)*.25
			if focus.is_finite() and not s.sight.clear(p,focus):value+=3.
			if value>score and s.walls.clear_leg(s,m.at,p):
				best=p
				score=value
	if not best.is_finite():
		return route.around(s,u,m,toward,reach,backed,via)
	return best

# Recheck the same patch from each candidate. Looking above an obstacle
# is insufficient if a prone weapon would still fire into it or a friend.
func clear_shot(s,u,m,p:Vector2,aim:Vector2)->bool:
	var tip=s.Contact.Landing.muzzle(s,m,p,p.distance_to(aim),m.action.depth(m),aim)
	if s.Contact.Landing.masked(s,tip,aim,p):return false
	return s.Assault.Command.clear_lane(s,u,m,Vector2(tip.x,tip.z),tip.y,aim,1.04,p)

func shift_point(s,u,m,aim:Vector2)->Vector2:
	if s.tick<m.sense.lane.shift_after or not s.sight.observed(m.at,aim):return Vector2.INF
	var across=u.spread.flank(u,m,m.at.direction_to(aim))
	var radius=m.collision_radius()
	for gap in [1.7,-1.7,2.8,-2.8,3.7,-3.7]:
		var p=m.at+across*gap
		if u.mission and u.mission.restrict_position(u,m) and not u.mission.contains(p):continue
		if not m.sense.lane.crossing_clear(s,u,m,p,radius):continue
		if not s.Assault.corridor(u,p) or not s.spacing.clear_landing(p,radius):continue
		if s.spacing.room(u.team,m.identity,p,true,radius,2.2**2)<2.2**2:continue
		if m.movement.risk(s.tick,m.at,p)>.5 or not s.walls.clear_leg(s,m.at,p):continue
		if s.sight.observed(p,aim) and clear_shot(s,u,m,p,aim):return p
	return Vector2.INF

# Only after normal shelter and fire-team assignments. A rear gun with
# no shot can change position. A gun watching a partner, reloading or
# still engaging a target is not idle even between bursts.
func reconnect(s,u,overdue_only=false):
	if not active or s.tick<retry or waiting_since.is_empty() or returning>=0 or movers.size()>=capacity:return
	if not overdue_only:retry=s.tick+4
	var forward=s.Assault.direction(u)
	if forward.is_zero_approx():forward=u.pos.direction_to(u.mission.center)
	# A later roster entry can otherwise lose every opening to the
	# same few men. Keep the normal reaction order for brief stops.
	var waiting=waiting_since.keys()
	if waiting.size()>1:
		waiting.sort_custom(func(a,b):
			var first=mini(waiting_since[a],s.tick-LONG_WAIT)
			var second=mini(waiting_since[b],s.tick-LONG_WAIT)
			return first<second if first!=second else a<b)
	for id in waiting:
		if overdue_only and s.tick-waiting_since[id]<LONG_WAIT:continue
		var m=s.contact_system.actors.get(id)
		if not m or s.tick-waiting_since[id]<14+m.number%6 or not room(s,u,m):continue
		if m.seat>=0 or movers.has(id) or m.relay_role!=s.Relay.FREE or m.cover_for>=0 or m.tracking_step:continue
		if m.movement.bound_after>s.tick or s.tick-m.fired<=10:continue
		var behind=m.at.distance_squared_to(u.pos)>100. and (u.pos-m.at).dot(forward)>=6.
		# Before dispatching another wave, give a straggler who cannot
		# yet reach his own contact a chance to close the gap. Never
		# interrupt a gun in action or reserve a place just for waiting.
		if overdue_only:
			if not behind or m.aim_at.is_finite() or m.rival>=0:continue
			if s.tick-m.sense.observed>=15 or not m.sense.source.is_finite():continue
			if m.at.distance_to(m.sense.source)<=s.Gear.effective_reach(m):continue
		var aim=m.aim_at if m.aim_at.is_finite() else m.sense.obstruction
		var masked=m.sense.obstructed(s,m) and not clear_shot(s,u,m,m.at,aim)
		if not masked and (not behind or m.aim_at.is_finite()):continue
		if m.pressure.value>=s.Suppression.ALERT or m.notice_until>s.tick or m.pressure.last>=s.tick-9:continue
		if not s.Relay.available(m,s.tick) or not m.decision.willing(s,m,false) or s.Assault.posted(s,u,m):continue
		if m.rival>=0 and m.at.distance_squared_to(m.rival_pos)<s.Coordination.BUFFER**2:continue
		var intent=s.behavior.FOLLOW if behind else s.behavior.REFUGE
		if s.behavior.choose(s,u,m,u.pos if behind else m.at,false,Vector2.INF,false,intent):
			u.spread.rush(s,u,m,s.behavior.spots[m.seat],0)
		else:
			var backed=supported(s,u,m)
			# Never send a man alone across a known active lane.
			if not backed and s.tick-m.pressure.last<24:continue
			var p=shift_point(s,u,m,aim) if masked else Vector2.INF
			var lateral=p.is_finite()
			var via=PackedVector2Array()
			if not lateral and behind:
				var seen=s.tick-m.sense.observed<=20 and m.at.distance_to(m.sense.source)<=s.Gear.effective_reach(m)
				if not backed and (m.rival>=0 or seen):continue
				p=return_point(s,u,m,backed,via)
			if not p.is_finite():continue
			reserve(s,m,false,backed)
			if lateral:
				m.sense.lane.shift(s,u,m,p)
			else:
				s.spacing.claim(u.team,id,p)
				u.spread.rush(s,u,m,p,0)
				route.commit(m,via)
		guards.erase(id)
		if overdue_only:retry=s.tick+4
		returning=id
		returns+=1
		m.movement.bound_after=m.spread_until+9
		return

# First reaction and exposed runners get priority. Only one guard can
# hand over at a time, and only to a man already watching the approach.
func relieve(s,u):
	if not active or relieving>=0 or s.tick<relief_after or movers.size()>=capacity:return
	if not engaged(s,u) or u.gather>s.tick or u.spread.until>s.tick or u.shift_after>s.tick:return
	# One man's blocked lane must not waste a neighbour's opening.
	# Only the successful claimant consumes this squad's turn.
	var bids=[]
	for m in u.people:
		if not m.settled or m.seat<0:continue
		var value=m.mind.exchange.urgency(s,u,m)
		if is_finite(value):bids.append([value,m])
	bids.sort_custom(func(a,b):return a[0]>b[0] if a[0]!=b[0] else a[1].identity<b[1].identity)
	for item in bids:
		var pick=item[1]
		if pick.mind.exchange.try_step(s,u,pick):return
