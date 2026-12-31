extends RefCounted
## Local terrain decisions for a single infantryman. A bearing is enough
## to compare routes. It never identifies a target or authorises fire.
enum { FREE, CROSS, BEND, CRAWL }
const PROBE=7.
const LOW=.54
const HIGH=1.12
const INTERVAL=2.2
var mode=FREE
var sampled=-1
var next_search=-1
var last_move=-100
var destination=Vector2.INF
var departed=Vector2.INF
var crawl_at=-1
var crawl_goal=Vector2.INF
var next_read=-1
var read_heading=Vector2.ZERO
var read_threat=Vector2.ZERO
var read_at=Vector2.INF
var screened=false
var last_look=-100
var looking_until=-1

func clear():
	mode=FREE
	sampled=-1
	next_search=-1
	last_move=-100
	destination=Vector2.INF
	departed=Vector2.INF
	crawl_at=-1
	crawl_goal=Vector2.INF
	next_read=-1
	last_look=-100
	looking_until=-1

func cancel(m):
	# Other moves and reactive drops may have superseded this one.
	if (last_move>=0 and m.spread_at==last_move and m.spread_goal==destination) or (crawl_at>=0 and m.spread_at==crawl_at and m.spread_goal==crawl_goal):
		m.spread_until=-1
		m.movement.bound_after=-1
	clear()

static func bearing(s,m)->Vector2:
	if m.notice_until>s.tick and m.notice_origin.is_finite():return m.notice_origin
	if m.aim_at.is_finite():return m.aim_at
	return m.mind.bearing(m,s.tick)

# Use the same ground cuts, slopes and obstacle volumes as projectiles.
# Only the near part of the ray can protect this position. Smoke and
# foliage can hide a man but do not stop rounds.
static func shields(s,p:Vector2,source:Vector2,height:float)->bool:
	if not source.is_finite():return false
	var distance=p.distance_to(source)
	if distance<2.:return false
	var start=Vector3(p.x,s.site.ground(p)+height,p.y)
	var end=Vector3(source.x,s.site.ground(source)+1.35,source.y)
	var hit=s.grenades.obstruction(start,start.lerp(end,minf(.85,PROBE/distance)))
	return hit!=null and hit[2]!=s.Grenades.LEAVES

# A protected landing is worth less if reaching it requires a long
# exposed crossing. Score points along the real leg, including bends.
static func exposure(s,m,p:Vector2,source:Vector2,via=PackedVector2Array())->float:
	if not source.is_finite():return .0
	var a=m.at
	var open=.0
	for i in range(via.size()+1):
		var b=p if i==via.size() else via[i]
		var span=a.distance_to(b)
		var count=clampi(ceili(span/3.),1,4)
		for j in count:
			var sample=a.lerp(b,(j+.5)/count)
			if not shields(s,sample,source,.93):open+=span/count
		a=b
	var weight=.18+.24*m.mind.hazard+.12*float(m.decision.gun)
	if m.mind.covered_by_peer:weight*=.58
	return minf(open,18.)*weight

static func allowed(s,u,m)->bool:
	if not u.auto or u.kind!=s.Roster.INF or u.station or u.aboard or s.Pose.duty(u):return false
	if u.stance!=s.Pose.FREE or m.preference!=s.Pose.FREE:return false
	if u.mission and (u.mission.direct or u.mission.catch_up or u.link.breach):return false
	return not (m.job or m.hand or m.helping or m.cast or m.yielding or m.escape or m.vault or m.avoiding() or m.pressure.pinned or m.edge or m.turn.post>=0)

