extends RefCounted
## A single per-unit decision, made before any member moves. Positions,
## activity and focus come from the previous completed simulation tick.
## No view state or random draws. Never retain a member or a unit reference.
const Partner=preload("res://src/partner_motion.gd")
enum { FREE, SUPPORT, WAIT, TRAVEL, SETTLE }
const Approach=preload("res://src/close_approach.gd")
var finishing=false
var active=false
var started=false
var moving_side=1
var since=0
var quiet=0
var probing:=false
var probe_after:=-1
var probes:=0
var probe_swaps:=0
var probe_until:=-1
var retry_at=0
var remaining=.0
var destination=Vector2.ZERO
var handoffs=0
var steps=0
var escapes=0
var support_count=0
var forward_count=0
var settled_count=0
var linking=false
var closing=false
var rolling_id=-1
var rolling_until=-1

static func clear_member(m):
	m.movement.cancel()
	m.movement.approach.clear()
	if m.relay_role!=FREE:m.detour.clear()
	m.relay_side=-1
	m.relay_role=FREE
	m.relay_stop=0
	m.relay_depart=-1
	m.relay_point=Vector2.INF
	m.relay_start=Vector2.INF

func reset(u,t:int,delay:int=0):
	if active:
		for m in u.people:
			if m.relay_role!=FREE:
				clear_member(m)
	active=false
	probing=false
	finishing=false
	linking=false
	closing=false
	started=false
	remaining=.0
	quiet=0
	retry_at=t+delay
	support_count=0
	forward_count=0
	settled_count=0
	rolling_id=-1
	rolling_until=-1

static func available(m,t:int,continuing=false) -> bool:
	if m.pressure.pinned:return false
	if m.turn.post>=0 and m.relay_role==FREE:return false
	# Let an unassigned walker finish rounding the end before selecting
	# them for a new bound. An existing bound may itself include a detour.
	if m.relay_role==FREE and (m.bypass or (not continuing and m.seat>=0 and not m.settled)):return false
	return not m.vault and m.spread_until<=t and not m.avoiding() and not m.lost and m.hp>.0 and m.wounded<=.0 and m.down<=.01 and m.job==0 and m.hand==0 and not m.on_bed and not m.helping and not m.yielding and m.work_pose<.12 and m.farewell_until<=t and m.stagger_until<=t and m.hesitate<=t

static func ready(m) -> bool:
	if m.ammo<=0 or (m.seat>=0 and not m.settled) or m.relay_stop<2 or m.lift<.8 or m.brace>=.1 or not m.aim_at.is_finite():return false
	return (m.mark!=-1 or m.watching!=-1) and absf(angle_difference(m.heading,(m.aim_at-m.at).angle()))<.29

static func in_burst(s,m)->bool:
	return m.mark>=0 and m.sequence_left>0 and m.sequence_left<s.Gear.TRAIN[m.kit]

# Ease out of a stride without locking the boots to a moving formation.
static func stop_point(s,m) -> Vector2:
	var slide=(m.at-m.prev).limit_length(.29)
	var p=m.at+slide*.89
	if not s.valid(p) or not s.sight.clear(m.at,p):return m.at
	return p

func join(s,m,side:int):
	m.relay_side=side
	m.relay_role=WAIT if side==moving_side else SUPPORT
	m.relay_point=stop_point(s,m)
	m.relay_start=m.at
	m.relay_stop=0
	m.detour.clear()
	m.shift_goal=Vector2.INF
	m.beat_until=-1
	m.move_style=0
	if m.relay_role==SUPPORT and m.seat>=0 and not m.settled:
		m.relay_point=s.behavior.spots[m.seat]
	if m.relay_role==WAIT:s.contact_system.release(m,s.tick+1)

# Form the moving element from the actual people on this approach. A
# shooter can change roles once a teammate has taken over, never mid-burst.
static func fire_value(s,m)->float:
	var gun=m.kit in [s.Roster.AUTO,s.Roster.SUPPORT,s.Roster.US_SUPPORT]
	if m.ammo<=0 or m.refill_left or m.cast:return .0
	var aiming=m.aim_at.is_finite() and (m.mark>=0 or m.watching>=0)
	var score=(1.3+m.lift if aiming else .0)+(.7 if m.settled else .0)
	if s.tick-m.fired<=12:score+=1.6
	if gun:score+=2.3 if aiming else .6
	return score

