extends RefCounted
const Corner=preload("res://src/cover_corner.gd")
const Landing=preload("res://src/shot_landing.gd")
const Relay=preload("res://src/squad_relay.gd")
## Distances and timing are fictional scores for this game board.
const Roster=preload("res://src/roster.gd")
const BLOCK=Roster.BLOCK
const Gear=preload("res://src/gear.gd")
const TRAIN=Gear.TRAIN
const PRECISION=[74,92,61,48,68,52,38,66,0]
const IMPACT=[1.11,1.14,.55,.31,.83,.80,.37,.82,0.]
# Travel buffers govern movement only. Close encounters still resolve
# against the same visible actor, obstruction and landing checks.
const CLOSE=36.
# More sustained fire at range, with a separate, continuous close band.
# Each value is the best chance for one visible shot, not a damage timer.
const NEAR_CHANCE=[.80,.84,.68,.48,.66,.49,.51,.52,0.]
const DISTANT=[.35,.87,.38,.79,.74,.91,.80,.79,0.]
const FIELD_WEIGHT=[.00122,.00122,.00122,.00039,.00048,.00056,.00039,.00036,0.]
static func is_rifle(k:int)->bool:
	return k==Roster.SEMI or k==Roster.LONG
const STRESS=[.42,.42,.39,.36,.53,.60,.41,.59,.0]

var actions=[[0,0,0,0,0,0,0,0,0],[0,0,0,0,0,0,0,0,0]]
var endured=[.0,.0]

static func recovery(kit:int)->int:
	return Gear.CYCLE[kit]

static func chance(kit:int,quality:float)->float:
	var scale=FIELD_WEIGHT[kit]
	return scale*PRECISION[kit]*clampf(quality,.0,1.)

static func effect(kit:int,quality:float,variance:float)->float:
	var result=IMPACT[kit]*(.59+.41*clampf(quality,0.,1.))*lerpf(.72,1.28,clampf(variance,0.,1.))
	return result*(1.12 if is_rifle(kit) else 1.)

static func proximity(distance:float)->float:
	# The platoon normally checks its advance near 40 map units.
	# Preserve a useful close-range advantage through that transition.
	return 1.-smoothstep(6.,52.,distance)

static func hit_score(kit:int,quality:float,distance:float)->float:
	var field=chance(kit,quality)*DISTANT[kit]
	var near=NEAR_CHANCE[kit]*(.71+.29*clampf(quality,.0,1.))
	return lerpf(field,near,pow(proximity(distance),1.16))

static func contact_loss(kit:int,distance:float,energy:float,draw:float)->float:
	var close_bonus=1.28 if kit in [Roster.COMPACT,Roster.US_COMPACT] else (.15 if is_rifle(kit) else .43)
	return effect(kit,energy,draw)*(1.+close_bonus*proximity(distance))

const NONE=-1
var by_id={}
var actors={}
var owners={}
var rounds=[0,0]
var hits=[0,0]
var interrupted=0

func prepare(s):
	by_id.clear()
	actors.clear()
	owners.clear()
	for u in s.units:
		if u.aboard:continue
		by_id[u.id]=u
		var furthest=0.
		for i in range(u.front,u.people.size()):
			var m=u.people[i]
			actors[m.identity]=m
			owners[m.identity]=u
			if not m.lost and m.wounded<=0.:
				furthest=maxf(furthest,u.pos.distance_squared_to(m.at))
		u.extent=sqrt(furthest)

func legal(s,a:Vector2,b:Vector2,reach:float)->bool:
	var gap=a.distance_squared_to(b)
	return gap>.000001 and gap<=reach*reach and s.sight.observed(a,b)

func eligible(u,m):
	if m.pressure.pinned:return false
	return not m.vault and Corner.can_show(m) and not m.avoiding() and m.relay_role not in [Relay.WAIT,Relay.TRAVEL] and u.kind!=2 and not u.aboard and not u.waiting and u.entrench<=0. and u.retreat<=0. and not m.lost and m.wounded<=0. and m.down<.01 and not m.helping and not m.yielding and m.brace<.1 and (m.seat<0 or m.settled) and m.work_pose<.12 and m.job==0 and (u.path.is_empty() or m.on_route or (u.auto and u.order!="撤回" and u.order!="重整"))

# Keep a failed angle local to this particular shooter and opponent.
# Do not keep references to soldiers after re-forming or losing a unit.
class BlockedLine:
	var retry:int
	var origin:Vector2
	var aim:Vector2
	var rise:float
	var prone:float
	var muzzle:=Vector3.INF
	var level:=.0
	var expires:=-1

	func _init(tick:int,shooter,target):
		retry=tick+11
		origin=shooter.at
		aim=target.at
		rise=target.rise
		prone=shooter.motion.y

	func unchanged(tick:int,shooter,target)->bool:
		if tick>=retry or target==null:return false
		if shooter.at.distance_squared_to(origin)>.25 or target.at.distance_squared_to(aim)>.25:return false
		return absf(target.rise-rise)<=.3 and absf(shooter.motion.y-prone)<=.35

	# A teammate may be stationary. Do not reacquire the same target
	# every second only to discover the very same obstruction. Re-test
	# the last shot geometry, invalidate it on movement or a pose change.
	func obstructed(s,u,m,target)->bool:
		if s.tick>=expires or not muzzle.is_finite() or not u or not target:return false
		if m.at.distance_squared_to(origin)>.09 or target.at.distance_squared_to(aim)>.16:return false
		if absf(target.rise-rise)>.3 or absf(m.motion.y-prone)>.35:return false
		if s.Assault.Command.clear_lane(s,u,m,Vector2(muzzle.x,muzzle.z),muzzle.y,aim,level,origin):return false
		retry=s.tick+3
		return true

