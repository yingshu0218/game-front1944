extends RefCounted
## One soldier's local observations and the next step he has not yet taken.
## A sighting is a patch of ground, never a target or a shared no-go area.
enum { WALK, LOW_STEP, RUSH }
var gait=WALK
var sprint_until=-1
var alerted=-100
var bound_after=-1

# Sample after navigation has selected a real waypoint. A protected bend
# or an occupied lip ends the run, even during a long order to attack.
func pace(s,u,m,goal:Vector2,committed:bool,speed:float)->float:
	gait=WALK
	if u.kind!=s.Roster.INF or not u.auto or u.stance!=s.Pose.FREE or m.preference!=s.Pose.FREE:return speed
	if u.waiting or u.dug or u.entrench>0. or u.retreat>0. or u.order in ["撤回","重整"]:return speed
	if m.job or m.hand or m.helping or m.escape or m.cast or m.yielding or m.vault:return speed
	if m.edge or m.turn.post>=0 or m.settled or m.tracking_step or m.parapet.sliding:return speed
	if m.avoiding() and m.evade!=s.Reflex.SEEK:return speed
	if m.sense.lane.crawling(s,m):
		gait=LOW_STEP
		return speed
	var attacking=s.Default.attacking(u)
	var seeking=m.seat>=0 or m.evade==s.Reflex.SEEK
	if not attacking and not seeking and not committed:return speed
	var gap=m.at.distance_squared_to(goal)
	var warned=m.notice_until>s.tick or m.rival>=0 or m.mind.aware(m,s.tick)
	if attacking and u.mission.approach and not committed and not warned and not seeking and not s.Default.engaged(s,u):
		# Continue a low jog behind the first men. Sprint independently
		# when there is a vacant cover slot or a long gap to recover.
		if gap<10.**2:
			gait=LOW_STEP
			return minf(speed,(2.85+.42*m.decision.initiative)*m.stamina)
	# The same bound can cross a road and finish below a parapet.
	# Wait for a protected step ahead before slowing down.
	var terrain=m.mind.terrain
	var step=terrain.travel(s,u,m,goal)
	if step==terrain.CRAWL:
		gait=LOW_STEP
		sprint_until=-1
		return speed
	if step==terrain.BEND:
		gait=LOW_STEP
		sprint_until=-1
		return minf(speed,(2.65+.48*m.decision.initiative)*m.stamina)
	var exposed=committed or m.evade==s.Reflex.SEEK
	if not exposed and gap>2.25 and (warned or attacking):
		# With no sighting, use the axis of the order, never enemy coordinates.
		var look=s.behavior.cover_focus(s,u,m)
		if not look.is_finite() and attacking:look=u.mission.center
		if look.is_finite():
			var end=m.at.move_toward(look,12.)
			var ahead=m.at.move_toward(goal,3.)
			exposed=s.sight.clear(m.at,end) and s.walls.clear_leg(s,m.at,ahead) and (warned or seeking or gap>25.)
	if exposed and gap>2.25:sprint_until=s.tick+5
	var fast=(exposed or s.tick<sprint_until) and gap>.64 and not m.pressure.pinned
	if fast:
		gait=RUSH
		# The current acceleration, slope, injury, stop and turn limits still apply.
		var top=(5.35+.42*m.decision.initiative)*m.stamina*(.77+.23*m.energy)
		if m.decision.gun:top*=.84
		return minf(top,speed*1.29)
	gait=LOW_STEP
	if gap<.64 or m.pressure.pinned:return speed
	return minf(speed,(2.04 if warned else 1.54)*m.stamina)

const IMPACT_LIFE=28
const LOSS_LIFE=58
var impact:=Vector2.INF
var impact_tick:=-100
var loss:=Vector2.INF
var loss_tick:=-100
var arrived:=-1
var departure:=-1
var proposal:=Vector2.INF
var landing:=Vector2.INF
var intent:=0
var checking:=false
var called:=-100
var last_target:=-1
var assisting:=-1
var help_tick:=-100
var rounding:=false
var watch_at=Vector2.INF
var check_refuge=-1
var held_up=0
# Clearance belongs to the selected cover, never to an open destination.
var screened_slot=-1
var long_dash=false
var inside_edge=false
var previous_post=Vector2.INF
var left_at=-100
var last_walk=-100
var walk_from=Vector2.ZERO
var walked=.0
var last_delta=Vector2.ZERO
var turned_at=-100
var passing_tick=-100
var passing_side=.0
# Keep the requested stride separate from the displacement after the
# other bodies have been resolved. A shove is not a new waypoint.
var intended_step=Vector2.ZERO
var slide_wall=Vector2.INF
var slide_side=.0
var slide_tick=-100
var failed_post=Vector2.INF
var failed_until=-1
var prior_failure=Vector2.INF
var prior_until=-1
var approach=preload("res://src/close_approach.gd").new()

