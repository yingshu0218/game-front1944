extends RefCounted
## One soldier's local observations and the next step he has not yet taken.
## A sighting is a patch of ground, never a target or a shared no-go area.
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
var approach=preload("res://src/close_approach.gd").new()

# A second angle matters only when the soldier has actually seen it or
# the unit has identified a different firing lane. Never query enemy lists.
static func crossfire(s,u,m,primary:Vector2)->Vector2:
	if not primary.is_finite() or not s.Default.attacking(u):return Vector2.INF
	var forward=m.at.direction_to(primary)
	for point in [m.rival_pos,m.aim_at,u.link.other,u.last_focus if s.tick-u.last_shot<=18 else Vector2.INF]:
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
	arrived=-1
	rounding=false
	cancel()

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

# Only the last actual shot can confirm the direction. A man who's
# ducked, reloading or changing targets does not cover this departure.
static func backs(s,unit,guard,focus:Vector2)->bool:
	if guard.hide_until>s.tick or guard.stagger_until>s.tick or guard.hesitate>s.tick:return false
	if not s.Coordination.provides_fire(s,unit,guard):return false
	if not s.sight.clear(s.behavior.Corner.origin(s,guard),guard.aim_at):return false
	return guard.fired_at.distance_squared_to(focus)<=16.*16. and guard.aim_at.distance_squared_to(focus)<=18.*18.

static func backed(s,u,m,focus:Vector2)->bool:
	for peer in u.people:
		if peer!=m and backs(s,u,peer,focus):return true
	if u.link.covered_by>=0:
		for unit in s.groups[u.team]:
			if unit.id!=u.link.covered_by or unit.link.covering!=u.id or not unit.link.hold:continue
			for peer in unit.people:
				if backs(s,unit,peer,focus):return true
	return false

# Voluntary departures from a real position only. Do not stop a dash in
# the open, the last step into an objective or a direct player order.
func can_stage(s,u,m)->bool:
	return m.settled and m.seat>=0 and s.Default.attacking(u) and not u.link.breach and not u.mission.catch_up and m.preference==s.Pose.FREE and not m.job and not m.hand and not m.avoiding() and not m.yielding and not m.vault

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
	var delay=3.+(1.-m.decision.initiative)*5.+(1.-m.energy)*3.+m.pressure.value*.06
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