func select_movers(s,u,group:Array,swap:bool)->Array:
	var candidates=[]
	var movers=[]
	var front=s.Assault.direction(u)
	var anchor=null
	var strongest=-INF
	for m in group:
		var value=fire_value(s,m)
		if value>strongest:
			strongest=value
			anchor=m
		if swap and m.relay_role!=SUPPORT:continue
		if s.Assault.posted(s,u,m):continue
		if u.element.active and (u.element.guards.has(m.identity) or not u.element.room(s,u,m)):continue
		if not m.cast and not m.refill_left and not in_burst(s,m):candidates.append(m)
	var size=mini(3,ceili(group.size()*.32))
	if group.size()<=3:size=1
	# Leave at least one gun in position. On a handover the newly arrived
	# element can provide that gun, letting the old support move up.
	if not swap or candidates.size()>1:candidates.erase(anchor)
	var options={}
	var used={}
	var crowded={}
	for m in candidates:
		if m.settled and s.spacing.close_post(u.team,m.identity,m.at)>=0:crowded[m.identity]=true
		var at=s.behavior.spots[m.seat] if m.seat>=0 and not m.settled else Vector2.INF
		if not at.is_finite() and u.mission and not u.mission.direct and not u.mission.defending:
			at=s.behavior.preview(s,u,m,m.at+front*4.,true)
		if at.is_finite() and (at-m.at).dot(front)>.5:options[m.identity]=at
	while movers.size()<size and not candidates.is_empty():
		var chosen=null
		var best=-INF
		for m in candidates:
			var protected_path=options.has(m.identity) and not used.has(options[m.identity])
			if not m.decision.willing(s,m,protected_path):continue
			# Split a close pair on the next covered handoff. Never
			# assign both neighbours to leave their post on this bound.
			var paired=crowded.has(m.identity)
			if paired:
				var leaving=false
				for peer in movers:
					if peer.settled and m.at.distance_squared_to(peer.at)<s.spacing.CLOSE_SQ:
						leaving=true
						break
				if leaving:continue
			var lag=clampf((u.pos-m.at).dot(front),-6.,8.)
			var score=.42*lag+1.2*m.energy-.79*fire_value(s,m)-.91*m.strain
			score+=m.decision.bid(m)
			if protected_path:
				score+=8.
				if paired and not m.decision.gun:score+=3.
			elif m.settled:score-=2.4
			if movers.size()>0:
				var gap=m.at.distance_to(movers[0].at)
				score-=.34*absf(gap-3.8)
			if score>best:
				chosen=m
				best=score
		if chosen==null:break
		movers.append(chosen)
		if options.has(chosen.identity):used[options[chosen.identity]]=true
		candidates.erase(chosen)
	return movers

func begin(s,u):
	var group=[]
	for m in u.people:
		if available(m,s.tick) and m.at.distance_squared_to(u.pos)<=112.:group.append(m)
	if group.size()<2:return
	var movers=select_movers(s,u,group,false)
	if movers.is_empty():return
	active=true
	started=false
	since=s.tick
	quiet=0
	moving_side=1
	for m in group:
		join(s,m,1 if movers.has(m) else 0)
		if u.mission and m.relay_role==SUPPORT and m.seat<0 and not m.cast and not in_burst(s,m):
			s.behavior.choose(s,u,m,m.at,false,Vector2.INF,false,s.behavior.OVERWATCH)
			if m.seat>=0:m.relay_point=s.behavior.spots[m.seat]
	Partner.pair(s,u)

# Sample a fixed place on the current order's polyline. The shared unit
# marker can advance only that far before the movers actually settle.
func next_place(u):
	var p=u.pos
	remaining=.0
	var span=3.08+.18*(u.id%3)
	if u.mission and (u.mission.wing or u.mission.command.in_pursuit(u)):span=5.8
	if u.mission and not u.mission.direct and not u.mission.defending:
		var lag=(u.pos-u.link.center).dot(u.pos.direction_to(u.dest))
		span*=lerpf(1.,.42,smoothstep(3.,6.8,lag))
	for point in u.path:
		var d=p.distance_to(point)
		var part=minf(d,span-remaining)
		p=p.move_toward(point,part)
		remaining+=part
		if remaining>=span-.001:break
	destination=p

func has_cover(s,u)->bool:
	# Test the element staying behind, not a rifleman about to depart.
	for guard in u.people:
		if guard.relay_side!=1-moving_side:continue
		var focus=u.mission.plan_state.sector if u.mission.plan_state.active else u.link.other
		if guard.movement.holds_lane(s,u,guard,focus):return true
		if not s.Coordination.provides_fire(s,u,guard):continue
		if u.mission.plan_state.active and not s.Coordination.Support.in_sector(s,u,guard,u.mission.plan_state.sector):continue
		if not u.link.other.is_finite() or guard.aim_at.distance_to(u.link.other)<=18.:return true
	return covering_peer(s,u)

