extends RefCounted
## Contact changes the member's formation target, never the player's order.
## Use the same reservations on arrival, when holding and on the next bound.
var last_contact=-100
var until=-1
var starts=0
var pending_at=-1
var placed=0
var arrivals=0
var next_support=-1
var next_pair=-1
var next_fold=-1

# Snapshot both feet and intended destinations before anyone moves. A new
# claim is visible immediately, including to other squads on the same team.
class Space:
	const CLOSE_SQ=1.68**2
	const GROUP_SQ=2.1**2
	var feet=[{},{}]
	var goals=[{},{}]
	var posts=[{},{}]
	var squad={}
	var radii={}
	var wounded=PackedVector3Array()

	# The wounded have no destinations but still participate in Passage.
	# Keep their footprints separate from team spacing and firing posts.
	func clear_landing(p:Vector2,radius:float)->bool:
		for body in wounded:
			var gap=radius+body.z+.04
			if p.distance_squared_to(Vector2(body.x,body.y))<gap*gap:return false
		return true

	func prepare(s):
		squad.clear()
		radii.clear()
		wounded.clear()
		for side in 2:
			feet[side].clear()
			goals[side].clear()
			posts[side].clear()
		for u in s.units:
			if u.aboard:continue
			for m in u.people:
				if m.wounded>0. and not m.lost and not m.on_bed and not m.dragged:
					wounded.append(Vector3(m.at.x,m.at.y,m.collision_radius()))
				if u.kind!=s.Roster.INF or not s.Coordination.standing(m):continue
				squad[m.identity]=u.id
				radii[m.identity]=maxf(m.cover_radius,m.collision_radius())
				feet[u.team][m.identity]=m.at
				if m.movement.approach.goal.is_finite():claim(u.team,m.identity,m.movement.approach.goal)
				elif m.movement.landing.is_finite():claim(u.team,m.identity,m.movement.landing)
				elif m.seat>=0:
					claim(u.team,m.identity,s.behavior.spots[m.seat])
					if m.settled:posts[u.team][m.identity]=m.at
				elif m.escape:claim(u.team,m.identity,m.escape.goal)
				elif m.spread_until>s.tick:claim(u.team,m.identity,m.spread_goal)
				elif m.relay_role==s.Relay.TRAVEL:claim(u.team,m.identity,m.relay_point)
	func claim(team:int,id:int,p:Vector2):
		posts[team].erase(id)
		goals[team][id]=p
	# A third man can crowd a pair from either end. Count actual posts
	# for a move, intended stops for a bid, never both for the same man.
	# When already in place, let the outside man open up the interval.
	func group_peer(line:Dictionary,id:int,p:Vector2,outer_only=false)->int:
		var peer=-1
		for other in line:
			if other==id or p.distance_squared_to(line[other])>=GROUP_SQ:continue
			if peer>=0:return -1 if outer_only else peer
			peer=other
		if peer<0:return -1
		var q:Vector2=line[peer]
		for other in line:
			if other!=peer and other!=id and q.distance_squared_to(line[other])<GROUP_SQ:return peer
		return -1
	# Only another posted soldier can prompt a change of position.
	# A runner passing behind the wall must not dislodge its occupant.
	func close_post(team:int,id:int,p:Vector2)->int:
		var line=posts[team]
		for other in line:
			if other!=id and p.distance_squared_to(line[other])<CLOSE_SQ:return other
		return group_peer(line,id,p,true)
	# Give the edge of a neighbouring squad extra room, including the
	# place it is heading to. Emergency reactions can still use the gap.
	func room(team:int,id:int,p:Vector2,separate=false,radius=.0,interval_sq=.0)->float:
		var best=25.
		var here=feet[team]
		var next=goals[team]
		var own=squad.get(id) if separate else null
		for other in here:
			if other==id:continue
			var d=p.distance_squared_to(here[other])
			# A runner still needs collision clearance, but reserve the
			# wider firing interval only where he intends to stop.
			var post=p.distance_squared_to(next[other]) if next.has(other) else d
			if post<interval_sq:return -1.
			d=minf(d,post)
			if radius>.0:
				var minimum=radius+radii[other]+.035
				if d<minimum*minimum:return -1.
			if separate and own!=squad[other]:d*=.28
			best=minf(best,d)
		for other in next:
			if other==id or here.has(other):continue
			var d=p.distance_squared_to(next[other])
			if d<interval_sq:return -1.
			best=minf(best,d)
		return best