func masked(s,m,tag:int)->bool:
	if m==null or not m.blocked_aim.has(tag):return false
	var line:BlockedLine=m.blocked_aim[tag]
	var target=actors.get(tag)
	if line.unchanged(s.tick,m,target) or line.obstructed(s,owners.get(m.identity),m,target):return true
	m.blocked_aim.erase(tag)
	return false

# Opponents refer to stable roster indices, never to owning references.
func find_infantry(s,team:int,at:Vector2,reach:float,salt:int,observer=null,bearing=Vector2.ZERO,shooter=null,optics=Callable(),line_only=false)->int:
	# Rank exposed people. Neither the position of a squad marker nor a
	# concealed member can change which visible person wins this scan.
	var best=INF
	var choice=NONE
	var vision=s.Mind.radius(shooter) if shooter else reach
	var limit=minf(vision,reach)**2
	var line=bearing!=Vector2.ZERO
	for u in s.units:
		if u.team==team or u.alive<=0 or u.aboard:continue
		if line_only and (u.kind!=Roster.INF or u.station):continue
		for i in range(u.front,u.people.size()):
			var target=u.people[i]
			if target.lost or target.wounded>0.:continue
			var p=Corner.origin(s,target)
			var d=at.distance_squared_to(p)
			if d>limit or d<.000001 or (shooter and not s.Mind.can_look(s,shooter,at,p,vision)):continue
			var cost=d*(.92+.016*((salt+target.identity*7)%11))
			if line:
				var off=1.-bearing.dot(at.direction_to(p))
				cost+=minf(d,900.)*minf(4.,off*12.)+minf(d,90.)*off
			if target.fired>=0 and s.tick-target.fired<=8:cost*=.82
			if u.kind==Roster.AID:cost+=limit*8.
			if cost>=best or masked(s,shooter,target.identity):continue
			if observer and not s.behavior.faces(observer,p):cost+=limit*16.
			if cost>=best or Corner.screened(s,target,at):continue
			if optics.is_valid():
				if not optics.call(target,p):continue
			elif not s.sight.observed(at,p):continue
			best=cost
			choice=target.identity
	return choice

func point(s,team:int,tag:int,observer=Vector2.INF)->Vector2:
	if tag>=0:
		var u=owners.get(tag)
		if u!=null and u.team!=team and not u.aboard:
			var m=actors[tag]
			if not m.lost and m.wounded<=0.:
				if observer.is_finite() and Corner.screened(s,m,observer):return Vector2.INF
				return Corner.origin(s,m)
	return Vector2.INF

func falloff(d:float,reach:float)->float:
	var f=clampf(d/reach,0.,1.)
	return 1.-.49*f*f

static func infantry_quality(d:float,scale:float)->float:
	# Keep the existing near and middle bands. Extend them with a
	# lower accuracy tail so a longer sightline is not a flat damage buff.
	var f=clampf(d/Gear.FIELD,0.,1.)
	var edge=smoothstep(Gear.FIELD,maxf(Gear.FIELD+24.,scale),d)
	return (1.-.49*f*f)*(1.-.54*edge)

func release(m,t:int):
	m.movement.assisting=NONE
	m.pressing=false
	m.observed_at=-100
	m.sight_ticks=0
	m.mark=NONE
	m.watching=NONE
	m.sequence_left=0
	m.next_scan=t
	m.until=0
	m.aim_at=Vector2.INF

func stop(u,t):
	for m in u.people:
		release(m,t+2)
		m.shoulder_until=-1

# A stationary prone shooter can look for another visible target during
# recovery, just like a soldier supported by a wall. This does not make
# the next round ready or carry over any of a cancelled burst.
static func can_watch(m)->bool:
	return m.settled or (m.motion.y>.75 and m.lift>.76 and m.stride<.15 and m.at.distance_squared_to(m.prev)<.002)