# Reserve the next piece of cover before a rifleman vacates his wall.
# The nearest available soldier gets first refusal on contested spaces.
func reserve_bound(s,u)->bool:
	if not u.spread.deployed(s,u) or not u.mission or u.mission.direct or u.mission.defending:return false
	var front=s.Assault.direction(u)
	var candidates=[]
	var reserved={}
	var fallback=null
	var cost=INF
	var screened=s.Default.attacking(u) and not u.link.breach and not u.mission.catch_up and u.lead>=0 and has_cover(s,u)
	for m in u.people:
		if m.relay_side!=moving_side:continue
		if m.seat>=0 and not m.settled and (s.behavior.spots[m.seat]-m.at).dot(front)>=.5:
			reserved[m.identity]=true
			continue
		var goal=m.at+front*maxf(3.,remaining)
		var intent=s.behavior.COVER_BOUND if screened else s.behavior.NORMAL
		var p=s.behavior.preview(s,u,m,goal,true,false,intent)
		if screened and not p.is_finite():
			intent=s.behavior.NORMAL
			p=s.behavior.preview(s,u,m,goal,true)
		if p.is_finite():candidates.append([m.at.distance_squared_to(p),m,goal,intent])
		# If the next patch really is bare, expose just one volunteer.
		# Prefer someone already in the open to a posted gun.
		var value=fire_value(s,m)+(8. if m.settled else .0)-m.decision.bid(m)
		if value<cost:
			fallback=m
			cost=value
	candidates.sort_custom(func(a,b):return a[0]<b[0])
	for pair in candidates:
		var runner=pair[1]
		if runner.movement.can_stage(s,u,runner):
			var p=s.behavior.preview(s,u,runner,pair[2],true,false,pair[3])
			if p.is_finite() and (p-runner.at).dot(front)>=.5:
				runner.movement.stage(s,u,runner,pair[2],p,pair[3])
				reserved[runner.identity]=true
		elif s.behavior.choose(s,u,runner,pair[2],true,Vector2.INF,false,pair[3]) and (s.behavior.spots[runner.seat]-runner.at).dot(front)>=.5:
			reserved[runner.identity]=true
	# Beyond the close-contact survey a squad can already be under
	# effective fire. Let its chosen element cross the bare interval
	# together only while a real covering weapon is engaging. A posted
	# rifleman keeps his wall until he can reserve the next one.
	var crossing=false
	if screened and not u.link.hold and u.link.gap>s.Coordination.RELEASE:
		for m in u.people:
			if m.relay_side!=moving_side or m.seat>=0 or m.decision.gun:continue
			if m.pressure.value>=s.Suppression.ALERT or not m.decision.willing(s,m,false):continue
			if (m.at-u.pos).dot(front)>4.:continue
			# Finding a single vacant foxhole need not send the entire
			# second rifle group back to the ground. The chosen movers
			# can keep their intervals under a confirmed covering weapon.
			var focus=s.behavior.cover_focus(s,u,m)
			if not reserved.is_empty() and not crossing:
				if not focus.is_finite() or not m.movement.backed(s,u,m,focus):continue
			reserved[m.identity]=true
			crossing=true
	if reserved.is_empty():
		if not fallback:return false
		reserved[fallback.identity]=true
	for m in u.people:
		if m.relay_side==moving_side and not reserved.has(m.identity):
			m.relay_side=1-moving_side
	return crossing

func start_step(s,u,swap:bool):
	if swap:
		var group=[]
		for m in u.people:
			if m.relay_side>=0:group.append(m)
		var movers=select_movers(s,u,group,true)
		if movers.is_empty():
			if s.tick-since>=58:reset(u,s.tick,4)
			return
		moving_side=1-moving_side
		for m in group:m.relay_side=moving_side if movers.has(m) else 1-moving_side
		handoffs+=1
	steps+=1
	since=s.tick
	started=true
	next_place(u)
	var crossing=reserve_bound(s,u)
	var departures=[]
	for i in u.people.size():
		var m=u.people[i]
		if m.relay_side<0:continue
		if m.seat<0 or m.settled:m.detour.clear()
		if m.relay_side==moving_side and u.element.active:
			var landing=s.Default.seeking(m) or m.movement.proposal.is_finite()
			if not u.element.depart(s,u,m,landing):m.relay_side=1-moving_side
		if m.relay_side!=moving_side:
			if m.movement.proposal.is_finite():m.movement.cancel()
			# Preserve a finished foot plant and action across the handoff.
			if m.relay_role!=SUPPORT:
				if m.seat>=0 and not m.settled:
					# The other runner may have arrived first. Finish this
					# reserved route instead of stopping short in the open.
					m.relay_point=s.behavior.spots[m.seat]
				else:m.relay_point=m.at if m.relay_stop>0 else stop_point(s,m)
			m.relay_role=SUPPORT
			if m.seat<0 and not m.cast and not in_burst(s,m):
				s.behavior.choose(s,u,m,m.at,false,Vector2.INF,false,s.behavior.OVERWATCH)
				if m.seat>=0:m.relay_point=s.behavior.spots[m.seat]
			continue
		m.relay_stop=0
		var front=s.Assault.direction(u)
		var staged=m.movement.can_stage(s,u,m)
		if not staged and m.seat>=0 and (m.settled or (s.behavior.spots[m.seat]-m.at).dot(front)<.5):
			s.behavior.release(m)
		m.relay_start=m.at
		m.relay_depart=m.decision.depart(s,m)
		# Only stagger neighbours sharing a route. Opposite flanks need
		# not wait for each other or for an arbitrary roster number.
		for peer in departures:
			if m.at.distance_squared_to(peer.at)<8. and abs(m.relay_depart-peer.relay_depart)<2:
				m.relay_depart=peer.relay_depart+2
		if m.cue_role==Partner.ACK:m.relay_depart=maxi(m.relay_depart,m.cue_start+7)
		departures.append(m)
		# Limit formation corrections across corners. Preserve the requested
		# route, formation and the original grid collision solver.
		var slot=s.formation_point(u,m,i)
		var lag=(u.pos-m.at).dot(front)
		var move=(slot-m.at).limit_length(3.65)
		if lag>3.:
			# A position chosen during the first scatter can be well behind
			# this bound. Recover depth without cutting across a buddy's lane.
			move+=front*clampf(lag-2.-move.dot(front),.0,4.25)
		var goal=m.at+(destination-u.pos)+move
		if crossing and m.seat<0:
			# Keep each runner in his lane. The normal fan still checks
			# reservations, the order corridor and the actual path.
			var stride=clampf(6.5+lag*.6,4.5,8.)
			goal=m.at+front*stride+move.slide(front).limit_length(1.5)
		m.relay_point=goal if s.valid(goal) else s.nearest(goal)
		if staged:
			if not m.movement.proposal.is_finite():
				var p=s.behavior.preview(s,u,m,m.relay_point,true)
				m.movement.stage(s,u,m,m.relay_point,p,s.behavior.NORMAL)
			m.relay_point=s.behavior.spots[m.seat]
		elif u.auto:
			if m.seat<0:s.behavior.choose(s,u,m,m.relay_point,true)
			if m.seat>=0:m.relay_point=s.behavior.spots[m.seat]
			elif u.spread.deployed(s,u):
				m.relay_point=u.spread.open_place(s,u,m,destination,m.relay_point,true)
		m.relay_role=TRAVEL
		s.contact_system.release(m,s.tick+1)
	if swap:
		Partner.pair(s,u)
		for m in u.people:
			if m.relay_role==TRAVEL and m.cue_start==s.tick and m.cue_role==Partner.ACK:m.relay_depart=s.tick+7

