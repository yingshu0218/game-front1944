extends RefCounted
## Local situation for one area order. Only a contact the squad can
## report and an ID for a temporary partner survive a decision.
const PAUSE=38
const PERIOD=60
const GRACE=17
const SECTOR=14.
var closest=INF
var last_gain=-1
var losses=[]
var previous_count=-1
var strength=0
var exhausted=false
var lift_until=-1
var last_lift=-120
var renewals=0
var urgency=.0
var contact=-1
var focus=Vector2.INF
var receiver=-1
var until=-1
var confirmed=-1
var retry=-1
var request=-1
var assignments=0
var supported=-1

# This job belongs to the current area order. The assigned man can
# be covering his own squad even while its marker is moving.
var gunner=-1
var deputy=-1
var sector=Vector2.INF
var fire_until=-1

func posting(s,u,m)->bool:
	if s.tick>=fire_until or (m.identity!=gunner and m.identity!=deputy):return false
	if not available(s,u) or u.alive<3 or m.at.distance_squared_to(u.pos)>16.*16.:return false
	if not s.Coordination.standing(m) or m.avoiding() or m.pressure.pinned or m.vault or m.job or m.hand or m.cast:return false
	if not m.settled or m.seat<0 or not s.behavior.faces(m,sector):return false
	return m.ammo>0 or m.refill_left>0

# At a burst boundary an assigned gun can take a new, visible report.
# Do not pull a burst off a live target, track a hidden soldier through
# a wall or expose a neighbour crossing the muzzle.
func reorient(s,u,m,origin:Vector2,reach:float)->int:
	if not posting(s,u,m) or m.identity!=gunner or m.sequence_left>0:return -1
	if m.aim_at.distance_to(sector)<=SECTOR or m.at.distance_to(m.aim_at)<18.:return -1
	var contacts=s.contact_system
	var best=SECTOR
	var pick=-1
	for reporter in u.people:
		if not s.Coordination.standing(reporter) or reporter.rival<0:continue
		var tag=reporter.rival
		if contacts.masked(s,m,tag):continue
		var p=contacts.point(s,u.team,tag,origin)
		if not p.is_finite() or p.distance_to(sector)>=best:continue
		if not s.Mind.in_view(m,origin,p) or not contacts.legal(s,origin,p,reach) or not s.behavior.faces(m,p):continue
		if not s.Assault.Command.channel(s,origin,p,m.seat) or not s.Assault.Command.clear_lane(s,u,m,origin,INF,p):continue
		pick=tag
		best=p.distance_to(sector)
	return pick

func assign_fire(s,u):
	if not available(s,u) or u.alive<3 or not leader(s,u) or not u.contact or u.morale<30.:return
	var plan=u.mission.plan_state
	var point=focus if providing(s,u) else (plan.sector if plan.active and plan.sector.is_finite() else u.link.other)
	if not point.is_finite():return
	var best=-INF
	var reserve=-INF
	var gun=null
	var relief=null
	for m in u.people:
		if not s.contact_system.eligible(u,m) or m.hand or m.cast or not m.settled or m.seat<0 or m.hide_until>s.tick:continue
		if m.at.distance_squared_to(u.pos)>14.*14. or not s.behavior.faces(m,point):continue
		var origin=s.behavior.Corner.origin(s,m)
		var distance=origin.distance_to(point)
		if distance<16. or not s.contact_system.legal(s,origin,point,s.Gear.REACH[m.kit]):continue
		if not s.Assault.Command.channel(s,origin,point,m.seat):continue
		var score=(9. if in_sector(s,u,m,point) else .0)+(3. if m.identity==gunner or m.identity==deputy else .0)-distance*.03
		if s.Assault.gun(s,m):
			if not m.ammo and not m.refill_left:continue
			if m.refill_left:score-=7.
			if score>best:
				best=score
				gun=m
		elif m.ammo and not m.refill_left and score>reserve:
			reserve=score
			relief=m
	# Do not post a second rifleman for a productive machine gun. If
	# the weapon is reloading or gone, keep a rifle on this lane.
	var substitute=not gun or gun.refill_left or s.tick-gun.fired>18
	if not gun and not (plan.active or providing(s,u) or urgency>0.):return
	if not gun and not relief:return
	gunner=gun.identity if gun else -1
	deputy=relief.identity if relief and substitute else -1
	sector=point
	fire_until=s.tick+16