static func deployed(s,u)->bool:
	return s.Default.engaged(s,u) and u.stance!=s.Pose.GROUND and not (u.mission and u.mission.direct and u.alive<=1) and u.order not in ["撤回","重整"]

static func axis(s,u,m)->Vector2:
	var focus=s.behavior.cover_focus(s,u,m)
	if focus.is_finite() and focus.distance_squared_to(m.at)>.01:return m.at.direction_to(focus)
	return Vector2.from_angle(m.heading)

static func flank(u,m,front:Vector2)->Vector2:
	var side=front.orthogonal()
	var offset=(m.at-u.pos).dot(side)
	return -side if offset<-.4 or (absf(offset)<=.4 and m.identity%2) else side

# Apply the same corridor on the way out of a scatter as on the way in.
# The moving squad can turn while this man is still taking his first step.
static func lane_point(s,u,offset:Vector2)->Vector2:
	var point=u.pos+offset
	if u.mission and not u.mission.direct and not u.mission.defending and not u.mission.entered:
		var axis=s.Assault.direction(u) if s.Assault.wing(u) else u.pos.direction_to(u.mission.center)
		if s.Assault.wing(u) and not s.Assault.corridor(u,point):
			var across=u.mission.command.right
			point-=across*((point-u.pos).dot(across)+4.*u.mission.wing)
		var behind=-offset.dot(axis)
		if behind>3.5:point+=axis*(behind-3.5)
	if u.mission and (u.mission.direct or u.mission.defending) and u.mission.contains(u.pos):
		point=u.mission.center+(point-u.mission.center).limit_length(u.mission.radius-.45)
	return point