func update_focus(s,u,m,i,allow,reach):
	# A short adjustment need not discard a still-visible contact. This
	# affects tracking only. Every shot must independently pass the gates.
	var resting=m.watching!=NONE
	var tag=m.watching if resting else m.mark
	if tag==NONE:return
	var eye=Corner.origin(s,m)
	var p=point(s,u.team,tag,eye)
	if not s.Mind.can_look(s,m,eye,p) or not legal(s,eye,p,reach):p=Vector2.INF
	var steady=m.tracking_step or (m.stride<.15 and m.at.distance_squared_to(m.prev)<.005) or (m.lift>.8 and m.action.keep_line(s,u,m))
	# Only actual sightings renew a fire mission. Suppression aims at a
	# remembered position. Shooting there cannot reveal a hidden actor.
	m.pressing=false
	if p.is_finite():
		m.observed_at=s.tick
		m.sense.remember(p,s.tick,tag)
	elif allow and steady and s.Assault.gun(s,m) and m.aim_at.is_finite() and m.at.distance_squared_to(m.prev)<.0016:
		var suppress=s.Assault.fire_base(s,u) and u.mission.command.can_suppress(s,u,m,eye,tag)
		# A relief gun may finish its own burst on a recently seen point.
		# A teammate's call alone never starts blind fire.
		if not suppress and Relay.in_burst(s,m) and s.tick-m.fired<=3 and m.sense.holding(s,u,m):
			suppress=m.aim_at.distance_squared_to(m.sense.sector)<=100. and m.fired_at.distance_squared_to(m.aim_at)<9.
		if suppress and s.tick-m.observed_at<=s.Assault.Command.MEMORY:
			p=m.aim_at
			m.pressing=true
	var valid=allow and p.is_finite() and (not m.pressing or legal(s,eye,p,reach))
	if not valid or (resting and not steady):
		if not resting and s.tick<m.until and m.sequence_left>0:interrupted+=1
		var check=s.tick+1+i%3
		release(m,check if allow and steady and can_watch(m) else maxi(m.rest,check))
		return
	m.aim_at=p
	# The foot plant lasts four ticks. A steady shooter may start the
	# next burst within that plant when the weapon has already recovered.
	var recovered=m.sequence_left==0 and steady and s.tick>=m.rest
	if not resting and (s.tick>=m.until or recovered):
		# Let a live burst settle after a small displacement, bounded by
		# the last actual shot. Never bank missed pulses or extend recovery.
		if steady and m.sequence_left>0 and m.sequence_left<TRAIN[m.kit] and s.tick<m.fired+7:
			m.until=m.fired+7
			return
		if m.sequence_left>0 or not steady:
			release(m,maxi(m.rest,s.tick+1+(i%3)))
			return
		m.watching=m.mark
		m.mark=NONE
		m.until=0
	if m.watching!=NONE and s.tick>=m.rest:
		# Switch sectors only between bursts. Keep the old weapon clock
		# and let the ordinary aim and muzzle checks gate the first shot.
		var change=NONE
		if u.mission and s.Assault.gun(s,m) and m.cover_mark==NONE:
			change=u.mission.support.reorient(s,u,m,Corner.origin(s,m),reach)
		if change==NONE and not m.pressing and m.aim_at.distance_squared_to(m.sense.sector)>100. and m.aim_at.distance_to(eye)>CLOSE:
			change=take_over(s,u,m,eye,reach)
		if change!=NONE:
			m.watching=change
			m.aim_at=point(s,u.team,change,Corner.origin(s,m))
			m.sense.remember(m.aim_at,s.tick,change)
			m.observed_at=s.tick
			m.sight_ticks=0
			m.pressing=false
		m.mark=m.watching
		m.watching=NONE
		m.sequence_left=TRAIN[m.kit]
		m.ready=s.tick+(2 if change!=NONE else 0)
		m.until=m.ready+9

static func body_height(at)->float:
	return lerpf(1.2-.38*at.motion.x,.36,at.motion.y)

func target_height(tag:int) -> float:
	return 1.53 if tag<0 else body_height(actors[tag])

# Only one in-place teammate takes the watch. Keep a working sightline
# and a live burst. A covered target must be visible to this observer too.
func cover_throw(s,u,caster):
	var order=caster.cast
	var best=null
	var score=-INF
	var focus=NONE
	for m in u.people:
		if m==caster or m.cast or m.threw+s.Grenades.RECOVER>s.tick or m.cover_for!=NONE:continue
		if m.ammo<=0 or m.refill_left>0 or m.refilling or m.tracking_step or m.stride>.14:continue
		if m.hide_until>s.tick or m.hit_tick+6>s.tick or not Relay.available(m,s.tick) or not eligible(u,m):continue
		if not s.Default.can_act(s,u,m,m.at.distance_squared_to(m.prev)):continue
		if m.at.distance_squared_to(caster.at)>225.:continue
		var tag=m.mark if m.mark!=NONE else m.watching
		var active=tag!=NONE
		var from=Corner.origin(s,m)
		var reach=Gear.effective_reach(m)
		if not active:tag=search_patch(s,u,m,from,reach,s.Tactics.patch(order.aim),12.)
		var p=point(s,u.team,tag,from)
		if not s.Mind.can_look(s,m,from,p) or not legal(s,from,p,reach) or p.distance_squared_to(order.aim)>169.:continue
		if m.seat>=0 and not s.behavior.faces(m,p):continue
		var angle=absf(angle_difference(m.heading,m.at.angle_to_point(p)))
		if angle>1.17:continue
		var firing=m.sequence_left>0 and m.sequence_left<TRAIN[m.kit]
		var delay=maxi(0,(m.ready if firing or m.mark!=NONE else m.rest)-s.tick)
		if s.tick+delay>order.start+s.Grenades.WINDUP:continue
		var value=2.*m.lift-angle-.34*delay+(2. if active else .0)+(3. if firing else .0)
		if m.identity==order.partner:value+=3.
		if value>score:
			score=value
			best=m
			focus=tag
	order.partner=NONE
	if best:
		order.partner=best.identity
		best.cover_for=caster.identity
		best.cover_mark=focus
		if not best.aim_at.is_finite():best.next_scan=mini(best.next_scan,s.tick)