# With the marker halted, move pairs to screened positions under fire.
# Stragglers can also rejoin the line. At the objective the
# same short movement brings actual boots across the boundary. The remaining
# members keep their existing positions, aimed shots and cover reservations.
func covering_peer(s,u)->bool:
	var id=u.link.covered_by
	for peer in s.groups[u.team]:
		if peer==u or not peer.link.hold or peer.aboard or peer.retreat>0. or not peer.mission:continue
		if peer.mission.center!=u.mission.center or peer.mission.defending or peer.mission.direct:continue
		var agreed=peer.id==id and peer.link.covering==u.id
		# The scheduler clears the assignment on a brief halt. The old
		# guard can still cover a last pair if it has not taken a new job.
		var handoff=peer.link.covering<0 and peer.link.partner==u.id and s.tick<peer.link.partner_until and peer.link.center.distance_to(u.link.center)<55.
		if not agreed and not handoff:continue
		for m in peer.people:
			if not s.Coordination.provides_fire(s,peer,m):continue
			if u.mission.plan_state.active and not s.Coordination.Support.in_sector(s,peer,m,u.mission.plan_state.sector):continue
			# A distant exchange in the opposite direction cannot release
			# a runner crossing this fire lane.
			if not u.link.other.is_finite() or m.aim_at.distance_to(u.link.other)<=18.:return true
	return false

# A rifleman can find a clear way out independently while the squad
# is halted. Keep a shooter on his sector until he reaches the wall,
# rather than starting a second bound and moving that shooter away.
func cover_runner(s,u,anchors:Array)->bool:
	if active or anchors.is_empty():return false
	for m in u.people:
		if m.relay_role!=FREE or m.seat<0 or m.settled or not m.movement.long_dash:continue
		if not available(m,s.tick,true) or m.cast or m.cover_for>=0 or not m.detour.is_empty():continue
		var at=s.behavior.spots[m.seat]
		if m.at.distance_squared_to(at)<4.:continue
		var focus=s.behavior.cover_focus(s,u,m)
		if not s.behavior.faces(m,focus):continue
		for guard in anchors:
			if guard.cover_for>=0 or not m.movement.backs(s,u,guard,focus):continue
			join(s,guard,1-moving_side)
			join(s,m,moving_side)
			m.relay_role=TRAVEL
			m.relay_point=at
			# A cancellation may abort a departure, never a run in progress.
			m.relay_depart=s.tick-1 if m.at.distance_squared_to(m.prev)>.006 else s.tick+1
			start_link(s,u,false)
			return true
	return false