# Count actual travel after collision corrections, independent of which
# subsystem assigned the step. Ignore single turns and stationary teams.
func circling(t:int,m)->bool:
	var delta=m.at-m.prev
	if t!=last_walk+1:
		walk_from=m.prev
		walked=.0
		last_delta=Vector2.ZERO
		turned_at=-100
	last_walk=t
	var length=delta.length()
	walked+=length
	var reverse=length>.065 and last_delta.length_squared()>.0042 and delta.dot(last_delta)<-.66*length*last_delta.length()
	last_delta=delta
	if reverse:
		if t-turned_at<=5:
			last_walk=-100
			return true
		turned_at=t
	if walked<4.5:return false
	var loop=m.at.distance_to(walk_from)<walked*.31
	walk_from=m.at
	walked=.0
	return loop

# Adjacent windows can slide to almost the same place on a continuous
# wall. Remember the actual failed landings, not an entire cover object.
func obstructed(t:int,m,p:Vector2)->bool:
	var diameter=m.collision_radius()*2.
	return (t<failed_until and failed_post.distance_squared_to(p)<diameter*diameter) or (t<prior_until and prior_failure.distance_squared_to(p)<diameter*diameter)

func reject_post(s,m):
	m.blocked_slot=m.seat
	m.retry_slot=s.tick+30
	prior_failure=failed_post
	prior_until=failed_until
	failed_post=s.behavior.spots[m.seat]
	failed_until=m.retry_slot

# A rotated slot on the squad's route isn't a withdrawal order. A runner can
# be ahead of the line even when the next bend points sideways or backwards.
static func ahead_of_line(s,u,m)->bool:
	if not s.Default.attacking(u) or u.mission.catch_up or u.link.breach or m.preference!=s.Pose.FREE:return false
	if not (u.spread.deployed(s,u) or s.Default.engaged(s,u)):return false
	var delta=m.at-u.pos
	var toward=u.pos.direction_to(u.mission.center)
	return delta.dot(toward)>4. and delta.length_squared()<=(s.behavior.CROSSING_REACH+1.)**2 and absf(delta.cross(toward))<=s.behavior.KEEP_COVER

func backtrack_cost(s,u,m,p:Vector2)->float:
	if s.tick-left_at>42 or not previous_post.is_finite() or m.at.distance_squared_to(previous_post)<6.25:return .0
	# A genuinely new threat may make the old shelter the only safe choice.
	# Penalise it only while there is a competing, screened alternative.
	if m.notice_until>s.tick or m.pressure.pinned or (u.mission and u.mission.catch_up):return .0
	return 9.*(1.-smoothstep(1.,4.,p.distance_to(previous_post)))

# A second angle matters only when the soldier has actually seen it or
# the unit has identified a different firing lane. Never query enemy lists.
static func crossfire(s,u,m,primary:Vector2)->Vector2:
	if not primary.is_finite() or not s.Default.attacking(u):return Vector2.INF
	var forward=m.at.direction_to(primary)
	for point in [m.rival_pos,m.aim_at,m.mind.bearing(m,s.tick),m.fired_at if m.fired>=0 and s.tick-m.fired<=18 else Vector2.INF]:
		if not point.is_finite() or point.distance_squared_to(primary)<64.:continue
		if forward.dot(m.at.direction_to(point))>.94:continue
		if s.sight.clear(m.at,point):return point
	return Vector2.INF

func cancel():
	proposal=Vector2.INF
	landing=Vector2.INF
	departure=-1
	checking=false

func leave():
	passing_tick=-100
	long_dash=false
	inside_edge=false
	screened_slot=-1
	held_up=0
	check_refuge=-1
	arrived=-1
	rounding=false
	cancel()