func prepare_throws(s,u):
	var casting=false
	for m in u.people:
		m.cover_for=NONE
		m.cover_mark=NONE
		if m.cast!=null:s.grenades.wind(s,u,m)
		elif m.threw+s.Grenades.RECOVER<=s.tick:s.grenades.consider(s,u,m)
		if m.cast:casting=true
	if casting:
		for m in u.people:
			if m.cast:cover_throw(s,u,m)

# Do not keep watching a mid-range mark if a substantially closer actor
# appears. The margin prevents two neighbours from stealing focus in turn.
static func urgent(m)->bool:
	var gap=m.at.distance_squared_to(m.rival_pos)
	var old=m.at.distance_squared_to(m.aim_at)
	return (old>CLOSE*CLOSE and old>gap*1.44) or (gap<15.*15. and old>gap*2.25 and old>gap+32.)

# A call for cover suggests a patch of ground, never a live enemy tag.
# On a free scan, confirm a visible threat near that patch independently.
func watch_partner(s,u,m,origin:Vector2,reach:float)->int:
	var watch=m.mind.exchange
	if watch.taking_over>=0 and watch.shielding(s,u,m):
		var peer=actors.get(watch.taking_over)
		if peer and peer.mind.exchange.partner==m.identity:
			var target=watch.alternate(s,u,m,origin,m.mind.terrain.bearing(s,m),peer.mind.exchange.sector)
			if target>=0:return target
	var sector=m.sense.sector
	if not sector.is_finite() or not m.sense.holding(s,u,m):return NONE
	return search_patch(s,u,m,origin,reach,sector,9.)

# Prefer a confirmed threat in the caller's lane at a scan or burst
# boundary. Keep a close contact and never break a grenade cover order.
func take_over(s,u,m,origin:Vector2,reach:float)->int:
	var local=m.sense
	if local.buddy<0 or local.respond_at>s.tick or m.cover_mark>=0 or m.cover_for>=0:return NONE
	if local.task not in [s.Tactics.CHANGING,s.Tactics.PINNED,s.Tactics.CROSSING]:return NONE
	if m.rival>=0 and origin.distance_squared_to(m.rival_pos)<CLOSE*CLOSE:return NONE
	if not local.holding(s,u,m):return NONE
	return search_patch(s,u,m,origin,reach,local.sector,10.,true)

func search_patch(s,u,m,origin:Vector2,reach:float,sector:Vector2,radius:float,check_lane=false)->int:
	if not sector.is_finite():return NONE
	var best=INF
	var pick=NONE
	for peer in s.groups[1-u.team]:
		if peer.kind!=Roster.INF or peer.aboard or not peer.alive:continue
		for enemy in peer.people:
			var p=point(s,u.team,enemy.identity,origin)
			if not p.is_finite() or p.distance_squared_to(sector)>radius*radius:continue
			if not s.Mind.can_look(s,m,origin,p) or masked(s,m,enemy.identity) or not legal(s,origin,p,reach):continue
			if m.seat>=0 and not s.behavior.faces(m,p):continue
			if Vector2.from_angle(m.heading).dot(origin.direction_to(p))<.57:continue
			if not s.Assault.Command.channel(s,origin,p,m.seat):continue
			if check_lane and not s.Assault.Command.clear_lane(s,u,m,origin,INF,p):continue
			var cost=p.distance_squared_to(sector)
			if enemy.fired>=0 and s.tick-enemy.fired<10:cost-=16.
			if cost<best:
				best=cost
				pick=enemy.identity
	return pick

# A short local handoff. Only called during a free scan. A buddy's last
# shot suggests a direction, but the relief shooter must see the target
# for himself. Never pull a man out of an ongoing shot or a close fight.
func relieve(s,u,m,origin:Vector2,reach:float)->int:
	if u.kind!=Roster.INF or not u.auto or u.alive<2 or (u.mission and u.mission.direct):return NONE
	if m.mark!=NONE or m.watching!=NONE or m.cover_for>=0 or m.cover_mark>=0 or m.refill_left or m.cast:return NONE
	if m.at.distance_squared_to(m.prev)>.002 or (not m.settled and m.motion.y<.75):return NONE
	if m.hide_until>s.tick or m.hesitate>s.tick or not eligible(u,m):return NONE
	var best=INF
	var choice=NONE
	for peer in u.people:
		if peer==m or not peer.settled or peer.job or not s.Coordination.standing(peer):continue
		var waiting=peer.movement.called==s.tick
		if not waiting and (peer.refill_left<=0 or s.tick-peer.fired>14 or peer.fired<0):continue
		var cost=m.at.distance_squared_to(peer.at)
		if cost>12.*12. or cost>=best or not s.sight.clear(m.at,peer.at):continue
		var sector=s.Tactics.patch(m.sense.focus(s.tick))
		if not sector.is_finite():continue
		var tag=search_patch(s,u,m,origin,reach,sector,10.)
		if tag==NONE:continue
		var covered=false
		for other in u.people:
			if other==m or other==peer or other.refill_left or other.hide_until>s.tick:continue
			if tag in [other.mark,other.watching] and eligible(u,other):
				covered=true
				break
		if covered:continue
		best=cost
		choice=tag
	return choice