func link_up(s,u,enter:bool,posted=false):
	var t=s.tick
	# An exposed close approach needs fire on the reported lane. A
	# distant pair returning to the line can use its own local cover.
	var crossing=u.mission.plan_state.turning() and u.link.gap<=s.Coordination.BUFFER
	var lane=u.mission.plan_state.sector if crossing else u.link.other
	if linking:
		var covered=covering_peer(s,u)
		for m in u.people:
			if not enter and m.relay_role==SUPPORT and m.movement.holds_lane(s,u,m,lane):
				covered=true
				break
			if m.relay_role==SUPPORT and s.Coordination.provides_fire(s,u,m):
				if crossing and not s.Coordination.Support.in_sector(s,u,m,u.mission.plan_state.sector):continue
				covered=true
				break
		var travelling=0
		for m in u.people:
			if m.relay_role==FREE:continue
			var cancelled=not covered and m.relay_role==TRAVEL and t<=m.relay_depart
			if not available(m,t) or cancelled:
				if cancelled and m.seat>=0 and not m.settled:s.behavior.release(m)
				clear_member(m)
				continue
			if m.movement.proposal.is_finite():
				m.movement.depart(s,u,m)
				if m.movement.proposal.is_finite():
					travelling+=1
					continue
			if m.relay_role==TRAVEL:
				if m.at.distance_squared_to(m.relay_point)<(m.arrival_sq(.19) if m.seat>=0 else .46):
					m.relay_role=SETTLE
					if m.seat>=0 and not m.settled:
						m.settled=true
						s.behavior.count_arrived+=1
					m.next_scan=mini(t+1,m.next_scan)
				else:travelling+=1
			var still=m.at.distance_squared_to(m.prev)<.0016 and m.stride<.15
			m.relay_stop=mini(m.relay_stop+1,10) if still else 0
		if not travelling or t-since>43:reset(u,t,6)
		return
	if t<retry_at or not u.contact or u.alive<2:return
	var outside=covering_peer(s,u)
	if not outside and u.aiming==0:
		if enter or not u.people.any(func(m):return m.movement.holds_lane(s,u,m,lane)):return
	retry_at=t+4
	var task=u.mission
	var front=s.Assault.direction(u) if not enter else u.pos.direction_to(task.center)
	# A single forward scout does not set the range for every rifle.
	# Each volunteer still needs a screened, unreserved landing.
	var pressing=not enter and (posted or u.link.blocked) and u.lead>=0 and not u.people[u.lead].pressure.pinned
	var candidates=[]
	var anchors=[]
	for m in u.people:
		if not available(m,t) or m.cast:continue
		if s.Coordination.provides_fire(s,u,m):
			if not crossing or s.Coordination.Support.in_sector(s,u,m,task.plan_state.sector):
				anchors.append(m)
		elif not enter and m.movement.holds_lane(s,u,m,lane):
			anchors.append(m)
			continue
		if in_burst(s,m) or m.refill_left or (m.seat>=0 and not m.settled):continue
		if enter:
			if task.contains(m.at) or m.at.distance_to(task.center)>task.radius+10.:continue
		else:
			if m.cover_for>=0 or s.Assault.posted(s,u,m) or not m.decision.willing(s,m,true):continue
			if posted:
				# Keep the base in place. A single rifleman who cannot
				# contribute from his current bay may improve his angle.
				if not pressing or not m.settled or m.seat<0 or s.Assault.gun(s,m):continue
				if m.movement.arrived<0 or t-m.movement.arrived<17:continue
				if not m.movement.can_stage(s,u,m):continue
				if (t-m.fired<=24 or m.aim_at.is_finite()) and (u.link.guns<3 or t-m.movement.arrived<38):continue
			if not pressing and (u.pos-m.at).dot(front)<5.8:continue
		candidates.append(m)
	if not enter and cover_runner(s,u,anchors):return
	if candidates.is_empty() or (anchors.is_empty() and not outside):return
	var count=0
	var limit=mini(2,maxi(1,u.alive/3))
	if posted and anchors.size()<2:return
	if posted or anchors.is_empty():limit=1
	while not candidates.is_empty() and count<limit:
		var best=-INF
		var chosen=null
		for m in candidates:
			if not outside and anchors.size()==1 and m==anchors[0]:continue
			var score=-m.at.distance_to(task.center) if enter else (u.pos-m.at).dot(front)
			score-=fire_value(s,m)*.94+2.*m.strain
			score+=m.decision.bid(m)
			if score>best:
				best=score
				chosen=m
		if not chosen:break
		var m=chosen
		candidates.erase(m)
		var goal=m.at+front*minf(7.,(u.pos-m.at).dot(front)-2.)
		if enter:
			var depth=m.at.distance_to(task.center)-task.radius+2.
			goal=m.at.move_toward(task.center,clampf(depth,2.,8.6))
		var at=Vector2.INF
		var intent=s.behavior.REJOIN
		if pressing:
			intent=s.behavior.COVER_BOUND
			goal=m.at+front*7.
		if not enter and m.movement.can_stage(s,u,m):
			if not u.element.room(s,u,m):continue
			var p=s.behavior.preview(s,u,m,goal,true,false,intent)
			if not p.is_finite() or not u.element.depart(s,u,m,true):continue
			m.movement.stage(s,u,m,goal,p,intent)
			at=s.behavior.spots[m.seat]
		elif s.behavior.choose(s,u,m,goal,true,Vector2.INF,false,intent):
			at=s.behavior.spots[m.seat]
		else:
			# Do not pull the rear guard across open ground on a hold.
			# Only the designated entrant can cross the final gap.
			if not enter:continue
			at=u.spread.open_place(s,u,m,u.pos,goal,true,false)
			if (at-m.at).dot(m.at.direction_to(goal))<1.8:continue
			if not task.contains(at):continue
			if m.seat>=0:s.behavior.release(m)
			s.spacing.claim(u.team,m.identity,at)
		# Keep the new reservation through the initial step.
		join(s,m,1-moving_side)
		m.relay_side=moving_side
		s.contact_system.release(m,t+1)
		m.field_offset=(at-u.pos).limit_length(8.6)
		m.relay_point=at
		m.relay_role=TRAVEL
		m.relay_depart=maxi(m.decision.depart(s,m),t+1+count*2)
		anchors.erase(m)
		count+=1
	if count==0:
		retry_at=t+8
		return
	for m in anchors:join(s,m,1-moving_side)
	start_link(s,u,enter)

func start_link(s,u,enter:bool):
	active=true
	started=true
	linking=true
	closing=enter
	since=s.tick
	remaining=.0
	destination=u.pos
	Partner.pair(s,u)

# Between contacts an ordered attack may advance by observation alone.
# Only this pair is assigned. Everyone else retains his own movement.
static func posted_for_search(s,m)->bool:
	if not available(m,s.tick) or not s.Default.covered(s,m) or m.avoiding() or m.refill_left or m.cast or not m.ammo:return false
	if m.pressure.value>=s.Suppression.ALERT or m.hide_until>s.tick or m.hand or m.parapet.sliding or m.at.distance_squared_to(m.prev)>.003:return false
	return true