# No protected vacancy after a failed crossing. Take one clear stride
# sequence along the current lane and look for a new post from there.
# A gunner holding a line or a squad waiting to enter still obeys its order.
func continue_bound(s,u,m)->Vector2:
	if not s.Default.attacking(u) or u.mission.catch_up or not u.spread.deployed(s,u):return m.at
	if u.path.is_empty() or u.contact_hold or u.link.hold or u.link.blocked or m.pressure.pinned:return m.at
	if m.relay_role not in [s.Relay.FREE,s.Relay.TRAVEL] or m.preference!=s.Pose.FREE or m.cover_for>=0:return m.at
	var front=m.at.direction_to(u.mission.center)
	var axis=(front+s.Assault.direction(u)).normalized()
	if axis.dot(front)<.25:axis=front
	var goal=m.at+axis*3.4
	if s.behavior.choose(s,u,m,goal,false,Vector2.INF,false,s.behavior.FOLLOW):return s.behavior.spots[m.seat]
	var point=u.spread.open_place(s,u,m,goal,goal,true,false,true)
	if point==m.at:return m.at
	s.spacing.claim(u.team,m.identity,point)
	m.field_offset=(point-u.pos).limit_length(8.6)
	m.space_after=s.tick+12
	if m.relay_role==s.Relay.FREE:
		m.spread_at=s.tick
		m.spread_goal=point
		m.spread_until=s.tick+14
	return point

# A straight line through a building can point exactly opposite the first
# steps of a valid approach. Judge intermediate cover against this bend.
static func next_leg(s,m,goal:Vector2)->Vector2:
	if s.sight.clear(m.at,goal) and s.valid(m.at.lerp(goal,.5)):return goal
	var path=m.detour
	if path.is_empty() or path[-1].distance_squared_to(goal)>9.:
		path=s.grid.get_point_path(s.cell(m.at),s.cell(goal))
	if path.size()<2:return m.at
	var next=m.at
	for j in range(1,mini(path.size(),7)):
		var point=path[j]
		if not s.sight.clear(m.at,point) or not s.valid(m.at.lerp(point,.5)):break
		next=point
		if m.at.distance_squared_to(next)>=64.:break
	return next

static func witness(s,u,fallen,at:Vector2):
	if not u.auto or u.kind!=s.Roster.INF or u.aboard:return
	for m in u.people:
		if m==fallen or not s.Coordination.standing(m) or m.job or m.hand:continue
		var gap=m.at.distance_squared_to(at)
		if gap>8.*8. or gap<.01:continue
		if gap>2.5*2.5 and Vector2.from_angle(m.heading).dot(m.at.direction_to(at))<.12:continue
		if not s.sight.clear(m.at,at):continue
		m.movement.loss_tick=s.tick
		m.movement.loss=at

# Do not penalise a dash away from the impact itself. Check the actual
# walking segments, so a short detour around a building is not a straight run.
static func crossing(a:Vector2,b:Vector2,place:Vector2)->float:
	if (place-a).dot(b-a)<=.0:return .0
	var p=Geometry2D.get_closest_point_to_segment(place,a,b)
	var d=p.distance_squared_to(place)
	return maxf(.0,1.-d/5.76)

func risk(t:int,a:Vector2,b:Vector2,via=PackedVector2Array())->float:
	var shot=t-impact_tick<IMPACT_LIFE
	var casualty=t-loss_tick<LOSS_LIFE
	if not shot and not casualty:return .0
	var worst=.0
	for i in range(via.size()+1):
		var end=b if i==via.size() else via[i]
		if shot:worst=maxf(worst,crossing(a,end,impact)*3.6*(1.-float(t-impact_tick)/IMPACT_LIFE))
		if casualty:worst=maxf(worst,crossing(a,end,loss)*5.*(1.-float(t-loss_tick)/LOSS_LIFE))
		a=end
	return worst

# A covered shooter can still watch the lane for the length of one
# recoil after the last visible opponent ducks. This grants neither an
# enemy ID nor permission to shoot. Check the lane again at departure.
static func holds_lane(s,u,m,focus:Vector2)->bool:
	if not s.Default.attacking(u) or not focus.is_finite() or m.aim_at.is_finite():return false
	if m.fired<0 or s.tick-m.fired>8 or m.shoulder_until<=s.tick or m.lift<.8:return false
	if not m.fired_at.is_finite() or m.fired_at.distance_squared_to(focus)>12.*12.:return false
	if m.ammo<=0 or m.refill_left or m.hide_until>s.tick or m.cast or not s.contact_system.eligible(u,m):return false
	if m.stagger_until>s.tick or m.hesitate>s.tick or m.pressure.value>=s.Suppression.ALERT:return false
	if m.at.distance_squared_to(m.prev)>.002 or (not s.Default.covered(s,m) and m.motion.y<.8):return false
	var eye=s.behavior.Corner.origin(s,m)
	if absf(angle_difference(m.heading,eye.angle_to_point(m.fired_at)))>.22:return false
	if m.seat>=0 and not s.behavior.faces(m,m.fired_at):return false
	if not s.sight.observed(eye,m.fired_at) or not s.Assault.Command.channel(s,eye,m.fired_at,m.seat):return false
	# A sheltered eye can see over an obstacle that masks a lower barrel.
	if not m.fired_from.is_finite() or s.Contact.Landing.masked(s,m.fired_from,m.fired_at,eye):return false
	return s.Assault.Command.clear_lane(s,u,m,eye,INF,m.fired_at)

