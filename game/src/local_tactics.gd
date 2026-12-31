extends RefCounted
## Local observations belong to a person, not an order or a camera. No
## references to units, targets or the match survive a decision.
enum { NONE, CHANGING, PINNED, CROSSING, RESCUE }
const TASK=["","掩护换弹","接替火力","掩护换位","掩护救援"]
const REPORT_RANGE=13.
const SHARE_AGE=36
const MEMORY=62
const CELL=8.
const DIRECT=0
const REPORT=1
const EMPTY=2
# Only a coarse, fixed patch and a timestamp leave a witness. There is
# no live actor reference in a message, even while it is in transit.
var pending:=Vector2.INF
var arrive:=-1
var sent:=-1
var received:=-1
var sampled:=-1
var private_track:=-1
var last_search:=-1
var sightings:=0
var messages:=0
var returns:=0
var source:=Vector2.INF
var observed:=-100
var heard:=Vector2.INF
var heard_until:=-1
var buddy:=-1
var task:=NONE
var sector:=Vector2.INF
var relief_area:=Vector2.INF
var respond_at:=-1
var until:=-1
var next_watch:=-1
var blocked:=-100
var blocked_since:=-100
var lane_target:=-1
var lane=preload("res://src/firing_lane.gd").new()
var obstruction:=Vector2.INF
var from_post:=Vector2.INF
var denied:=-100

func clear_assignment():
	buddy=-1
	task=NONE
	sector=Vector2.INF
	relief_area=Vector2.INF
	respond_at=-1
	until=-1

static func patch(p:Vector2)->Vector2:
	if not p.is_finite():return Vector2.INF
	return (p/CELL).floor()*CELL+Vector2.ONE*(CELL*.5)

func drop_report():
	pending=Vector2.INF
	arrive=-1
	heard=Vector2.INF
	heard_until=-1
	received=-1
	sent=-1

func regroup():
	clear_assignment()
	drop_report()
	next_watch=-1
	clear_lane()

func clear_lane():
	lane.reset()
	blocked_since=-100
	blocked=-100
	lane_target=-1
	denied=-100
	from_post=Vector2.INF
	obstruction=Vector2.INF

func forget():
	regroup()
	source=Vector2.INF
	observed=-100
	sampled=-1
	private_track=-1
	last_search=-1

func remember(p:Vector2,t:int,personal_id:int=-1):
	if not p.is_finite() or t<observed:return
	if t>observed:
		if t-observed>2 and t-observed<MEMORY and source.is_finite():returns+=1
		sightings+=1
	source=p
	observed=t
	private_track=personal_id
	if arrive>=0 or heard_until>=0:drop_report()

func evidence(t:int)->int:
	if source.is_finite() and t-observed<MEMORY:return DIRECT
	if heard.is_finite() and t<heard_until:return REPORT
	return EMPTY

func focus(t:int)->Vector2:
	match evidence(t):
		DIRECT:return source if t-observed<=8 else patch(source)
		REPORT:return heard
	return Vector2.INF

func searching(t:int)->bool:
	match evidence(t):
		DIRECT:return t-observed>=2
		REPORT:return true
	return false

func age(t:int)->int:
	return t-(observed if evidence(t)==DIRECT else sent)

func uncertainty(t:int)->float:
	var noise=6. if evidence(t)==DIRECT else 8.
	return noise+clampf(age(t)*.19,.0,11.)

# Scan one side, dwell, then the other. Angles only influence the gaze,
# never the cover normal, path or fire point. Close clues cannot turn a
# stationary character round and round as he steps through the patch.
func sweep(s,u,m)->float:
	var t=s.tick
	if not searching(t) or not u.auto or u.waiting or u.retreat>0. or m.rival>=0 or m.aim_at.is_finite():return INF
	if m.decision.under_fire(s,m) or m.refill_left or m.cast or m.job or m.hand or m.yielding or m.edge or m.vault or m.hide_until>t:return INF
	var p=focus(t)
	var d=m.at.distance_to(p)
	if d<2.:return INF
	var base=m.at.angle_to_point(p)
	if m.settled and m.seat>=0:
		var front=(-s.behavior.normals[m.seat]).angle()
		if absf(angle_difference(front,base))>1.27:return INF
	var elapsed=t-(observed if evidence(t)==DIRECT else received)
	var side=1. if m.identity%2 else -1.
	var width=clampf(atan2(uncertainty(t),d)+.09,.17,.51)
	var phase=maxi(0,elapsed-4)/(10+m.identity%4)
	var bias=[.0,1.,-.65,.55,-1.,.0][mini(5,phase)]
	var desired=base+width*bias*side
	# Stay inside a usable arc behind a parapet.
	if m.settled and m.seat>=0:
		var normal=(-s.behavior.normals[m.seat]).angle()
		desired=normal+clampf(angle_difference(normal,desired),-1.23,1.23)
	last_search=t
	return desired