# No free frontal cover. Try a short fan around this member, keeping the
# gaps that exist already. A fallback in the open never counts as cover.
static func open_place(s,u,m,center:Vector2,goal:Vector2,advance:bool,commit=true,resuming=false)->Vector2:
	var front=axis(s,u,m)
	var lateral=flank(u,m,front)
	var limited=u.mission and u.mission.restrict_position(u,m)
	var local=s.Default.local_watch(s,u)
	if local:center=m.at
	# When scattering at range, keep an open route to the next hedge.
	# Do not send the rear rank backwards just for a wider interval.
	var approach=Vector2.ZERO
	if not advance and s.Default.attacking(u) and not u.mission.catch_up and not u.link.blocked and u.link.gap>s.Coordination.HOLD and not m.decision.gun and m.pressure.value<s.Suppression.ALERT:
		# The first leg of a turning squad can be almost perpendicular
		# to its objective. Spread between those two directions.
		approach=(s.Assault.direction(u)+u.pos.direction_to(u.mission.center)*2.).normalized()
	var best=-INF
	# Only a moving line will immediately reclaim a marching offset.
	# A soldier scattering under close fire needs the clearest way out.
	var moving_lane=not advance and s.Default.attacking(u) and not u.mission.catch_up and not u.path.is_empty() and not u.link.hold and not u.contact_hold and not u.link.blocked and u.link.gap>s.Coordination.HOLD
	# If every destination is occupied, hold this step. The relay
	# checks actual displacement before it can complete a handoff.
	var result=m.at
	var bias=clampf((m.nerve-1.)*.71,-.21,.21)
	for k in 25:
		var ring=0. if k==0 else (2.85 if k<=12 else 5.35)
		var dir=lateral.rotated((k-1)*PI/6.+bias)
		var p=goal+dir*ring
		if p.distance_squared_to(center)>114. or p.distance_squared_to(m.at)>86.:continue
		if limited and not u.mission.contains(p):continue
		if local and not s.Default.nearby(m,p):continue
		if u.link.blocked and not u.link.breach and (p-u.pos).dot(u.line_dir)>3.4:continue
		if m.rival_pos.is_finite() and not u.link.breach and p.distance_squared_to(m.rival_pos)<minf(s.Assault.buffer(u,s.Coordination.BUFFER)**2,m.at.distance_squared_to(m.rival_pos)):continue
		if advance and ((p-m.at).dot(center-u.pos)<.0 or not s.Assault.corridor(u,p)):continue
		if resuming:
			if (p-m.at).dot(m.at.direction_to(goal))<1. or p.distance_squared_to(m.at)>5.**2:continue
			if (p-m.at).dot(m.at.direction_to(u.mission.center))<.4 or not s.walls.clear_leg(s,m.at,p):continue
		if not s.valid(p) or not s.walls.room_for_feet(p):continue
		if not s.spacing.clear_landing(p,s.traffic.landing_radius(s,u,m,false)):continue
		var room=s.spacing.room(u.team,m.identity,p,not limited)
		if advance and room<5.29:continue
		var move=p-goal
		var score=minf(19.,room)-.31*move.length_squared()-.77*absf(move.dot(front))+.71*move.dot(lateral)
		if not approach.is_zero_approx():
			score+=3.2*clampf(move.dot(approach),-4.,2.5)
		if moving_lane and k:
			# Prefer an interval the soldier can keep. A spot outside the
			# moving lane used to send him out, then immediately back again.
			var follow=lane_point(s,u,(p-u.pos).limit_length(8.6))
			var back=(p-follow).dot(m.at.direction_to(p))
			if back>1.:score-=minf(18.,(back-1.)*3.)
		if not u.mission or not u.mission.direct:score-=m.movement.risk(s.tick,m.at,p)
		if score<=best or not s.sight.clear(m.at,p):continue
		if not s.valid(m.at.lerp(p,.25)) or not s.valid(m.at.lerp(p,.5)) or not s.valid(m.at.lerp(p,.75)):continue
		result=p
		best=score
	if commit:
		s.spacing.claim(u.team,m.identity,result)
		m.field_offset=(result-center).limit_length(8.6)
	return result

# Check from the actual feet, also when an overwatch assignment or a
# stationary squad marker bypasses the usual personal movement pass.
func alternative(s,u,m)->bool:
	if m.seat>=0 or m.movement.check_refuge>s.tick or m.preference!=s.Pose.FREE or u.stance!=s.Pose.FREE:return false
	if not deployed(s,u) or (u.mission and (u.mission.direct or u.mission.catch_up)):return false
	if m.cover_for>=0 or m.bypass or m.cast or m.refill_left or not s.Relay.available(m,s.tick) or s.Relay.in_burst(s,m):return false
	var support=m.relay_role==s.Relay.SUPPORT
	if not support and m.relay_role!=s.Relay.FREE:return false
	if support:
		if s.tick<next_support or s.tick-m.fired<=1:return false
		if s.tick-m.fired<=12 and not m.movement.backed(s,u,m,s.behavior.cover_focus(s,u,m)):return false
	m.movement.check_refuge=s.tick+6+m.identity%4
	if not s.behavior.choose(s,u,m,m.at,false,Vector2.INF,false,s.behavior.REFUGE):return false
	if support:
		m.relay_point=s.behavior.spots[m.seat]
		m.relay_stop=0
		next_support=s.tick+12
	return true

