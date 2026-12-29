extends RefCounted
## A soldier can see over a rise that his weapon cannot clear. Keep
## that distinction local to his feet. Never blacklist a whole target
## or feed a blocked shot back into the visibility or reporting passes.
var knee_until:=-1
var try_after:=-1
var blocked_at:=-100
var feet:=Vector2.INF
var shift_after:=-1
var previous:=Vector2.INF
var shifted:=-100
var landing:=Vector2.INF

func reset():
	knee_until=-1
	try_after=-1
	blocked_at=-100
	feet=Vector2.INF
	shift_after=-1
	previous=Vector2.INF
	shifted=-100
	landing=Vector2.INF

static func available(s,u,m)->bool:
	if not u.auto or u.kind!=s.Roster.INF or u.station or s.Pose.duty(u) or u.aboard:return false
	if u.stance!=s.Pose.FREE or m.preference!=s.Pose.FREE or m.seat>=0:return false
	if u.mission and (u.mission.direct or u.mission.catch_up):return false
	if m.relay_role not in [s.Relay.FREE,s.Relay.SUPPORT] or m.tracking_step:return false
	if m.cast or m.refill_left or m.ammo<=0 or m.cover_for>=0 or m.threw+s.Grenades.RECOVER>s.tick:return false
	if m.decision.under_fire(s,m) or m.notice_until>s.tick or m.pressure.value>=s.Suppression.ALERT:return false
	if s.tick-m.pressure.last<8 or m.hit_tick+8>s.tick or m.at.distance_squared_to(m.prev)>.0016:return false
	return s.Relay.available(m,s.tick) and s.contact_system.eligible(u,m)

func raised(t:int)->bool:
	return t<knee_until

func update(s,u,m):
	if not raised(s.tick):return
	# No commitment of the feet. A move, a hit, or a change of orders
	# immediately gives control back to the normal posture and reflexes.
	if not available(s,u,m) or feet.distance_squared_to(m.at)>.09:
		knee_until=-1
		try_after=s.tick+12
		return
	# Hold through recoil and a bolt cycle. A brief gap in the sight
	# picture should not make him lie down and pop straight back up.
	if m.aim_at.is_finite() and not m.pressing:
		knee_until=s.tick+12+m.number%4

func screened(s,m)->bool:
	return not raised(s.tick) and m.preference==s.Pose.FREE and m.seat<0 and m.motion.y>.75 and s.tick-blocked_at<42 and m.fired<blocked_at and m.at.distance_squared_to(feet)<.16

# Called only on visible candidates in the weapon scan, never on a sight
# report. Re-test the actual obstacle so a new bearing or destroyed cover
# opens up immediately, even during the cooling-off period.
func clear_low(s,u,m,p:Vector2)->bool:
	var d=m.at.distance_to(p)
	if d<=s.Contact.Landing.DIRECT:return true
	var tip=s.Contact.Landing.muzzle(s,m,m.at,d,m.action.depth(m),p)
	if not s.Contact.Landing.masked(s,tip,p,m.at):return true
	# Reconsider the knee after a lull, without waiting for the whole
	# memory to expire. Do not reacquire against a tall obstruction.
	if s.tick-blocked_at<12 or s.tick<try_after or not available(s,u,m):return false
	return knee_clear(s,u,m,p,1.04)

func visible_lane(_target,p:Vector2,s,u,m)->bool:
	return s.sight.observed(m.at,p) and clear_low(s,u,m,p)

static func knee_clear(s,u,m,p:Vector2,height:float)->bool:
	var tip=s.Contact.Landing.muzzle(s,m,m.at,m.at.distance_to(p),1.,p)
	if s.Contact.Landing.masked(s,tip,p,m.at):return false
	return s.Assault.Command.clear_lane(s,u,m,Vector2(tip.x,tip.z),tip.y,p,height,m.at)

# Refusal is recorded before the hands or the ammunition change. A
# projected knee must clear both the lip and friendly silhouettes.
# Never transfer unused rounds from a burst into a new stance.
func refused(s,u,m,height:float)->bool:
	if m.seat>=0 or not u.auto or u.stance!=s.Pose.FREE or m.preference!=s.Pose.FREE:return false
	if u.mission and u.mission.direct:return false
	blocked_at=s.tick
	feet=m.at
	if raised(s.tick):
		knee_until=-1
		try_after=s.tick+20
		return false
	if s.tick<try_after or m.motion.y<.76 or m.pressing or s.Relay.in_burst(s,m) or not available(s,u,m):return false
	if not knee_clear(s,u,m,m.aim_at,height):return false
	knee_until=s.tick+13
	# Wait for the real interpolated pose before testing this same shot
	# again. Looking, cover selection and loss of contact continue as usual.
	m.sight_ticks=0
	m.ready=maxi(m.ready,s.tick+6)
	m.until=maxi(m.until,m.ready+5)
	return true

func crossing_clear(s,u,m,p:Vector2,radius:float)->bool:
	if s.tick-shifted<86 and p.distance_squared_to(previous)<1.44:return false
	var samples=ceili(m.at.distance_to(p)/.4)
	for i in range(1,samples):
		var q=m.at.lerp(p,float(i)/samples)
		if not s.spacing.clear_landing(q,radius) or s.spacing.room(u.team,m.identity,q,false,radius)<.0:return false
	return true

func crawling(s,m)->bool:
	return m.spread_until>s.tick and m.spread_at==shifted and m.seat<0 and m.spread_goal==landing

func shift(s,u,m,p:Vector2):
	shifted=s.tick
	previous=m.at
	shift_after=s.tick+48+m.number%7
	s.spacing.claim(u.team,m.identity,p)
	u.spread.rush(s,u,m,p,0)
	landing=Vector2.INF
	if m.motion.y>.75:
		# A lateral correction from prone is a short crawl. Leave time
		# for the ordinary prone speed, terrain and final body clearance.
		landing=p
		m.spread_until=s.tick+ceili(m.at.distance_to(p)*12.)+8
	m.movement.bound_after=m.spread_until+9

func sentry(s,u,m)->bool:
	if s.tick<shift_after or s.tick-m.sense.denied<12+m.number%5 or not m.sense.obstructed(s,m):return false
	if not (s.Default.guarding(u) or s.Default.local_watch(s,u) or (u.mission and u.mission.entered)):return false
	if m.relay_role!=s.Relay.FREE or m.motion.y<.8 or m.aim_at.is_finite() or raised(s.tick):return false
	if m.movement.bound_after>s.tick or m.rival>=0 or not available(s,u,m) or not m.decision.willing(s,m,false):return false
	var aim=m.sense.obstruction
	if m.at.distance_squared_to(aim)>s.Gear.effective_reach(m)**2 or not s.Mind.can_look(s,m,m.at,aim):return false
	if u.element.clear_shot(s,u,m,m.at,aim) or s.tick-m.pressure.last<24:return false
	for buddy in u.people:
		if buddy!=m and buddy.sense.lane.crawling(s,buddy):return false
	var p=u.element.shift_point(s,u,m,aim)
	if not p.is_finite():
		shift_after=s.tick+9
		return false
	shift(s,u,m,p)
	return true