# The closest report can be just off the end of a parapet. On a fresh
# scan, prefer an equally close visible contact in the protected sector.
# Actual incoming fire, a close assault and assigned fire take precedence.
func screened_contact(s,u,m,origin:Vector2,p:Vector2,reach:float,salt:int,bearing:Vector2)->int:
	if not m.settled or m.seat<0 or not u.auto or m.cover_mark!=NONE or m.cover_for>=0:return NONE
	if u.mission and u.mission.direct:return NONE
	var gap=origin.distance_to(p)
	if gap<=18. or gap>CLOSE or s.behavior.faces(m,p):return NONE
	if s.tick<m.notice_until and not s.behavior.faces(m,m.notice_origin):return NONE
	var limit=minf(reach,minf(CLOSE,gap*1.2))
	var tag=find_infantry(s,u.team,origin,limit,salt,m,bearing,m)
	if tag==NONE:return NONE
	var aim=point(s,u.team,tag,origin)
	if not s.behavior.faces(m,aim) or not s.Assault.Command.channel(s,origin,aim,m.seat):return NONE
	return tag

func advance(s,u):
	u.contact=u.shock>s.tick
	u.range_now=-1.
	u.aiming=0
	var nearest=INF
	if u.kind==Roster.INF:prepare_throws(s,u)
	for i in u.people.size():
		var m=u.people[i]
		var origin=Corner.origin(s,m)
		var reach=Gear.effective_reach(m)
		var mobile=not u.path.is_empty() and not u.link.hold and not m.settled
		if m.cast!=null or m.threw+s.Grenades.RECOVER>s.tick:
			m.lift=move_toward(m.lift,.0,.28)
			m.kick=.0
			continue
		var busy=m.refill_left>0
		if busy:
			if m.mark!=NONE or m.watching!=NONE:release(m,maxi(s.tick,m.rest))
			Gear.advance(m,s.tick,s.events)
		var allow=not busy and not m.mind.resting(s,u,m) and m.ammo>0 and m.spread_until<=s.tick and m.hide_until<=s.tick and eligible(u,m) and s.tick>=m.hit_tick+6 and s.tick>=m.stagger_until and (not mobile or u.element.firing_position(s,u,m))
		var nearby=m.rival!=NONE and m.at.distance_squared_to(m.rival_pos)<CLOSE*CLOSE and not masked(s,m,m.rival)
		if nearby and allow and m.rival not in [m.mark,m.watching] and m.aim_at.is_finite() and urgent(m):
			# Keep a burst intact but stop watching a distant actor when a
			# visible close threat crosses the lane. Preserve weapon recovery.
			if m.watching!=NONE or m.sequence_left==0 or m.sequence_left==TRAIN[m.kit]:
				var closer=point(s,u.team,m.rival,origin)
				if s.Mind.can_look(s,m,origin,closer) and legal(s,origin,closer,CLOSE):
					# Finish the recoil from a just-completed burst before
					# acquiring a different threat. A look before the first
					# shot can redirect immediately.
					var recovering=m.sequence_left==0 and m.ready>s.tick
					release(m,maxi(m.rest,s.tick) if recovering else s.tick)
		if m.mark!=NONE or m.watching!=NONE:update_focus(s,u,m,i,allow,reach)
		if allow and m.mark==NONE and m.watching==NONE and s.tick>=m.next_scan and (s.tick>=m.rest or can_watch(m)):
			var salt=m.identity*17
			var pick=m.rival if nearby else m.cover_mark
			if m.cover_mark!=NONE and m.at.distance_squared_to(m.rival_pos)>=15.*15.:pick=m.cover_mark
			if m.cover_mark==NONE and s.Assault.gun(s,m) and s.Assault.fire_base(s,u) and (not nearby or origin.distance_squared_to(m.rival_pos)>18.*18.):
				var report=s.Assault.threat(s,u,m,origin,reach)
				if report>=0:pick=report
			# One idle shooter can take the report during a normal scan.
			# Do not redirect an existing burst, watch or local threat.
			var cover_friend=u.link.covering>=0 and u.link.hold and u.link.reported.is_finite() and m.cover_mark==NONE and (not nearby or m.at.distance_squared_to(m.rival_pos)>24.*24.)
			var relief=take_over(s,u,m,origin,reach) if not nearby and not cover_friend else NONE
			if relief!=NONE:
				pick=relief
				m.movement.assisting=pick
				m.movement.help_tick=s.tick
			elif (pick==NONE or cover_friend) and u.link.assigned<0 and u.link.reported.is_finite() and m.at.distance_squared_to(m.prev)<.003:
				var report=search_patch(s,u,m,origin,reach,u.link.reported,10.)
				if report>=0:
					pick=report
					u.link.assigned=m.identity
			if pick==NONE and not nearby and not cover_friend:
				pick=watch_partner(s,u,m,origin,reach)
				if pick==NONE:pick=relieve(s,u,m,origin,reach)
				if pick>=0:
					m.movement.assisting=pick
					m.movement.help_tick=s.tick
			var p=point(s,u.team,pick,origin) if pick!=NONE and not masked(s,m,pick) else Vector2.INF
			if s.Assault.applies(s,u) and m.movement.help_tick!=s.tick and m.cover_mark==NONE and (not nearby or m.at.distance_squared_to(m.rival_pos)>17.*17.):
				var priority=u.mission.command.priority(s,u,m,origin,reach,pick)
				if priority!=NONE:
					pick=priority
					p=point(s,u.team,pick,origin)
			var observer=m if m.settled and m.seat>=0 and u.auto else null
			var bearing=Vector2.from_angle(m.heading) if m.lift>.76 and m.action.keep_line(s,u,m) else Vector2.ZERO
			var low=m.sense.lane.screened(s,m)
			if s.Mind.can_look(s,m,origin,p) and legal(s,origin,p,reach) and (not low or m.sense.lane.clear_low(s,u,m,p)):
				var sector=screened_contact(s,u,m,origin,p,reach,salt,bearing) if nearby and pick==m.rival else NONE
				m.mark=sector if sector!=NONE else pick
			else:
				# A spoken bearing or a fading sighting only orders the scan.
				# It grants neither a target nor the faster raised-gun timing.
				var scan=bearing
				var local=m.mind.bearing(m,s.tick)
				if u.auto and scan==Vector2.ZERO and local.is_finite():
					scan=origin.direction_to(local)
				var lane_test=m.sense.lane.visible_lane.bind(s,u,m) if low else Callable()
				m.mark=find_infantry(s,u.team,origin,reach,salt,observer,scan,m,lane_test)
			if m.mark!=NONE and s.Default.guarding(u) and s.Default.hold_sector(s,u,m,point(s,u.team,m.mark,origin)):
				m.mark=NONE
			if m.mark==NONE:
				m.next_scan=s.tick+(2+i%3 if nearby else 3+(i+u.id+s.tick)%5)
			else:
				m.aim_at=point(s,u.team,m.mark,origin)
				m.sense.remember(m.aim_at,s.tick,m.mark)
				m.observed_at=s.tick
				# A newly spotted target supplies the direction for cover.
				# Decide now, before starting to raise the rifle.
				if u.path.is_empty() and u.spread.last_contact==s.tick and m.at.distance_squared_to(m.prev)<.002 and s.behavior.leave_open_ground(s,u,m):
					u.contact=true
					u.alert=maxi(u.alert,s.tick+30)
					continue
				# Looking for a replacement after losing sight may start
				# during recovery, but cannot shorten the weapon cycle.
				var gap=m.aim_at.distance_to(origin)
				var acquire=s.rng.randi_range(4,8)
				# A raised gun saves time only if the replacement is in
				# the same field of view. A large turn still needs settling.
				if gap<CLOSE or bearing.dot(origin.direction_to(m.aim_at))>.965:
					acquire=2+acquire%3
				# Only a new sight picture takes longer. Keep the weapon's
				# own cycle and an ongoing burst intact under lighter fire.
				if m.pressure.value>=s.Suppression.ALERT and gap>=CLOSE:acquire+=2
				m.ready=maxi(m.rest,s.tick+acquire)
				m.sequence_left=TRAIN[m.kit]
				m.until=m.ready+9
		var focused=m.mark!=NONE or m.watching!=NONE
		# A lost target cancels all firing immediately. The pose has its
		# own short, distance-limited follow-through across foot corrections.
		var planted=allow and (m.settled or m.motion.y>.75 or (s.tick<m.mind.exchange.settle_until and m.motion.x>.7)) and m.stride<.15 and m.at.distance_squared_to(m.prev)<.002
		m.action.remember(s,u,m,focused)
		var holding=s.tick<m.shoulder_until
		var drain=.34 if not allow or m.stride>.14 else .146
		if not focused and not holding and not busy and m.lift>.0 and not m.action.interrupted(s,u,m):
			# Ease into the carry when a short step becomes a longer move.
			# An urgent task, hit or withdrawal still frees the hands quickly.
			drain=minf(drain,.18)
		var cycling=m.bolt>=0 and not m.action.interrupted(s,u,m) and (allow or holding) and (m.stride<.15 or holding or m.tracking_step)
		var lift_goal=1. if focused or cycling or holding else .0
		if m.relay_role in [Relay.WAIT,Relay.TRAVEL] and not holding and not m.lost and m.wounded<=0. and m.hand==0 and m.brace<.1:
			# Keep a transitional carry through the handoff. It has no
			# action queue and never generates an event of its own.
			lift_goal=.43 if m.relay_role==Relay.WAIT or s.tick<m.relay_depart else .235
			drain=.152
		elif m.parapet.sliding and not busy and not m.helping and not m.wounded and not m.lost:
			# Two hands on the weapon, stock drawn in clear of the lip.
			lift_goal=.31 if m.hide_until>s.tick else .40
			drain=.23
		elif m.settled and (m.barrier or m.edge) and not busy and not focused and not holding and not cycling and m.brace<.1 and not m.avoiding():
			# Draw the stock close instead of swinging back to a march.
			lift_goal=.32 if m.hide_until>s.tick or m.edge==Corner.BACK else .42
			if m.parapet.probing:lift_goal=.46 if m.parapet.caution else .52
			elif m.turn.post>=0 and m.edge==Corner.LOOK and m.hide_until<=s.tick:lift_goal=.78
			drain=.16
			if planted and m.lift>.81 and u.alert>s.tick:
				lift_goal=.83
				drain=.065
		elif m.relay_role!=Relay.FREE and not focused and not holding and not cycling and m.brace<.1:
			lift_goal=.46
			drain=.142
		if planted and not focused and not busy and (m.mind.exchange.shielding(s,u,m) or s.tick<m.mind.exchange.settle_until):
			# A watch has no aim point, shot timer or new target.
			lift_goal=maxf(lift_goal,.79)
		m.lift=move_toward(m.lift,lift_goal,.192 if m.relay_role!=Relay.FREE and focused else (.245 if focused or cycling else drain))
		m.kick=move_toward(m.kick,0.,1. if TRAIN[m.kit]>1 else .34)
		if m.bolt>=0:Gear.cycle_bolt(s,m,cycling and m.lift>.92)
		if not focused:continue
		u.contact=true
		u.alert=maxi(u.alert,s.tick+30)
		u.aiming+=1
		var dist=origin.distance_to(m.aim_at)
		var direction=(m.aim_at-m.at).angle()
		if dist<nearest:
			nearest=dist
			u.range_now=dist
			u.look=direction
			u.last_focus=s.Tactics.patch(m.aim_at)
			u.last_caller=m.identity
		# Staying on the same sightline lets a planted shooter settle.
		# Changing target, moving or ducking breaks the benefit. The
		# first shot and subsequent rounds still use their own samples.
		var turn=absf(angle_difference(m.heading,direction))
		var rising=m.sense.lane.raised(s.tick) and m.motion.y>=.08
		if not rising and m.lift>=.92 and m.stride<=.14 and turn<=.16 and m.at.distance_squared_to(m.prev)<.002:
			m.sight_ticks=mini(16,m.sight_ticks+1)
		else:m.sight_ticks=0
		if m.mark==NONE or s.tick<m.ready or m.sequence_left<=0 or m.bolt>=0:continue
		if turn>.16 or (m.stride>.14 and not m.tracking_step) or m.lift<.95:continue
		if dist>Gear.effective_reach(m):continue
		# The final post-collision displacement is authoritative. A member
		# hurrying to join the group cannot fire while still in transit.
		var velocity=m.at.distance_squared_to(m.prev)
		if not s.Default.can_act(s,u,m,velocity):continue
		# Outside the normal field band, a bounding member can keep
		# tracking, but needs to plant both feet before releasing a shot.
		if dist>Gear.FIELD and velocity>.0016:continue
		if velocity>.0016:
			if s.Assault.gun(s,m) and s.Assault.fire_base(s,u):continue
			if u.relay.active and (not m.tracking_step or velocity>.026):continue
			if u.alive>1 and velocity>.0676:continue
			if u.relay.rolling_until>=s.tick and u.relay.rolling_id!=i:continue
			u.relay.rolling_id=i
			u.relay.rolling_until=s.tick+3
		# Before spending ammunition, check the muzzle and the visible
		# part of the target from the current pose. A blocked shooter
		# can pick another opponent without ending weapon recovery.
		# The gait alone can be upright while the firing pose already
		# has both knees down. Use the blended pose for the actual shot.
		var pose=m.action.depth(m)
		var tip=Landing.muzzle(s,m,origin,dist,pose)
		var target=actors[m.mark]
		var height=1.04 if m.pressing else target_height(m.mark)
		var cap=.0 if m.pressing else s.walls.support(target)
		if cap>.0:height=maxf(height,cap+.16-s.site.ground(target.at))
		var level=height
		if m.pressing:
			if Landing.masked(s,tip,m.aim_at,origin):level=-1.
		elif dist<=Landing.DIRECT:
			level=Landing.visible_level(s,origin,tip,m.aim_at,height,target.motion.y)
		elif Landing.masked(s,tip,m.aim_at,origin):
			level=-1.
		if level<.0:
			# A blocked muzzle belongs to this position, even if the
			# next scan selects a different man behind the same obstacle.
			if m.seat<0 and dist>Landing.DIRECT:
				m.sense.remember_lane(s.tick,m)
				if m.sense.lane.refused(s,u,m,height):continue
			m.blocked_aim[m.mark]=BlockedLine.new(s.tick,m,target)
			m.recheck=mini(m.recheck,s.tick+1)
			release(m,s.tick+1)
			continue
		# A runner may enter the line after the first shot. Test again
		# after all movement, before spending rounds or sampling recoil.
		if not s.Assault.Command.clear_lane(s,u,m,Vector2(tip.x,tip.z),tip.y,m.aim_at,level,origin):
			if m.sense.check_fire(s.tick,m.mark):
				var line=BlockedLine.new(s.tick,m,target)
				line.muzzle=tip
				line.level=level
				line.retry=s.tick+4
				line.expires=s.tick+72
				m.blocked_aim[m.mark]=line
				m.sense.remember_lane(s.tick,m)
				release(m,maxi(s.tick+1,m.rest))
			continue
		# Each pulse has its own animation, cue, visibility check and outcome.
		# A broken lock cancels every pending pulse. No deferred hit timers.
		if m.sequence_left==TRAIN[m.kit]:
			var variance=Gear.JITTER[m.kit]
			m.rest=s.tick+recovery(m.kit)+s.rng.randi_range(-variance,variance)+(7 if mobile else 0)
		# Recovery is assigned after the pose update. Include it even if
		# the target disappears on the very next simulation tick.
		m.shoulder_until=maxi(m.shoulder_until,m.rest+3)
		fire_round(s,u,m,origin,pose,tip,dist,height,level)
		# At most two rounds fit a step. Never bill the second round or
		# apply its impact if the first one already removed the target.
		if m.ready==s.tick and m.sequence_left>0 and (m.pressing or point(s,u.team,m.mark,origin).is_finite()):
			fire_round(s,u,m,origin,pose,tip,dist,height,level)
	if u.aiming>0 and u.entrench<=0 and not u.waiting:
		u.state="交火中" if u.last_shot+5>=s.tick else "瞄准中"

