extends RefCounted
## Local observations belong to a person, not an order or a camera. No
## references to units, targets or the match survive a decision.
enum { NONE, CHANGING, PINNED, CROSSING, RESCUE }
const TASK=["","掩护换弹","接替火力","掩护换位","掩护救援"]
const REPORT_RANGE=13.
const SHARE_AGE=11
const MEMORY=22
var source:=Vector2.INF
var observed:=-100
var last_notice:=-1
var heard:=Vector2.INF
var heard_until:=-1
var buddy:=-1
var task:=NONE
var sector:=Vector2.INF
var until:=-1
var next_watch:=-1
var blocked:=-100
var blocked_since:=-100
var lane_target:=-1
var obstruction:=Vector2.INF
var from_post:=Vector2.INF
var denied:=-100

func clear_assignment():
	buddy=-1
	task=NONE
	sector=Vector2.INF
	until=-1

func regroup():
	clear_assignment()
	heard=Vector2.INF
	heard_until=-1
	next_watch=-1
	blocked=-100
	lane_target=-1
	denied=-100
	from_post=Vector2.INF
	obstruction=Vector2.INF

func forget():
	regroup()
	source=Vector2.INF
	observed=-100

func remember(p:Vector2,t:int):
	if p.is_finite() and t>=observed:
		source=p
		observed=t

# No enemy identity is relayed. A report can direct a look, never a shot.
func focus(t:int)->Vector2:
	if source.is_finite() and t-observed<MEMORY:return source
	return heard if t<heard_until else Vector2.INF

# A lone sentry has no squadmate to renew the group alert. Keep his own
# observation alive while the formation is holding for distance. A new
# leg or direct order takes him out of this watch immediately.
static func lone_watch(s,u,m)->bool:
	if u.alive!=1 or u.kind!=s.Roster.INF or not u.auto or u.waiting or u.aboard or u.retreat>0.:return false
	if not m.settled or m.seat<0 or m.job or m.yielding or m.vault or m.relay_role!=s.Relay.FREE:return false
	if not u.mission:return s.Default.local_watch(s,u)
	return u.link.hold and s.Default.attacking(u) and not u.mission.catch_up and not u.link.breach

func observe(s,u,m):
	if s.tick-observed>=MEMORY:source=Vector2.INF
	if s.tick>=heard_until:heard=Vector2.INF
	# Do not renew a report during a blind suppression burst. A near miss
	# is dated when it happened, not every tick its reaction is visible.
	if m.notice_until>s.tick and m.notice_until>last_notice:
		remember(m.notice_origin,s.tick)
		last_notice=m.notice_until
	if m.observed_at==s.tick-1 and m.aim_at.is_finite() and not m.pressing:
		remember(m.aim_at,m.observed_at)
	elif m.rival>=0 and m.rival_pos.is_finite():
		if s.Mind.in_view(m,m.at,m.rival_pos):
			var p=s.contact_system.point(s,u.team,m.rival,m.at)
			if p.is_finite() and s.sight.clear(m.at,p):remember(p,s.tick)

func listen(s,m,nearby):
	if source.is_finite() or s.tick<heard_until:return
	var best=INF
	for peer in nearby:
		if peer==m or s.tick-peer.sense.observed>3 or not peer.sense.source.is_finite():continue
		var d=m.at.distance_squared_to(peer.at)
		if d>REPORT_RANGE*REPORT_RANGE or d>=best or not s.sight.clear(m.at,peer.at):continue
		best=d
		heard=peer.sense.source
		heard_until=peer.sense.observed+SHARE_AGE

static func request(s,m)->int:
	if m.hand or m.job or m.aid_call>=0:return RESCUE
	if m.pressure.pinned or m.avoiding():return PINNED
	if m.refill_left>0:return CHANGING
	if m.relay_role==s.Relay.TRAVEL or m.spread_until>s.tick or (m.seat>=0 and not m.settled):return CROSSING
	return NONE

static func can_guard(s,u,m)->bool:
	if not u.auto or u.waiting or u.aboard or u.retreat>0. or u.entrench>0. or u.order in ["撤回","重整"]:return false
	if u.mission and (u.mission.direct or u.mission.catch_up):return false
	if m.decision.heard>s.tick or m.relay_role not in [s.Relay.FREE,s.Relay.SUPPORT]:return false
	if m.mind.resting(s,u,m) or m.ammo<=0 or m.refill_left or m.cast or m.cover_for>=0 or m.threw+s.Grenades.RECOVER>s.tick:return false
	if m.pressure.value>=s.Suppression.ALERT or m.decision.under_fire(s,m) or not s.Relay.available(m,s.tick):return false
	if not s.contact_system.eligible(u,m):return false
	# A volunteer never stops in an open lane. A prone sentry can watch
	# from the ground only when already halted with no advance to make.
	if m.at.distance_squared_to(m.prev)>.0064:return false
	if m.seat<0:return m.motion.y>.78 and u.path.is_empty() and not s.Default.attacking(u)
	return s.Default.covered(s,m) and not m.parapet.sliding and not m.edge