static func search_guard(s,u,m)->bool:
	if not posted_for_search(s,m):return false
	var clue=m.sense.focus(s.tick)
	if not clue.is_finite() and u.relay.probing:
		# An expired report no longer steers anyone. The arrival can
		# still cover the assigned direction of advance from his post.
		clue=m.at+s.Assault.direction(u)*32.
	if not clue.is_finite() or not s.behavior.faces(m,clue):return false
	return Vector2.from_angle(m.heading).dot(m.at.direction_to(clue))>.57

static func can_signal(s,guard,runner)->bool:
	if guard==runner or guard.at.distance_squared_to(runner.at)>s.Tactics.REPORT_RANGE**2:return false
	if not s.sight.clear(guard.at,runner.at):return false
	var a=guard.sense.focus(s.tick)
	var b=runner.sense.focus(s.tick)
	return a.is_finite() and b.is_finite() and guard.at.direction_to(a).dot(guard.at.direction_to(b))>.68

func search_bound(s,u,guard,runner,swap:bool)->bool:
	if runner.rival>=0 or runner.aim_at.is_finite() or runner.decision.heard>s.tick:return false
	if not runner.decision.willing(s,runner,true) or runner.edge or runner.hide_until>s.tick or s.Assault.posted(s,u,runner):return false
	if swap:
		# The arriving partner can signal "in position" without knowing
		# where the enemy went. This signal contains no target information.
		if s.tick>probe_until or u.link.hold or not s.sight.clear(guard.at,runner.at):return false
		if guard.at.distance_squared_to(runner.at)>s.Tactics.REPORT_RANGE**2:return false
	elif not runner.sense.searching(s.tick) or not can_signal(s,guard,runner):return false
	var axis=s.Assault.direction(u)
	var offer=s.behavior.Offer.new()
	var goal=runner.at+axis*5.5
	s.behavior.find_cover(s,u,runner,goal,true,Vector2.INF,false,s.behavior.MARCH,offer)
	if offer.slot<0 or (offer.point-runner.at).dot(axis)<.85:return false
	# No leave order until a physical post is reserved within sight of
	# the partner. Never stage the handoff in an empty patch of ground.
	if offer.point.distance_squared_to(guard.at)>s.Tactics.REPORT_RANGE**2 or not s.sight.clear(guard.at,offer.point):return false
	var at_cover=runner.settled and runner.seat>=0
	if not s.behavior.reserve(s,u,runner,offer,Vector2.INF,s.behavior.MARCH):return false
	if swap:
		probe_swaps+=1
		handoffs+=1
	else:
		probe_until=s.tick+56
	active=true
	probing=true
	started=true
	steps+=1
	probes+=1
	since=s.tick
	moving_side=1-moving_side if swap else 1
	next_place(u)
	remaining=minf(remaining,(offer.point-runner.at).dot(axis))
	guard.relay_role=SUPPORT
	guard.relay_side=1-moving_side
	guard.relay_point=guard.at
	guard.relay_start=guard.at
	guard.relay_stop=2
	guard.relay_depart=-1
	runner.relay_role=TRAVEL
	runner.relay_side=moving_side
	runner.relay_point=offer.point
	runner.relay_start=runner.at
	runner.relay_stop=0
	runner.relay_depart=s.tick if not at_cover else runner.decision.depart(s,runner)
	return true

func try_search(s,u)->bool:
	if s.tick<probe_after or s.tick<retry_at or u.gather>s.tick or u.spread.until>s.tick or u.alive<2:return false
	probe_after=s.tick+4
	var guards=[]
	var runners=[]
	for m in u.people:
		if m.relay_role!=FREE or not available(m,s.tick) or m.at.distance_squared_to(u.pos)>210.:continue
		if search_guard(s,u,m):guards.append(m)
		if m.sense.searching(s.tick) and not m.aim_at.is_finite() and m.rival<0:runners.append(m)
	if guards.is_empty() or runners.is_empty():return false
	guards.sort_custom(func(a,b):return fire_value(s,a)>fire_value(s,b))
	runners.sort_custom(func(a,b):return a.decision.bid(a)>b.decision.bid(b))
	for guard in guards:
		for runner in runners:
			if search_bound(s,u,guard,runner,false):return true
	return false

func continue_search(s,u,may_depart=true):
	var guard=null
	var runner=null
	for m in u.people:
		if m.relay_role==SUPPORT:guard=m
		elif m.relay_role in [TRAVEL,SETTLE]:runner=m
	if not guard or not runner or not available(runner,s.tick) or runner.seat<0 or not posted_for_search(s,guard) or s.tick-since>66:
		# Releasing relay duties preserves the runner's cover and path.
		reset(u,s.tick,3)
		return
	# A new order or close threat can veto a departure. A running man
	# keeps going to his reservation through a routine platoon pause.
	if runner.relay_role==TRAVEL and s.tick<runner.relay_depart and (not may_depart or runner.aim_at.is_finite() or runner.rival>=0):
		reset(u,s.tick,1)
		return
	if runner.relay_role==TRAVEL:
		if s.tick<runner.relay_depart or runner.at.distance_squared_to(runner.relay_point)>runner.arrival_sq(.19):return
		if not runner.settled:s.behavior.count_arrived+=1
		runner.settled=true
		runner.relay_role=SETTLE
		runner.next_scan=mini(s.tick+1,runner.next_scan)
		runner.relay_stop=0
		return
	runner.relay_stop+=1
	if runner.relay_stop<4:return
	if may_depart and search_guard(s,u,runner) and search_bound(s,u,runner,guard,true):return
	if runner.relay_stop>=10 or s.tick>probe_until:reset(u,s.tick,3)