# Normal cover claims have first refusal. If none succeeded, check
# nearby folds from the soldier's own position. Do not create a seat,
# grant a hit modifier or acquire a contact through the terrain.
func seek(s,u,m)->bool:
	if s.tick<next_search or s.tick-last_move<46 or m.seat>=0 or m.spread_until>s.tick:return false
	if not allowed(s,u,m) or m.relay_role!=s.Relay.FREE or m.bypass or m.tracking_step:return false
	if m.cover_for>=0 or m.aim_at.is_finite() or s.tick-m.fired<=10 or m.movement.bound_after>s.tick:return false
	if not s.Default.exposed(s,u,m) or not s.Relay.available(m,s.tick) or not m.decision.willing(s,m,true):return false
	var source=bearing(s,m)
	if not source.is_finite():return false
	next_search=s.tick+8+m.identity%5
	var attack=s.Default.attacking(u)
	var guard=s.Default.guarding(u)
	if not attack and not guard and not s.Default.local_watch(s,u):return false
	var buffer=s.Coordination.BUFFER if attack else s.Coordination.ENTRY_BUFFER
	if m.at.distance_squared_to(source)<buffer**2:return false
	if guard and not u.mission.contains(m.at):return false
	if shields(s,m.at,source,LOW):return false
	var toward=m.at.direction_to(source)
	var axis=m.at.direction_to(u.mission.center) if attack else toward
	var flank=u.spread.flank(u,m,axis)
	var halted=attack and (u.contact_hold or u.link.hold or u.link.blocked)
	var best=-INF
	var goal=Vector2.INF
	var radius=m.collision_radius(true)
	for angle in [.0,.65,-.65,1.16,-1.16,1.57,-1.57,2.08,-2.08]:
		var dir=axis*cos(angle)+flank*sin(angle)
		for length in [2.3,4.2]:
			var p=m.at+dir*length
			var gain=(p-m.at).dot(axis)
			if attack:
				if gain<-.4 or m.at.distance_to(u.mission.center)<gain:continue
				if halted and (p-u.pos).dot(u.line_dir)>maxf(3.5,(m.at-u.pos).dot(u.line_dir)):continue
				if not s.Assault.corridor(u,p):continue
			elif guard:
				if not u.mission.contains(p):continue
			elif not s.Default.nearby(m,p) or gain>s.Default.LOCAL_CLOSE:continue
			if p.distance_squared_to(source)<buffer**2 or not s.valid(p):continue
			if not shields(s,p,source,LOW):continue
			if not s.spacing.clear_landing(p,radius) or not s.walls.room_for_feet(p,radius):continue
			var room=s.spacing.room(u.team,m.identity,p,true,radius,INTERVAL**2)
			if room<INTERVAL**2 or not s.walls.clear_leg(s,m.at,p):continue
			if u.mission and u.mission.approach and not u.mission.approach.clear_trees(m.at,p):continue
			if not m.sense.lane.crossing_clear(s,u,m,p,radius):continue
			if s.tick-last_move<110 and p.distance_squared_to(departed)<2.25:continue
			var risk=m.movement.risk(s.tick,m.at,p)
			if risk>1.:continue
			var deep=shields(s,p,source,HIGH)
			var score=.1*minf(room,16.)-.48*length-2.*risk
			if attack:score+=gain*(.8+.3*m.mind.advance_bias)
			elif guard:score-=.24*p.distance_to(u.mission.center)
			# A calm sentry can look over the lip. Under fire value
			# depth more than the chance to watch from a knee.
			if deep:score+=3.*m.mind.hazard-1.2
			score-=exposure(s,m,p,source)
			if score>best:
				best=score
				goal=p
	if not goal.is_finite() or not u.element.depart(s,u,m,true):return false
	departed=m.at
	destination=goal
	last_move=s.tick
	s.spacing.claim(u.team,m.identity,goal)
	u.spread.rush(s,u,m,goal,0)
	m.movement.bound_after=m.spread_until+6
	return true

func crawling(s,m)->bool:
	return crawl_at>=0 and m.spread_at==crawl_at and m.spread_until>s.tick and m.spread_goal==crawl_goal