static func available(s,u)->bool:
	return s.Assault.Command.valid(s,u) and not u.link.breach and not u.mission.catch_up and u.alive>=2

static func leader(s,u)->bool:
	var m=u.orders.speaker(s,u)
	return m!=null and not m.pressure.pinned and not m.avoiding() and not m.vault and m.stagger_until<=s.tick

func observe(s,u):
	var c=u.link
	var t=s.tick
	urgency=.0
	exhausted=false
	if not available(s,u):
		closest=INF
		last_gain=-1
		previous_count=-1
		losses.clear()
		return
	strength=maxi(strength,u.alive)
	if previous_count>u.alive:
		for i in previous_count-u.alive:losses.append(t)
	previous_count=u.alive
	while not losses.is_empty() and t-losses[0]>85:losses.pop_front()
	# Lateral travel is useful, but several successive bounds parallel
	# to the objective must not keep resetting the inward progress clock.
	var distance=c.center.distance_to(u.mission.center)
	if distance<closest-2.:
		closest=distance
		last_gain=t
	if not c.other.is_finite() or not u.contact or not leader(s,u):return
	if u.morale<30. or u.path.is_empty():return
	var delay=t-last_gain
	# A stationary gun is doing its job. Request relief only if it
	# has been losing men recently and the loss is sustained.
	var posted=u.mission.command.guard and not u.mission.command.follow and not u.mission.command.opening
	exhausted=posted and u.alive*3<=strength*2 and not losses.is_empty() and t-last_lift>=120
	if posted and u.mission.command.base and not exhausted:return
	var stalled=c.blocked and t-c.blocked_at>=PAUSE
	var exposed=c.gap<40. and (losses.size()>=2 or u.evading*3>=u.alive and delay>=24)
	var stuck=delay>=75 and c.gap<48. and (not u.mission.command.anchor(s,u) or u.mission.command.follow)
	if receiver>=0 or not (stalled or exposed or stuck or exhausted):return
	var id=-1
	var best=INF
	var observed=Vector2.INF
	for m in u.people:
		if not s.Coordination.standing(m) or m.job or m.rival<0 or not m.rival_pos.is_finite():continue
		var score=m.rival_pos.distance_to(m.at)
		if m.pressure.pinned or m.evade or t-m.hit_tick<22:score-=6.
		if score<best:
			id=m.rival
			observed=m.rival_pos
			best=score
	if id<0:return
	urgency=4.+losses.size()*4.+u.evading+minf(delay,130)*.08+(4. if stalled else .0)
	contact=id
	focus=observed

func stop(t):
	if receiver>=0:retry=t+12
	receiver=-1
	until=-1
	confirmed=-1

# Do not interrupt an accepted relief bound with a speculative
# attachment. A verified opening and a replacement order still win.
func relocating(s,u)->bool:
	if last_lift<0 or u.mission.command.opening:return false
	var plan=u.mission.plan_state
	return s.tick<lift_until or (plan.active and plan.last_push>=last_lift and s.tick-last_lift<PERIOD)

func providing(s,u)->bool:
	return receiver>=0 and s.tick<until and available(s,u)

static func in_sector(s,u,m,p:Vector2)->bool:
	return s.Coordination.provides_fire(s,u,m) and m.fired_at.distance_squared_to(p)<=SECTOR*SECTOR