func holding(s,u,m)->bool:
	return buddy>=0 and s.tick<until and can_guard(s,u,m)

# Pick at most one extra covering soldier per squad. Prefer someone already
# looking into that sector. Keep both ends of an assignment stable and
# release immediately if a higher-priority action intervenes.
static func pair(s,u,requests,taken):
	var best=-INF
	var guard=null
	var partner=null
	var reason=NONE
	var prior=null
	for m in u.people:
		if m.sense.buddy>=0:prior=m
		if requests.is_empty() or m.sense.next_watch>s.tick or not can_guard(s,u,m):continue
		if m.sense.buddy>=0 and s.tick>=m.sense.until:continue
		var watch=m.aim_at if m.aim_at.is_finite() else m.sense.focus(s.tick)
		if not watch.is_finite() or m.at.distance_squared_to(watch)>s.Gear.REACH[m.kit]**2:continue
		if m.seat>=0 and not s.behavior.faces(m,watch):continue
		if not s.sight.clear(m.at,watch):continue
		for peer in requests:
			if peer==m or taken.has(peer.identity):continue
			var d=m.at.distance_squared_to(peer.at)
			if d>REPORT_RANGE*REPORT_RANGE:continue
			# A request may point to the caller's own observation, never
			# repeat someone else's warning or refresh its timestamp.
			var danger=peer.sense.source if s.tick-peer.sense.observed<SHARE_AGE else Vector2.INF
			if danger.is_finite() and m.at.direction_to(watch).dot(m.at.direction_to(danger))<.61:continue
			if not s.sight.clear(m.at,peer.at):continue
			var need=request(s,peer)
			var same=m.sense.buddy==peer.identity
			var score=[.0,4.,5.,3.,6.][need]-sqrt(d)*.15
			score+=1.35*m.mind.guard_bias
			if m.decision.gun:score+=.9
			if m.aim_at.is_finite():score+=1.
			if same:score+=4.
			if score>best or (score==best and m.identity<guard.identity):
				best=score
				guard=m
				partner=peer
				reason=need
	if prior and prior!=guard:
		prior.sense.clear_assignment()
		prior.sense.next_watch=s.tick+8
	if guard:
		var a=guard.sense
		# Never keep extending the stop by switching between nearby men.
		if a.buddy<0:a.until=s.tick+17+guard.identity%6
		a.buddy=partner.identity
		a.task=reason
		a.sector=partner.sense.source if s.tick-partner.sense.observed<SHARE_AGE else Vector2.INF
		taken[partner.identity]=true

# First gather evidence, then listen and volunteer using the same snapshot.
# Hearsay never becomes first-hand evidence for the next listener.
static func plan(s):
	var shots=[[],[]]
	var witnesses=[[],[]]
	var crews=[[],[]]
	for u in s.units:
		for m in u.people:
			if not u.aboard and m.fired>=0 and m.fired==s.tick-1:shots[u.team].append(m.at)
			if u.aboard or not s.Coordination.standing(m):
				m.sense.forget()
				m.mind.reset()
				continue
			m.sense.observe(s,u,m)
			if u.waiting:continue
			if s.tick-m.sense.observed<=3 and not m.pressure.pinned:witnesses[u.team].append(m)
			if u.kind==s.Roster.AID and request(s,m)==RESCUE:crews[u.team].append(m)
	var taken={}
	for u in s.units:
		if u.aboard:continue
		var requests=[]
		for m in u.people:
			if not s.Coordination.standing(m):continue
			if not u.waiting and (m.identity+s.tick)%4==0:m.sense.listen(s,m,witnesses[u.team])
			m.mind.hear(s,m,shots[1-u.team])
			m.mind.think(s,u,m)
			if request(s,m)!=NONE:requests.append(m)
		if u.kind==s.Roster.AID:continue
		requests.append_array(crews[u.team])
		pair(s,u,requests,taken)

# Give a crossing teammate time to pass without dropping the stock. A
# lasting obstruction triggers an ordinary rescan, never a stored-up shot.
func check_fire(t:int,target:int)->bool:
	if lane_target!=target or blocked!=t-1:
		lane_target=target
		blocked_since=t
	blocked=t
	return t-blocked_since>=4

# A brief crossing should not dislodge a posted rifleman. Only a
# confirmed obstruction that is still present can prompt a covered slide.
func remember_lane(t:int,m):
	denied=t
	from_post=m.at
	obstruction=m.aim_at

func obstructed(s,m)->bool:
	return s.tick-denied<48 and m.fired<denied and m.at.distance_squared_to(from_post)<.25 and obstruction.is_finite()

func needs_lane(s,u,m)->bool:
	if not obstructed(s,m) or s.tick-denied<6 or m.aim_at.is_finite():return false
	return not s.Assault.Command.clear_lane(s,u,m,m.at,INF,obstruction)