# Only the last actual shot can confirm the direction. A man who's
# ducked, reloading or changing targets does not cover this departure.
static func backs(s,unit,guard,focus:Vector2)->bool:
	if guard.hide_until>s.tick or guard.stagger_until>s.tick or guard.hesitate>s.tick:return false
	if not s.Coordination.provides_fire(s,unit,guard):return holds_lane(s,unit,guard,focus)
	if not s.sight.clear(s.behavior.Corner.origin(s,guard),guard.aim_at):return false
	return guard.fired_at.distance_squared_to(focus)<=16.*16. and guard.aim_at.distance_squared_to(focus)<=18.*18.

static func backed(s,u,m,focus:Vector2)->bool:
	if s.support and s.support.covers(s,u.team,m.at,focus):return true
	for peer in u.people:
		if peer!=m and backs(s,u,peer,focus):return true
	if u.link.covered_by>=0:
		for unit in s.groups[u.team]:
			if unit.id!=u.link.covered_by or unit.link.covering!=u.id or not unit.link.hold:continue
			for peer in unit.people:
				if backs(s,unit,peer,focus):return true
	return false

# Only a recent supporting burst, or a still-guarded lane just vacated
# by the target, can justify leaving one protected post for a farther one.
static func opening(s,u,m,focus:Vector2)->bool:
	if not focus.is_finite() or m.pressure.value>=s.Suppression.ALERT or m.notice_until>s.tick:return false
	if not m.settled or m.seat<0 or not s.behavior.faces(m,focus):return false
	if s.Assault.gun(s,m) or m.refill_left or m.cast or m.cover_for>=0:return false
	for guard in u.people:
		if guard==m or s.tick-guard.fired>8 or m.at.distance_squared_to(guard.at)>s.Tactics.REPORT_RANGE**2:continue
		if not s.sight.observed(m.at,guard.at):continue
		if holds_lane(s,u,guard,focus):return true
		if not s.Assault.gun(s,guard) or guard.refill_left or guard.ammo<2:continue
		if (guard.pressing or s.Relay.in_burst(s,guard)) and backs(s,u,guard,focus):return true
	return false

# Voluntary departures from a real position only. Do not stop a dash in
# the open, the last step into an objective or a direct player order.
func can_stage(s,u,m)->bool:
	return m.settled and m.seat>=0 and s.Default.attacking(u) and not u.link.breach and not u.mission.catch_up and m.preference==s.Pose.FREE and not m.job and not m.hand and not m.avoiding() and not m.yielding and not m.vault