# A lone sentry has no squadmate to renew the group alert. Keep his own
# observation alive while the formation is holding for distance. A new
# leg or direct order takes him out of this watch immediately.
static func lone_watch(s,u,m)->bool:
	if u.alive!=1 or u.kind!=s.Roster.INF or not u.auto or u.waiting or u.aboard or u.retreat>0.:return false
	if not m.settled or m.seat<0 or m.job or m.yielding or m.vault or m.relay_role!=s.Relay.FREE:return false
	if not u.mission:return s.Default.local_watch(s,u)
	return u.link.hold and s.Default.attacking(u) and not u.mission.catch_up and not u.link.breach

func observe(s,u,m):
	var t=s.tick
	if t-observed>=MEMORY:source=Vector2.INF
	if t>=heard_until:heard=Vector2.INF
	if u.waiting:
		private_track=-1
		return
	var eye=s.behavior.Corner.origin(s,m)
	var system=s.contact_system
	# A round landing nearby is a warning, never a visual confirmation.
	# A retained aim is rechecked against the actual current silhouette.
	var tag=m.mark if m.mark>=0 else m.watching
	if tag<0 or m.pressing:tag=m.rival
	# A distant observer keeps looking between scheduled scans. Drop his
	# private handle on the first failed view test. Never send that handle.
	if tag<0 and not m.pressing and t-observed<=1:tag=private_track
	private_track=-1
	if tag>=0:
		var pos=system.point(s,u.team,tag,eye)
		if s.Mind.can_look(s,m,eye,pos) and s.sight.observed(eye,pos):
			remember(pos,t,tag)
			return
	# Spot beyond weapon reach, including unarmed medics. Stagger the
	# expensive scans. A sighting alone cannot ready a gun.
	# Schedule a personal look on the first step at eye height. This
	# replaces the routine scan when the two happen to coincide.
	var peek=m.parapet.probing and m.rise>=m.parapet.GLIMPSE and m.parapet.scan_at<0
	if (not peek and (t+m.identity)%5) or sampled==t or m.hide_until>t or m.pressing or m.avoiding():return
	sampled=t
	var picked=system.find_infantry(s,u.team,eye,s.Mind.radius(m),m.identity,null,Vector2.from_angle(m.heading),m)
	if picked>=0:
		var at=system.point(s,u.team,picked,eye)
		if at.is_finite():remember(at,t,picked)

func deliver(s,m):
	if arrive<0 or s.tick<arrive:return
	var stamp=sent
	var area=pending
	pending=Vector2.INF
	arrive=-1
	if stamp<=observed or s.tick>=stamp+SHARE_AGE or m.pressure.pinned:return
	# Superseded memories cannot pop back into use when a message fades.
	source=Vector2.INF
	received=s.tick
	heard=area
	heard_until=stamp+SHARE_AGE
	messages+=1
	m.mind.review=s.tick

func listen(s,m,nearby):
	if arrive>=0 or s.tick<heard_until or m.pressure.pinned or s.tick-observed<=7:return
	var best=INF
	var witness=null
	for peer in nearby:
		if peer==m or s.tick-peer.sense.observed>3 or not peer.sense.source.is_finite():continue
		if peer.sense.observed<=maxi(observed,sent) or peer.pressure.pinned or not s.Coordination.standing(peer):continue
		var d=m.at.distance_squared_to(peer.at)
		if d>REPORT_RANGE*REPORT_RANGE or d>=best or not s.sight.clear(m.at,peer.at):continue
		best=d
		witness=peer
	if not witness:return
	pending=patch(witness.sense.source)
	sent=witness.sense.observed
	arrive=s.tick+2+int(sqrt(best)*.24)+m.identity%3+int(m.pressure.value*.03)

static func request(s,m)->int:
	if m.hand or m.job or m.aid_call>=0:return RESCUE
	if m.pressure.pinned or m.avoiding() or m.pressure.swept(s,m):return PINNED
	if m.refill_left>0:return CHANGING
	# Call for a replacement as the last burst is running out. A
	# rifleman with a half-used clip on the march never calls a halt.
	if running_low(s,m):return CHANGING
	if m.relay_role==s.Relay.TRAVEL or m.spread_until>s.tick or (m.seat>=0 and not m.settled):return CROSSING
	return NONE

static func running_low(s,m)->bool:
	if m.fired<0 or m.ammo<=0 or m.refill_left:return false
	if not m.settled and m.motion.y<.8:return false
	if m.ammo>mini(4,s.Gear.TRAIN[m.kit]):return false
	# A bolt cycle can outlast the shout. Call near the next shot
	# instead of requesting a guard twice during the same cycle.
	if m.mark>=0 or m.watching>=0:
		var ready=m.ready if m.sequence_left>0 else m.rest
		return ready<=s.tick+6 and s.tick-m.fired<=s.Gear.CYCLE[m.kit]+3
	return s.tick-m.fired<=6

static func readiness(s,m)->float:
	# Use the existing weapon clock. A rifle cycling its bolt or a gun
	# down to its last rounds can watch, but prefer a ready substitute.
	var aimed=m.aim_at.is_finite() and (m.mark>=0 or m.watching>=0)
	var delay=(m.ready if m.mark>=0 and m.sequence_left>0 else m.rest)-s.tick
	var score=clampf(m.lift,.0,1.) if aimed else .0
	if aimed and delay<=4 and m.bolt<0:score+=1.5
	if s.Relay.in_burst(s,m) and s.tick-m.fired<=2:score+=.75
	if delay>5:score-=minf(2.,(delay-5)*.22)
	if m.ammo<=mini(s.Gear.TRAIN[m.kit],4):score-=2.
	return score