# Send only men with a free route. A nearby impact can start a lateral
# break; a distant contact needs a forward bound or an actual firing post.
# The landing is a temporary movement claim, never an invented cover slot.
static func break_route(s,u,m,impact=false)->Vector2:
	if not s.Default.attacking(u) or u.alive<2 or m.preference!=s.Pose.FREE or u.stance!=s.Pose.FREE:return m.at
	if u.mission.catch_up or u.link.breach or m.pressure.pinned or m.movement.bound_after>s.tick:return m.at
	if m.cast or m.cover_for>=0 or m.refill_left or m.decision.gun or m.energy<.35:return m.at
	if not impact and ((u.lead>=0 and m==u.people[u.lead]) or s.Relay.in_burst(s,m)):return m.at
	var source=s.behavior.cover_focus(s,u,m)
	if not source.is_finite() or m.at.distance_squared_to(source)<s.Coordination.BUFFER**2:return m.at
	var forward=m.at.direction_to(u.mission.center)
	var incoming=m.at.direction_to(source)
	var flank_dir=flank(u,m,incoming)
	var halted=u.link.blocked or u.link.hold or u.contact_hold
	var stop_axis=u.line_dir if not u.line_dir.is_zero_approx() else incoming
	var limit=maxf(3.3,(m.at-u.pos).dot(stop_axis))
	var best=m.at
	var score=-INF
	var reach=(5.4 if impact else 6.7)+m.decision.initiative*1.9
	for angle in [.43,-.49,.88,-.95,1.30,-1.34,1.57,-1.57]:
		var direction=incoming*cos(angle)+flank_dir*sin(angle)
		if not halted and direction.dot(forward)<.12:continue
		for run in [reach,reach*.63]:
			var p=m.at+run*direction
			if halted and (p-u.pos).dot(stop_axis)>limit:continue
			if (p-u.pos).length_squared()>11.4**2 or p.distance_squared_to(source)<s.Coordination.BUFFER**2:continue
			if not s.Assault.corridor(u,p) or not s.valid(p) or not s.walls.room_for_feet(p):continue
			var room=s.spacing.room(u.team,m.identity,p,true,m.collision_radius(),2.05**2)
			if room<2.05**2 or not s.spacing.clear_landing(p,m.collision_radius()):continue
			var weight=.48*minf(room,15.)+direction.dot(forward)*run*.72+absf(sin(angle))*(4. if impact else 1.5)
			if angle>0.:weight+=1.
			if impact:weight+=clampf((p-m.near_point).length()-run,-2.,2.)
			weight-=m.movement.risk(s.tick,m.at,p)
			if not s.sight.clear(p,source):weight+=6.
			if weight<=score or not s.walls.clear_leg(s,m.at,p):continue
			weight-=m.mind.terrain.exposure(s,m,p,source)
			if weight<=score:continue
			best=p
			score=weight
	if best!=m.at:
		if not u.element.depart(s,u,m,false,impact):return m.at
		s.spacing.claim(u.team,m.identity,best)
		m.field_offset=best-u.pos
		m.movement.bound_after=s.tick+16+roundi(16.*(1.-m.decision.initiative))+m.number%6
	return best

static func rush(s,u,m,p:Vector2,delay:int):
	m.spread_goal=p
	m.spread_at=s.tick+delay
	# Expiry guards against a stuck foot. Reaching the actual destination,
	# a threat or a new order can end the bound much sooner.
	var limit=64 if m.seat>=0 else 38
	if u.mission and u.mission.approach:
		limit=154 if m.seat>=0 and m.movement.long_dash else 64
	m.spread_until=m.spread_at+clampi(ceili(m.at.distance_to(p)*3.4)+5,10,limit)
	if m.seat<0:m.detour.clear()
	m.shift_goal=Vector2.INF
	s.contact_system.release(m,s.tick+1)