static func accuracy_factor(m,rest:float)->float:
	var bonus=.24
	if m.kit in [Roster.COMPACT,Roster.US_COMPACT]:bonus=.14
	var factor=1.+bonus*rest
	if TRAIN[m.kit]>1:
		var planted=maxf(1. if m.motion.y>.75 else .0,rest)
		factor*=1.-Gear.climb(m)*lerpf(1.,.42,planted)
		if m.kit in [Roster.SUPPORT,Roster.US_SUPPORT]:
			factor*=lerpf(.81,1.18,planted)
	return factor

func fire_round(s,u,m,origin,pose,tip,dist,height,level):
	m.sequence_left-=1
	m.series_step=TRAIN[m.kit]-m.sequence_left
	m.last_span=dist
	m.fired=s.tick
	m.fired_at=m.aim_at
	m.fired_from=tip
	m.bore_pitch=Landing.incline(s,m,dist)
	m.movement.last_target=NONE if m.pressing else m.mark
	m.ready=s.tick+Gear.interval(m.kit,m.series_step)
	Gear.spend(m)
	if m.refill_left and (m.barrier or m.edge==Corner.LOOK):
		m.hide_until=maxi(m.hide_until,s.tick+m.refill_left)
	m.until=s.tick+4
	# Keep the weapon's minimum interval even after a late last pulse.
	if m.sequence_left==0:m.rest=maxi(m.rest,m.ready)
	m.kick=1.
	u.last_shot=s.tick
	m.exchanges+=1
	rounds[u.team]+=1
	actions[u.team][m.kit]+=1
	if m.pressing:
		# The round uses the same ammunition, collision sweep, tracer, audio
		# and near-miss pressure as any other miss. No hidden damage roll.
		var offset=origin.direction_to(m.aim_at).orthogonal()*s.rng.randf_range(-.84,.84)
		var p=m.aim_at+offset
		var strike=Vector4(p.x,.045,p.y,Landing.FLOOR)
		var flight=Landing.flight(s,m,tip,strike,1.16 if s.Assault.applies(s,u) else -1.)
		strike=Vector4(flight.end.x,flight.end.y,flight.end.z,flight.surface)
		s.events.append(["shot",origin,m.aim_at,u.team,pose,false,s.tick,m.kit,m.series_step,m.identity,NONE,strike,flight,m.ammo==0])
		return
	var quality=infantry_quality(dist,Gear.ACCURACY_SCALE[m.kit])
	var bias=(.56+.0044*u.morale)*quality
	var score=hit_score(m.kit,bias,dist)
	var close=proximity(dist)
	var settled=smoothstep(3.,16.,m.sight_ticks)*(1.-smoothstep(34.,58.,dist))
	score+=NEAR_CHANCE[m.kit]*.13*(1.-close)*settled*bias
	var rest=s.walls.steadiness(m)
	score*=accuracy_factor(m,rest)
	var target=actors[m.mark]
	# Posture and the visible fraction of the target affect the shot,
	# not the weapon cycle. The sampled ray still has to reach the body.
	if close>.0:
		if level>height:score*=.83
		var movement=clampf(m.at.distance_to(m.prev)*5.,.0,1.)
		score*=1.-close*(.24*movement+.15*target.motion.y+.14*m.pressure.value*.01)
	score=minf(.89,score)
	var draw=s.rng.randf()
	var landing=Landing.sample(s,origin,m.aim_at,score,draw,m.identity,level,false,m,rest)
	landing=Landing.intercept(s,target,tip,landing,draw/maxf(.000001,score))
	var path=Landing.flight(s,m,tip,landing,level)
	var success=path.surface==Landing.ACTOR
	landing=Vector4(path.end.x,path.end.y,path.end.z,path.surface)
	s.events.append(["shot",origin,m.aim_at,u.team,pose,success,s.tick,m.kit,m.series_step,m.identity,m.mark,landing,path,m.ammo==0])
	if not success:return
	m.successes+=1
	hits[u.team]+=1
	var unit=owners[m.mark]
	var person=actors[m.mark]
	var loss=contact_loss(m.kit,dist,quality,s.rng.randf())
	var before=person.hp
	person.notice_origin=origin
	person.notice_until=s.tick+14
	var local_hit=landing
	local_hit.y-=s.site.ground(person.at)
	s.Injury.record(person,local_hit,m.aim_at,height)
	# The same point drives the wound and its severity. A graze must
	# still have a different outcome from a centred close hit.
	match person.wound_zone:
		s.Injury.TORSO:loss*=1.+.24*close
		s.Injury.ARM:loss*=1.-.20*close
		s.Injury.LEG:loss*=1.-.10*close
	s.apply_pressure(unit,person,loss,false,STRESS[m.kit],is_rifle(m.kit),close,false,path)
	path.hit_weight=person.hit_weight
	endured[unit.team]+=before-person.hp