func update(s,u,blocked:bool):
	var t=s.tick
	if u.kind==s.Roster.AID or u.waiting or u.aboard or u.arriving or u.medwork>0 or u.retreat>0. or u.dug or u.entrench>0. or u.order in ["撤回","重整"] or u.stance==s.Pose.GROUND:
		if active:reset(u,t)
		return
	if Approach.applies(s,u):
		Approach.review(s,u)
		return
	if finishing:reset(u,t)
	var ordered=s.Default.attacking(u)
	var checking=ordered and not blocked and not u.link.hold and not u.path.is_empty() and not u.mission.catch_up and not u.link.breach and not u.mission.command.anchor(s,u)
	if probing:
		if ordered and not u.mission.catch_up and not u.link.breach and not u.path.is_empty():
			continue_search(s,u,checking)
			return
		reset(u,t)
	if not active and checking and try_search(s,u):return
	var enter=ordered and u.mission.catch_up and not blocked and (u.link.breach or u.link.gap>s.Assault.buffer(u,s.Coordination.BUFFER)+2.)
	var recover=ordered and blocked and not u.mission.catch_up
	if linking and not (enter if closing else recover):
		# Finish a real covered step if the squad's turn changed while
		# its pair was crossing. Never resurrect a cancelled objective.
		if ordered and not closing and not u.mission.catch_up and not u.link.breach:
			link_up(s,u,false)
			return
		reset(u,t)
	if u.mission and u.mission.command.anchor(s,u):
		if active and not linking:reset(u,t)
		if recover and (linking or u.mission.command.base):link_up(s,u,false,true)
		elif active:reset(u,t)
		return
	if enter or recover:
		if active and not linking:reset(u,t)
		link_up(s,u,enter)
		return
	if blocked or u.path.is_empty():
		if active:reset(u,t)
		return
	if not active:
		if t<retry_at or not u.contact or u.gather>t or (u.aiming==0 and not (ordered and covering_peer(s,u))):return
		begin(s,u)
		if not active:return
	quiet=0 if u.contact or u.aiming>0 else quiet+1
	if quiet>=9:
		# Keep a bound already in transit to its reserved landing. Do not
		# strand a runner halfway when the last target goes behind a wall.
		var en_route=false
		for m in u.people:
			if m.relay_role==TRAVEL and m.seat>=0 and not m.settled and available(m,t) and t<mini(m.seat_until,since+66):
				en_route=true
				break
		if en_route:quiet=8
	if quiet>=9:
		reset(u,t,4)
		return
	var waiting=0
	var safe=0
	var engaged=0
	var inbound=0
	var stationary=0
	var willing=0
	var sheltered=0
	var reserve=false
	var crossing_until=since+58
	for m in u.people:
		# A checked landing may be farther away than the usual group
		# radius. Keep this runner in the handoff while he is on the
		# reserved leg. A new order or a lost reservation ends it.
		var crossing=ordered and m.movement.long_dash and m.seat>=0 and m.relay_role in [TRAVEL,SETTLE] and m.relay_point==s.behavior.spots[m.seat]
		var radius_sq=s.behavior.reach_limit(s,u,m) if crossing else 210.25
		if not available(m,t) or m.at.distance_squared_to(u.pos)>radius_sq:
			if m.relay_role!=FREE:clear_member(m)
			continue
		if crossing:
			crossing_until=maxi(crossing_until,mini(m.seat_until+5,since+105))
		if m.relay_role==FREE:
			reserve=true
			continue
		if m.movement.proposal.is_finite():
			# Keep the old wall if the covering weapon falls silent.
			# Men already exposed should finish reaching shelter.
			if m.movement.intent==s.behavior.COVER_BOUND and t>=m.relay_depart and not has_cover(s,u):
				m.movement.cancel()
				join(s,m,1-moving_side)
				if m.seat>=0:s.spacing.claim(u.team,m.identity,s.behavior.spots[m.seat])
			else:m.movement.depart(s,u,m)
		# A teammate may have vacated a usable spot since the handoff.
		# Look again without interrupting a reserved path or a corner.
		var en_route=m.relay_role==TRAVEL and remaining>.9 and m.at.distance_squared_to(m.relay_point)>1.
		if u.auto and not m.bypass and m.seat<0 and (en_route or m.relay_role==SUPPORT) and t>=m.recheck and not m.cast and not in_burst(s,m):
			m.recheck=t+8+m.number%4
			if m.relay_role==TRAVEL:s.behavior.choose(s,u,m,m.relay_point,true)
			else:s.behavior.choose(s,u,m,m.at,false,Vector2.INF,false,s.behavior.OVERWATCH)
			if m.seat>=0:
				m.relay_point=s.behavior.spots[m.seat]
				m.relay_stop=0
		var still=m.at.distance_squared_to(m.prev)<.0016 and m.stride<.15
		m.relay_stop=mini(m.relay_stop+1,10) if still else 0
		if m.relay_role==SUPPORT:
			if m.seat>=0 and not m.settled and m.at.distance_squared_to(m.relay_point)<m.arrival_sq(.13):
				m.settled=true
				s.behavior.count_arrived+=1
			waiting+=1
			if ready(m):
				safe+=1
				if t-m.fired<=12:engaged+=1
		else:
			inbound+=1
			var gap=m.at.distance_squared_to(m.relay_point)
			# A waiting soldier stops at his feet. Only the travel
			# destination is the actual reserved place.
			if m.relay_role==TRAVEL and m.seat>=0 and not m.settled and gap<m.arrival_sq(.19):
				m.settled=true
				s.behavior.count_arrived+=1
			if m.relay_role==TRAVEL and not m.movement.proposal.is_finite() and t>=m.relay_depart and gap<(m.arrival_sq(.19) if m.seat>=0 else .62):
				m.relay_role=SETTLE
				m.next_scan=mini(t+1,m.next_scan)
			if m.relay_role==SETTLE and m.relay_stop>=2 and gap<(.23 if m.seat>=0 else .62):
				stationary+=1
				if ready(m) and m.at.distance_squared_to(m.relay_start)>.36 and (m.fired>=m.relay_depart or t-since>=32):willing+=1
				elif s.Assault.applies(s,u) and m.settled and m.seat>=0 and m.at.distance_squared_to(m.relay_start)>1. and m.relay_stop>=4:sheltered+=1
	# Only evaluate the handoff after all covering members were checked.
	if sheltered and (engaged or covering_peer(s,u)):willing+=sheltered
	if reserve:
		for m in u.people:
			if m.relay_role!=FREE or not available(m,t) or m.at.distance_squared_to(u.pos)>64.:continue
			if waiting<=inbound*2 or started or in_burst(s,m) or m.cast or m.refill_left or s.Assault.posted(s,u,m):
				join(s,m,1-moving_side)
				waiting+=1
			else:
				join(s,m,moving_side)
				inbound+=1
	if waiting==0 or inbound==0:
		# Rebuild the two groups from the available members next tick.
		reset(u,t,1)
		return
	if not started and s.Assault.fire_base(s,u) and t-since<13:
		# Give an available automatic weapon the first chance to cover.
		# Never turn a reload or a casualty into a platoon-wide wait.
		for m in u.people:
			if m.relay_role==SUPPORT and s.Assault.gun(s,m) and m.aim_at.is_finite() and m.ammo>0 and not m.refill_left and t-m.fired>12:return
	if not started and (safe>0 or (s.Assault.applies(s,u) and covering_peer(s,u))) and (engaged>0 or (ordered and covering_peer(s,u)) or (t-since>=15 and u.last_shot+23>=t) or t-since>=22):
		start_step(s,u,false)
	elif started and remaining<.025 and willing>0 and stationary*2>=inbound:
		# A voluntary exchange can wait for the last few rounds. Only
		# delay a short tail, never a new burst or a direct movement order.
		if t-since<53:
			for m in u.people:
				if m.relay_role==SUPPORT and in_burst(s,m) and m.sequence_left<=3 and t-m.fired<=2 and not s.Assault.posted(s,u,m):return
		start_step(s,u,true)
	elif t>=(crossing_until if started else since+26):
		# A blocked destination must not manufacture a successful handoff.
		escapes+=1
		reset(u,t,13)