# A prone man can keep his silhouette below a lip for a short lateral
# transfer. Never crawl the length of an open field or through a corner.
func can_crawl(s,u,m,q:Vector2,source:Vector2)->bool:
	if m.spread_until<=s.tick or m.motion.y<.73 or m.spread_at!=s.tick or m.spread_goal!=q or m.seat>=0:return false
	if m.relay_role!=s.Relay.FREE or m.bypass or not m.detour.is_empty() or m.notice_until>s.tick:return false
	if m.at.distance_squared_to(q)>4.5**2 or not shields(s,m.at,source,LOW):return false
	if not shields(s,q,source,LOW) or not shields(s,m.at.lerp(q,.5),source,LOW):return false
	var radius=m.collision_radius(true)
	if not s.walls.clear_leg(s,m.at,q) or not s.walls.room_for_feet(q,radius):return false
	if not s.spacing.clear_landing(q,radius) or s.spacing.room(u.team,m.identity,q,false,radius)<.0:return false
	return m.sense.lane.crossing_clear(s,u,m,q,radius)

func travel(s,u,m,q:Vector2)->int:
	sampled=s.tick
	mode=FREE
	if not allowed(s,u,m) or q.distance_squared_to(m.at)<.04:return mode
	var source=bearing(s,m)
	if not source.is_finite():return mode
	if crawling(s,m):
		if q==crawl_goal and shields(s,m.at,source,LOW) and m.notice_until<=s.tick:
			mode=CRAWL
			return mode
		crawl_at=-1
	elif can_crawl(s,u,m,q,source):
		crawl_at=m.spread_at
		crawl_goal=q
		m.spread_until=maxi(m.spread_until,s.tick+ceili(m.at.distance_to(q)*12.)+8)
		m.movement.bound_after=maxi(m.movement.bound_after,m.spread_until+5)
		mode=CRAWL
		return mode
	var heading=m.at.direction_to(q)
	var threat=m.at.direction_to(source)
	if s.tick>=next_read or m.at.distance_squared_to(read_at)>1.44 or heading.dot(read_heading)<.85 or threat.dot(read_threat)<.9:
		next_read=s.tick+3
		read_heading=heading
		read_threat=threat
		read_at=m.at
		var near=m.at.move_toward(q,1.35)
		screened=shields(s,m.at,source,.93) and shields(s,near,source,.93)
	mode=BEND if screened else CROSS
	return mode

# Behind a low lip, a lost sighting or a fresh report can justify
# looking from a knee. A report can never set aim, mark or firing time.
# Share the existing rise animation and all its interruption rules.
func observe(s,u,m):
	var lane=m.sense.lane
	if m.motion.y<.75 or m.seat>=0 or m.aim_at.is_finite() or m.mark>=0 or m.watching>=0:return
	if s.tick<=looking_until or s.tick-last_look<32 or s.tick<lane.try_after or lane.raised(s.tick):return
	if not allowed(s,u,m) or s.tick-m.fired<=12 or m.sense.buddy>=0 or not lane.available(s,u,m):return
	if not m.sense.searching(s.tick) or maxi(m.sense.received,m.sense.observed)<=last_look:return
	if s.Default.attacking(u):
		if not (u.contact_hold or u.link.hold or u.element.guards.has(m.identity) or m.at.distance_squared_to(destination)<.64):return
	elif s.Default.guarding(u):
		if not u.mission.contains(m.at):return
	elif not s.Default.local_watch(s,u):return
	var patch=m.sense.focus(s.tick)
	if not patch.is_finite() or not s.Mind.can_look(s,m,m.at,patch):return
	if not shields(s,m.at,patch,LOW) or shields(s,m.at,patch,HIGH):return
	if not s.sight.observed(m.at,patch) or not lane.knee_clear(s,u,m,patch,1.04):return
	last_look=s.tick
	looking_until=s.tick+14+m.identity%5
	lane.feet=m.at
	lane.knee_until=looking_until

func explanation(s,m)->String:
	if s.tick<looking_until and m.sense.lane.raised(s.tick) and not m.aim_at.is_finite():return "借地形起身，确认可疑方位"
	if sampled!=s.tick or m.at.distance_squared_to(m.prev)<.0004:return ""
	if mode==CRAWL:return "沿遮蔽物匍匐换位"
	if mode==BEND:return "借地形压低身体前进"
	if m.spread_at==last_move and m.spread_until>s.tick and m.spread_goal==destination:return "利用地形，转移到遮蔽处"
	if mode==CROSS and m.movement.gait==m.movement.RUSH:return "前路暴露，快速穿过"
	return ""