# Commit a supported formation correction to one real landing. A
# moving slot is only a direction, never a new destination each frame.
# Take an available shelter first. Across bare ground the man must see
# a clear leg with space at its end, still within the current stop line.
func follow_step(s,u,m,slot:Vector2)->Vector2:
	var team=u.element
	if not team.eligible(s,u,m) or m.relay_role!=s.Relay.FREE or m.spread_until>s.tick:return slot
	if m.avoiding() or m.cover_for>=0 or m.refill_left or m.cast or s.Relay.in_burst(s,m):return m.at
	if not team.room(s,u,m):return m.at
	# A move into real protection can start before a covering burst.
	# Let the existing local search rate-limit bids across both passes.
	if alternative(s,u,m):
		var post=s.behavior.spots[m.seat]
		rush(s,u,m,post,0)
		return post
	if team.guards.has(m.identity) or m.decision.gun or not s.Relay.available(m,s.tick):return m.at
	if not team.supported(s,u,m):return m.at
	if not m.decision.willing(s,m,false):return m.at
	var next=m.movement.next_leg(s,m,slot)
	var axis=s.Assault.direction(u)
	if axis.is_zero_approx():axis=u.pos.direction_to(u.mission.center)
	var forward=m.at.direction_to(next)
	var gap=m.at.distance_to(next)
	var waiting=u.link.hold or u.link.blocked or u.contact_hold
	var leader=(m.at-u.pos).dot(axis)
	# A member already abreast of the line can extend through a gap
	# while under cover, without returning to his old marching slot.
	if not waiting and leader<3. and (gap<3. or forward.dot(axis)<.18) and next==slot:
		forward=(axis+.34*forward).normalized()
		gap=4.5
	if gap<1.6:return slot
	var landing=Vector2.INF
	var best=-INF
	var danger=m.mind.terrain.bearing(s,m)
	var across=flank(u,m,forward)
	for length in [minf(gap,7.5),minf(gap*.68,4.2)]:
		for offset in [.0,2.4,-2.4]:
			var p=m.at+length*forward+offset*across
			if length<1.55 or not s.valid(p) or not s.Assault.corridor(u,p):continue
			if waiting and (p-u.pos).dot(axis)>maxf(2.,leader):continue
			if u.link.blocked and (p-u.pos).dot(u.line_dir)>3.4:continue
			if m.rival>=0 and p.distance_squared_to(m.rival_pos)<s.Assault.buffer(u,s.Coordination.BUFFER)**2:continue
			if not s.spacing.clear_landing(p,s.traffic.landing_radius(s,u,m,false)):continue
			var room=s.spacing.room(u.team,m.identity,p,true,m.collision_radius(),2.3**2)
			if room<2.3**2:continue
			var risk=m.movement.risk(s.tick,m.at,p)
			var score=length+.16*minf(room,16.)-.42*absf(offset)-risk
			if score<=best or risk>2. or not s.walls.clear_leg(s,m.at,p):continue
			score-=m.mind.terrain.exposure(s,m,p,danger)
			if score<=best:continue
			landing=p
			best=score
	# Never stall on an obstacle. A grid bend, bypass or vault may be
	# required before any of the short straight legs become reachable.
	if not landing.is_finite():return slot
	if not team.depart(s,u,m,false):return m.at
	s.spacing.claim(u.team,m.identity,landing)
	m.field_offset=(landing-u.pos).limit_length(8.6)
	rush(s,u,m,landing,0)
	m.space_after=m.spread_until+5
	return landing

func dispatch(s,u,m,first:bool)->bool:
	if not u.element.room(s,u,m):return false
	var side=flank(u,m,axis(s,u,m))
	var q=m.at+side*(2.25+.65*float(m.identity%3))
	if not s.behavior.choose(s,u,m,q,false,Vector2.INF,true):alternative(s,u,m)
	if m.seat>=0:
		q=s.behavior.spots[m.seat]
		m.field_offset=(q-u.pos).limit_length(8.6)
		placed+=1
	else:
		q=break_route(s,u,m) if first else m.at
		if q==m.at:
			if not u.element.depart(s,u,m,false):return false
			q=open_place(s,u,m,u.pos,m.at,false)
	m.space_after=s.tick+16+(m.identity*7)%9
	if q.distance_squared_to(m.at)<.15:return false
	rush(s,u,m,q,m.decision.scatter_delay(s,m) if first else 0)
	return true