# Judge the covering position from its own angle. Being the closest
# machine gun to the requesting squad is insufficient behind a wall.
static func bid(s,guard,u)->float:
	var state=guard.mission.support
	if guard==u or not available(s,guard) or not leader(s,guard) or guard.morale<30.:return -INF
	if state.retry>s.tick or state.urgency>0. or guard.mission.plan_state.active or state.relocating(s,guard):return -INF
	if guard.relay.started and s.tick-guard.relay.since<25:return -INF
	if guard.mission.command.opening or guard.mission.plan_state.turned:return -INF
	var dist=guard.link.center.distance_to(u.link.center)
	if dist>96.:return -INF
	var task=u.mission.support
	var best=-INF
	for m in guard.people:
		if m.refill_left or not m.ammo or m.cast or not s.contact_system.eligible(guard,m):continue
		if m.at.distance_squared_to(m.prev)>.003 or m.at.distance_squared_to(m.rival_pos)<17.*17.:continue
		if not m.settled and m.motion.y<.75:continue
		if m.seat>=0 and not s.behavior.faces(m,task.focus):continue
		if s.contact_system.masked(s,m,task.contact):continue
		if not s.contact_system.legal(s,m.at,task.focus,s.Gear.REACH[m.kit]):continue
		if not s.Assault.Command.channel(s,m.at,task.focus,m.seat):continue
		var score=(12. if s.Assault.gun(s,m) else 2.)+(9. if in_sector(s,guard,m,task.focus) else .0)
		best=maxf(score,best)
	if guard.mission.command.guard:best+=5.
	if guard.link.hold:best+=2.
	return best-dist*.055

static func review(s,peers):
	var active=false
	for u in peers:
		u.mission.support.observe(s,u)
	for guard in peers:
		var state=guard.mission.support
		if state.receiver<0:continue
		var target=null
		for peer in peers:
			if peer.id==state.receiver:target=peer
		if not state.providing(s,guard) or not target or not available(s,target) or not leader(s,guard) or guard.morale<25. or s.tick-state.confirmed>GRACE:
			state.stop(s.tick)
			continue
		var need=target.mission.support
		if need.urgency>0. and need.focus.distance_to(state.focus)<SECTOR:
			state.focus=need.focus
			state.contact=need.contact
		active=true
	if active:return
	var best=-INF
	var helper=null
	var client=null
	for u in peers:
		var need=u.mission.support
		if need.urgency<=0. or s.tick<need.request:continue
		for guard in peers:
			var score=bid(s,guard,u)+need.urgency
			if score>best:
				helper=guard
				client=u
				best=score
	if not helper:return
	var state=helper.mission.support
	var need=client.mission.support
	state.receiver=client.id
	state.contact=need.contact
	state.focus=need.focus
	state.until=s.tick+PERIOD
	state.confirmed=s.tick
	state.assignments+=1
	need.request=s.tick+GRACE

# A promise gives the gun time to acquire the target. The advance
# only receives credit for actual aimed fire near the reported contact.
static func cover(s,guard,peers)->bool:
	var job=guard.mission.support
	if job.receiver<0:return false
	for u in peers:
		if u.id!=job.receiver or not available(s,u):continue
		if not job.providing(s,guard) or not guard.link.hold or s.tick-job.confirmed>GRACE:break
		var c=guard.link
		c.covering=u.id
		c.reported=job.contact
		c.role="掩护"+s.Roster.title(u)
		for m in guard.people:
			if not in_sector(s,guard,m,job.focus):continue
			job.confirmed=s.tick
			var need=u.mission.support
			# Only release a depleted fire base under real relief fire.
			if need.exhausted and s.tick-need.last_lift>=120:
				need.lift_until=s.tick+46
				need.last_lift=s.tick
				need.renewals+=1
			u.link.covered_by=guard.id
			u.mission.support.supported=s.tick
			var plan=u.mission.plan_state
			if not plan.active or in_sector(s,guard,m,plan.sector):plan.support_until=s.tick+19
			break
		return true
	job.stop(s.tick)
	return false