# A soldier outside the current pair may be stranded on the previous
# hedge. Keep his shot until another rifle is covering or his lane is
# quiet. One voluntary departure at a time, always to real forward cover.
func move_up(s,u,m)->bool:
	if not can_stage(s,u,m) or u.link.hold or u.contact_hold or u.path.is_empty():return false
	if m.relay_role!=s.Relay.FREE or u.spread.until>s.tick or u.gather>s.tick or u.shift_after>s.tick:return false
	if s.tick<m.recheck or arrived<0 or s.tick-arrived<12 or m.cover_for>=0 or s.Assault.posted(s,u,m):return false
	if m.refill_left or m.cast or s.Relay.in_burst(s,m) or (s.Assault.gun(s,m) and s.tick-m.fired<=18):return false
	if not s.Relay.available(m,s.tick) or not m.decision.willing(s,m,true) or m.hide_until>s.tick:return false
	var axis=s.Assault.direction(u)
	var lead=(m.at-u.pos).dot(axis)
	var focus=s.behavior.cover_focus(s,u,m)
	var window=not u.relay.active and not u.mission.command.anchor(s,u) and opening(s,u,m,focus)
	# A rifleman still abreast of a moving line keeps covering it.
	# Take the initiative only when left behind or progress has stopped.
	if lead>4. or (not window and lead> -4.+m.mind.advance_bias*1.5 and u.alive>1 and (u.relay.active or s.tick-u.mission.plan_state.gained<35)):return false
	m.recheck=s.tick+5+m.identity%4
	var support=focus.is_finite() and backed(s,u,m,focus)
	if not support:
		if s.tick-m.fired<=13 or m.notice_until>s.tick or s.tick-impact_tick<=14:return false
		if m.rival_pos.is_finite() and m.at.distance_to(m.rival_pos)<s.Coordination.BUFFER+2.:return false
		if m.aim_at.is_finite() and u.alive>1:return false
	var goal=m.at+axis*7.
	var intent=s.behavior.COVER_BOUND if support else s.behavior.MARCH
	if not s.behavior.choose(s,u,m,goal,true,Vector2.INF,false,intent):return false
	u.shift_after=s.tick+9
	return true

func stage(s,u,m,goal:Vector2,p:Vector2,mode:int):
	proposal=goal
	landing=p
	intent=mode
	departure=-1
	if p.is_finite():s.spacing.claim(u.team,m.identity,p)

func wait_for_gap(s,u,m,goal:Vector2,sheltered:bool)->bool:
	checking=false
	if not can_stage(s,u,m):return false
	var focus=s.behavior.cover_focus(s,u,m)
	if not focus.is_finite() or not s.behavior.faces(m,focus):return false
	if m.pressure.pinned or m.refill_left or m.hide_until>s.tick or m.stagger_until>s.tick or m.hesitate>s.tick or s.Relay.in_burst(s,m):return true
	var close=loss_tick+24>s.tick or impact_tick+14>s.tick or m.notice_until>s.tick
	var seen=m.rival>=0 or m.aim_at.is_finite()
	if not close and not seen:return false
	if departure<0:departure=s.tick
	# Let the feet settle before issuing the same soldier another bound.
	var settle=3+roundi((1.-m.decision.initiative)*4.)
	if arrived>=0 and s.tick-arrived<settle:
		checking=true
		return true
	if sheltered and not close and m.at.distance_squared_to(goal)<4.*4.:return false
	if backed(s,u,m,focus):return false
	var delay=3.-1.8*m.mind.advance_bias+(1.-m.decision.initiative)*5.+(1.-m.energy)*3.+m.pressure.value*.06
	if not sheltered:delay+=4.
	if close:delay+=3.
	if risk(s.tick,m.at,goal)>1.:delay+=3.
	checking=s.tick-departure<roundi(delay)
	if checking:called=s.tick
	return checking

# Hold the old wall until the departure tick. The preview may already be
# occupied or exposed to a new threat. Re-run the same spatial query, then
# swap the slot atomically. No provisional choice can evict another actor.
func depart(s,u,m):
	if not proposal.is_finite() or s.tick<m.relay_depart:return
	if can_stage(s,u,m):
		var p=landing if landing.is_finite() else proposal
		if wait_for_gap(s,u,m,p,landing.is_finite()):
			m.relay_depart=s.tick+1
			return
		if s.behavior.choose(s,u,m,proposal,true,Vector2.INF,false,intent):
			m.relay_point=s.behavior.spots[m.seat]
			if u.relay.linking:m.field_offset=(m.relay_point-u.pos).limit_length(8.6)
			m.relay_start=m.at
			m.relay_stop=0
			return
		if not landing.is_finite() and not u.relay.linking:
			var open=u.spread.open_place(s,u,m,u.relay.destination,proposal,true,false)
			if m.at.distance_squared_to(open)>1. and (open-m.at).dot(s.Assault.direction(u))>.5:
				s.behavior.release(m)
				m.relay_point=open
				m.field_offset=(open-u.relay.destination).limit_length(8.6)
				s.spacing.claim(u.team,m.identity,open)
				return
	cancel()
	m.relay_role=s.Relay.SUPPORT
	m.relay_side=1-u.relay.moving_side
	m.relay_point=s.behavior.spots[m.seat] if m.seat>=0 else m.at
	if m.seat>=0:s.spacing.claim(u.team,m.identity,m.relay_point)
	m.relay_depart=-1
	m.next_scan=mini(s.tick+1,m.next_scan)