# A rifleman caught between two waves can miss a handoff. Check the
# direction of real friendly fire, then move one pair at most. A vacant
# post always wins. In open ground the next leg must make progress.
func follow_fire(s,u):
	if not s.Default.attacking(u) or s.tick<next_pair or u.alive<3 or u.link.breach or u.mission.catch_up:return
	if u.path.is_empty():return
	var halt=u.link.hold or u.contact_hold or u.link.blocked
	next_pair=s.tick+4
	var running=0
	var guarding=0
	var ready=[]
	for m in u.people:
		if not s.Coordination.standing(m):continue
		if m.spread_until>s.tick or m.relay_role==s.Relay.TRAVEL or (m.seat>=0 and not m.settled):
			running+=1
			continue
		if m.relay_role==s.Relay.SUPPORT:guarding+=1
		if m.seat>=0 or (m.motion.y<.68 and not u.element.kneeling(s,m)) or m.relay_role not in [s.Relay.FREE,s.Relay.SUPPORT]:continue
		if m.decision.gun or m.preference!=s.Pose.FREE or m.pressure.value>=s.Suppression.ALERT:continue
		if not s.Relay.available(m,s.tick) or not m.decision.willing(s,m,false):continue
		if s.tick-m.fired<5 or s.tick<m.movement.bound_after or m.at.distance_squared_to(u.pos)>100.:continue
		var focus=s.behavior.cover_focus(s,u,m)
		if not focus.is_finite() or not m.movement.backed(s,u,m,focus):continue
		ready.append(m)
	if ready.is_empty() or running>=maxi(2,ceili(u.alive*.38)):return
	ready.sort_custom(func(a,b):return a.fired<b.fired if a.fired!=b.fired else a.identity<b.identity)
	var count=0
	for m in ready:
		var guard=m.relay_role==s.Relay.SUPPORT
		if guard and (guarding<3 or s.tick-m.fired<=9 or m.sense.holding(s,u,m)):continue
		var q=m.at+3.*m.at.direction_to(u.mission.center)
		if s.behavior.choose(s,u,m,q,false,Vector2.INF,true,s.behavior.REFUGE):
			q=s.behavior.spots[m.seat]
		else:
			if halt and m.notice_until<=s.tick:continue
			q=break_route(s,u,m)
			if q==m.at:continue
		if guard:
			s.Relay.clear_member(m)
			guarding-=1
		rush(s,u,m,q,count*3)
		m.space_after=m.spread_until+8
		next_pair=s.tick+14
		count+=1
		if count>=2 or count*3>=u.alive:break


# A personal dash or a relief run may start after the squad's turn.
# Count the first actual stride of that response on the following tick.
# A reservation, a shove sideways or a pre-contact run is insufficient.
func note_stride(t,m):
	if pending_at<0 or m.spread_at<pending_at or t<=m.spread_at or t>m.spread_until:return
	var step=m.at-m.prev
	if step.length_squared()<.0004 or step.dot(m.spread_goal-m.prev)<=.0:return
	pending_at=-1
	starts+=1