static func can_guard(s,u,m)->bool:
	if not u.auto or u.waiting or u.aboard or u.retreat>0. or u.entrench>0. or u.order in ["撤回","重整"]:return false
	if u.mission and (u.mission.direct or u.mission.catch_up):return false
	if m.decision.heard>s.tick or m.relay_role not in [s.Relay.FREE,s.Relay.SUPPORT]:return false
	if m.mind.resting(s,u,m) or m.ammo<=0 or m.refill_left or m.cast or m.cover_for>=0 or m.threw+s.Grenades.RECOVER>s.tick:return false
	if m.pressure.value>=s.Suppression.ALERT or m.decision.under_fire(s,m) or not s.Relay.available(m,s.tick):return false
	if not s.contact_system.eligible(u,m):return false
	# A volunteer never stops in an open lane. A prone sentry can watch
	# from the ground only when already halted with no advance to make.
	if m.at.distance_squared_to(m.prev)>.0064 or running_low(s,m):return false
	if m.seat<0:
		# A stationary prone support element already has a firing position.
		# Never recruit a runner or keep him on the ground after the swap.
		return m.motion.y>.78 and (m.relay_role==s.Relay.SUPPORT or (u.path.is_empty() and not s.Default.attacking(u)))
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
	var requested=Vector2.INF
	var prior=null
	for m in u.people:
		if m.sense.buddy>=0:prior=m
		if requests.is_empty() or m.sense.next_watch>s.tick or not can_guard(s,u,m):continue
		if m.mind.exchange.taking_over>=0:continue
		if m.sense.buddy>=0 and s.tick>=m.sense.until:continue
		var watch=m.aim_at if m.aim_at.is_finite() else m.sense.focus(s.tick)
		if not watch.is_finite() or m.at.distance_squared_to(watch)>s.Gear.effective_reach(m)**2:continue
		if m.seat>=0 and not s.behavior.faces(m,watch):continue
		if not s.sight.clear(m.at,watch):continue
		var prepared=readiness(s,m)
		var eye=s.behavior.Corner.origin(s,m)
		for peer in requests:
			if peer==m or taken.has(peer.identity):continue
			var d=m.at.distance_squared_to(peer.at)
			if d>REPORT_RANGE*REPORT_RANGE:continue
			# A request may point to the caller's own observation, never
			# repeat someone else's warning or refresh its timestamp.
			var danger=patch(peer.sense.source) if s.tick-peer.sense.observed<SHARE_AGE else Vector2.INF
			if danger.is_finite() and m.at.direction_to(watch).dot(m.at.direction_to(danger))<.61:continue
			if not s.sight.clear(m.at,peer.at):continue
			var need=request(s,peer)
			if need==CROSSING and u.element.relieving==peer.identity:continue
			var same=m.sense.buddy==peer.identity
			var score=[.0,4.5,5.,3.,6.][need]-sqrt(d)*.15+prepared
			if need in [CHANGING,PINNED] and s.Assault.gun(s,peer):score+=2.
			if danger.is_finite() and watch.distance_squared_to(danger)<=100.:score+=1.5
			score+=1.35*m.mind.guard_bias
			if m.decision.gun:score+=.9
			if m.aim_at.is_finite():score+=1.
			if same:score+=5.
			if score>best or (score==best and m.identity<guard.identity):
				# A radio direction alone cannot confirm the position of
				# someone crossing or dragging a casualty through smoke.
				if need in [CROSSING,RESCUE]:
					if not s.Mind.can_look(s,m,eye,peer.at) or not s.sight.observed(eye,peer.at):continue
					if s.behavior.Corner.screened(s,peer,eye) or not m.mind.exchange.lane(s,u,m,eye,watch):continue
					danger=Vector2.INF
				best=score
				guard=m
				partner=peer
				reason=need
				requested=danger
	if prior and prior!=guard:
		prior.sense.clear_assignment()
		prior.sense.next_watch=s.tick+8
	if guard:
		var a=guard.sense
		# Never keep extending the stop by switching between nearby men.
		if a.buddy<0:a.until=s.tick+17+guard.identity%6
		if a.buddy!=partner.identity or a.task!=reason:
			a.sector=patch(a.focus(s.tick))
			# A shouted bearing takes time to reach the guard. Freeze the
			# patch at the call, without a live reference or a new sighting.
			a.relief_area=requested
			a.respond_at=s.tick+2+int(guard.at.distance_to(partner.at)*.23)
		if a.relief_area.is_finite() and s.tick>=a.respond_at:
			a.sector=a.relief_area
			a.relief_area=Vector2.INF
			guard.next_scan=mini(guard.next_scan,s.tick)
		a.buddy=partner.identity
		a.task=reason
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
			if not u.waiting:
				m.sense.deliver(s,m)
				if (m.identity+s.tick)%4==0:m.sense.listen(s,m,witnesses[u.team])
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