# Take the HUD counts after movement, relief and damage. A newly unavailable
# member must not remain visible as part of the handoff for one more tick.
func finish(u,t:int):
	support_count=0
	forward_count=0
	settled_count=0
	for m in u.people:
		if m.relay_role==FREE:continue
		if not available(m,t):
			clear_member(m)
		elif m.relay_role==SUPPORT:
			support_count+=1
		else:
			forward_count+=1
			if m.relay_role==SETTLE and m.relay_stop>=2 and m.at.distance_squared_to(m.relay_point)<.23:
				settled_count+=1
	# The last mover is still a shooter during the departure check.
	# A temporary lack of runners must not discard this pending decision.
	if finishing and u.alive>=2 and support_count+forward_count>0:return
	if support_count==0 or forward_count==0:
		reset(u,t,1)
		if u.alive>0 and u.retreat<=0 and not u.path.is_empty():u.state=u.order

func allowance(distance:float) -> float:
	if not active:return distance
	return minf(distance,remaining) if started else .0

static func point(s,m) -> Vector2:
	m.on_route=m.relay_role==SUPPORT or m.relay_role==SETTLE
	m.tracking_step=m.on_route and m.relay_stop<2 and m.aim_at.is_finite() and m.at.distance_squared_to(m.relay_point)>.027
	m.move_style=0
	m.strain=maxf(.0,m.strain-(.032 if m.cover else .021))
	if m.relay_role==TRAVEL and s.tick<m.relay_depart:return m.at
	if m.relay_role in [SUPPORT,WAIT] and m.relay_stop>0 and (m.seat<0 or m.settled):m.relay_point=m.at
	return m.relay_point

static func label(m) -> String:
	match m.relay_role:
		SUPPORT:return "留步掩护" if ready(m) else "掩护就位"
		WAIT:return "等待队友"
		TRAVEL:
			if m.movement.checking:return "等待掩护"
			return "交替前进" if m.walking.x>.28 else "准备起步"
		SETTLE:return "接替掩护" if ready(m) else "收步就位"
	return ""