func begin(s,u):
	if u.mission and u.mission.approach:
		# Initial dispersion has priority. During subsequent waves do
		# not give every opening to the same men at the head of the file.
		if s.tick-last_contact<=37 and s.tick>=until and s.tick>=u.mission.approach.next_check:
			u.element.reconnect(s,u,true)
		u.mission.approach.dispatch(s,u)
	if not deployed(s,u):
		until=-1
		return
	var fresh=s.tick-last_contact>37
	if fresh:pending_at=s.tick
	last_contact=s.tick
	var count=0
	var options=[]
	for m in u.people:
		if not s.Default.warned(s,u,m):continue
		if pending_at>=0:note_stride(s.tick,m)
		# The first man who sees the enemy does not consume his mates'
		# opportunity to scatter when their own warning reaches them.
		var reacting=fresh or (s.Default.attacking(u) and s.tick-m.movement.alerted>37)
		m.movement.alerted=s.tick
		if u.element.active and not u.element.room(s,u,m):continue
		if m.seat<0 and not reacting and s.tick>=m.movement.check_refuge and s.Default.exposed(s,u,m):
			if alternative(s,u,m):continue
			if s.tick>=next_fold and m.mind.terrain.seek(s,u,m):
				next_fold=s.tick+5
				continue
		if m.seat>=0 or not s.Relay.available(m,s.tick) or m.relay_role!=s.Relay.FREE or m.evade!=s.Reflex.CLEAR:continue
		if m.at.distance_squared_to(u.pos)>132.25 and not s.Default.local_watch(s,u):continue
		# A member with a clear view can cover the first rush. In a
		# sudden close contact, stay off the path of the backing men.
		# Normal cover searches and incoming-round reactions still run.
		if u.link.gap<16. and m.rival>=0:continue
		if reacting and not s.Default.guarding(u) and m.aim_at.is_finite() and (m.kit in [s.Roster.SUPPORT,s.Roster.US_SUPPORT,s.Roster.AUTO] or m.number==0):
			m.space_after=s.tick+14
			continue
		if not reacting:
			if s.tick<m.space_after or count>=2:continue
			m.space_after=s.tick+6+m.identity%5
			if s.spacing.room(u.team,m.identity,m.at,not (u.mission and (u.mission.direct or u.mission.defending)))>=9.:continue
			if m.fired>=s.tick-5 or m.refill_left>0:continue
		if reacting and (s.Default.attacking(u) or s.Default.local_watch(s,u)):
			# Give the nearest runner first refusal. A soldier further back
			# must not run across his path just because he is first on the roster.
			var p=s.behavior.preview(s,u,m,m.at,false,true)
			var cost=m.at.distance_squared_to(p) if p.is_finite() else INF
			if u.element.guards.has(m.identity) and cost<42.:cost*=.2
			options.append([cost,m])
		elif dispatch(s,u,m,reacting):count+=1
	if not options.is_empty():
		options.sort_custom(func(a,b):return a[0]<b[0] if a[0]!=b[0] else a[1].identity<b[1].identity)
		for item in options:
			if dispatch(s,u,item[1],true):count+=1
	if not fresh and s.tick>=until:
		follow_fire(s,u)
		u.element.reconnect(s,u)
		# The assault element owns its moves. An independent sentry
		# can also clear a blocked line after the normal cover search.
		if not u.element.active and u.path.is_empty() and count==0:
			for m in u.people:
				if m.sense.lane.sentry(s,u,m):break
	# A late warning can reach the first runner several ticks after
	# contact. Record the actual dispatch, without restarting the halt.
	if pending_at>=0 and count>0:
		pending_at=-1
		starts+=1
		if fresh:until=s.tick+14
		u.relay.retry_at=maxi(u.relay.retry_at,until)

func moving(s,u,m):
	if m.spread_until<=s.tick:
		m.spread_until=-1
		return false
	var advancing=u.mission and u.mission.approach and s.Default.attacking(u)
	if (not deployed(s,u) and not advancing) or (m.pressure.pinned and m.seat<0) or m.job or m.hand or m.avoiding() or m.down>.01 or m.yielding or m.hesitate>s.tick or m.stagger_until>s.tick:
		m.spread_until=-1
		return false
	if m.at.distance_squared_to(m.spread_goal)<m.arrival_sq(.18):
		if m.seat<0 and m.mind.exchange.fold:m.mind.exchange.arrive(s,u,m)
		if m.seat>=0 and not m.settled:
			m.settled=true
			s.behavior.count_arrived+=1
			arrivals+=1
		m.spread_until=-1
		return false
	return true
