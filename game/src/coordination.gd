extends RefCounted
## All squads read the same pre-move positions. Retain numbers and points only,
## never references back to the match or squad.
const Roster=preload("res://src/roster.gd")
const Support=preload("res://src/assault_support.gd")
const Plan=preload("res://src/assault_plan.gd")
const HOLD=56.
const RELEASE=64.
const BUFFER=40.
# A covered pair can make one short bound inside the normal open-ground
# stop line. Only an authorised entry can close beyond this second line.
const COVER_BUFFER=32.
const SCREENED_BOUND=21.
const ENTRY_BUFFER=9.
const AID_BUFFER=7.
const TURN=74
const ENTRY_TIME=145
const ENTRY_DISTANCE=23.
class Link:
	var center=Vector2.ZERO
	var gap=INF
	var other=Vector2.INF
	var aid_gap=INF
	var hold=false
	var blocked=false
	var blocked_at=-1
	var bound_until=-1
	var lost_at=-1
	var permitted=false
	var origin=Vector2.ZERO
	var changed=0
	var role=""
	var covering=-1
	var partner=-1
	var partner_until=-1
	var covered_by=-1
	var reported=Vector2.INF
	var assigned=-1
	var guns=0
	var regroup_until=0
	var regroup_after=0
	var breach=false
	var leader=-1
	var next_entry=0
	var committed=0
	var advanced=0
	var remaining=INF
	var entrants=0
	var yielding_to={}
	var patient=-1

var next_entry=0

static func standing(m):
	return not m.lost and m.wounded<=0. and m.down<.14 and not m.on_bed

# A local flinch, an old casualty count or a brief drop in morale is
# insufficient to move the whole squad. Reassess only the survivors.
static func should_withdraw(s,u)->bool:
	if u.kind!=Roster.INF:
		return u.retreat<=0. and (u.morale<=8. or (u.auto and u.hurt>=maxi(2,ceili(u.people.size()*.30)) and u.morale<42.))
	var broken=u.morale<=(12. if u.crisis_since>=0 else 8.)
	var depleted=u.morale<=28. and u.hurt>=maxi(2,ceili(u.people.size()*.4))
	var remnants=u.people.size()>=3 and u.alive*3<=u.people.size() and u.morale<=28.
	if not u.auto or u.retreat>0. or u.order=="撤回" or s.tick<u.retreat_after or not (broken or depleted or remnants):
		u.crisis_since=-1
		return false
	var ready=0
	var pinned=0
	var holding=0
	var danger=u.shock>s.tick
	for m in u.people:
		if not standing(m):continue
		ready+=1
		if m.pressure.last>=s.tick-14 or m.notice_until>s.tick:danger=true
		if m.pressure.pinned:
			pinned+=1
		elif u.dug or s.Default.covered(s,m) or s.tick-m.fired<=15:
			holding+=1
	if not danger or ready==0 or holding*2>=ready or (not broken and not remnants and pinned*2<ready):
		u.crisis_since=-1
		return false
	if u.crisis_since<0:u.crisis_since=s.tick
	return s.tick-u.crisis_since>=(24 if broken and pinned*2>=ready else 40)

static func survey(s):
	var lines=[[],[]]
	for u in s.units:
		var c=u.link
		c.gap=INF
		c.aid_gap=INF
		c.other=Vector2.INF
		c.center=Vector2.ZERO
		var count=0
		for i in range(u.front,u.people.size()):
			var m=u.people[i]
			m.rival=-1
			m.rival_pos=Vector2.INF
			m.friend_pos=Vector2.INF
			if u.aboard or not standing(m):continue
			c.center+=m.at
			count+=1
			if u.kind==Roster.INF:lines[u.team].append([u,i,m])
		c.center=c.center/count if count else u.pos
	# A clear segment can be shared. Perception is directional and each
	# observer must be able to see the exposed opponent independently.
	for a in lines[0]:
		var m=a[2]
		for b in lines[1]:
			var n=b[2]
			var d=m.at.distance_squared_to(n.at)
			if d>RELEASE*RELEASE:continue
			var left=d<m.at.distance_squared_to(m.rival_pos)
			var right=d<n.at.distance_squared_to(n.rival_pos)
			if not (left or right) or not s.sight.observed(m.at,n.at):continue
			if s.behavior.Corner.screened(s,n,m.at) or s.behavior.Corner.screened(s,m,n.at):continue
			if left and s.Mind.in_view(m,m.at,n.at):
				m.rival_pos=n.at
				m.rival=n.identity
			if right and s.Mind.in_view(n,n.at,m.at):
				n.rival_pos=m.at
				n.rival=m.identity
	for side in 2:
		for item in lines[side]:
			var c=item[0].link
			var m=item[2]
			var gap=m.at.distance_to(m.rival_pos)
			if gap<c.gap:
				c.gap=gap
				c.other=s.Tactics.patch(m.rival_pos) if item[0].alive>1 else m.rival_pos
		for u in s.groups[side]:
			if u.kind!=Roster.AID:continue
			for m in u.people:
				if not standing(m):continue
				for item in lines[side]:
					var p=item[2].at
					if m.at.distance_squared_to(p)<m.at.distance_squared_to(m.friend_pos):m.friend_pos=p
				u.link.aid_gap=minf(u.link.aid_gap,m.at.distance_to(m.friend_pos))

static func commander(u):
	# Prefer the original leader, then the deputy. Break ties by the
	# permanent roster number, never the order of clicks in the UI.
	var result=-1
	var priority=INF
	for i in u.people.size():
		var m=u.people[i]
		if not standing(m) or m.job or m.helping:continue
		var value=mini(m.number,2)*1000+m.identity
		if value<priority:
			priority=value
			result=i
	return result

static func captain(u):
	var i=commander(u)
	# A substitute can organise a group. Specific command permissions
	# stay with the original leaders in the existing scenario.
	return i if i>=0 and u.people[i].number<2 else -1

static func available(u):
	return u.auto and not u.waiting and not u.aboard and u.alive>0 and u.medwork==0 and u.retreat<=0. and u.mission and (not u.path.is_empty() or u.mission.catch_up) and u.order not in ["撤回","重整"]

func release_entry(s,c):
	c.breach=false
	c.leader=-1
	c.next_entry=s.tick+60
	next_entry=s.tick+22

# The nearest visible enemy may be facing just one scout. Move the
# squad marker up behind an established pair, without authorising open
# steps past the safety line or granting permission to enter.
static func line_ahead(s,u)->bool:
	if not s.Default.attacking(u) or u.link.guns==0 or u.alive<2 or u.lead<0 or u.people[u.lead].pressure.pinned:return false
	var axis=s.Assault.direction(u)
	var needed=mini(2,u.alive-1)
	for m in u.people:
		if not standing(m) or m.job or m.hand or not m.settled or m.seat<0 or m.pressure.pinned:continue
		if (m.at-u.pos).dot(axis)<3. or not s.Default.covered(s,m):continue
		needed-=1
		if not needed:return true
	return false

func assess(s,u):
	var c=u.link
	c.hold=false
	c.role=""
	c.covering=-1
	c.covered_by=-1
	c.reported=Vector2.INF
	c.assigned=-1
	c.guns=0
	u.mission.plan_state.observe(s,u)
	var moving=available(u)
	if not u.mission.direct and not u.mission.defending and u.auto and not u.waiting and u.retreat<=0.:
		for m in u.people:
			if provides_fire(s,u,m):c.guns+=1
	u.mission.plan_state.supported(s,u)
	var toward=c.other.is_finite() and (u.dest-c.center).dot(c.other-c.center)>0.
	# The wider release band prevents rapid start/stop oscillations. Once
	# the formation is steady and the original spacing has been restored,
	# let the ordinary scheduler allocate another step toward the zone.
	var settling=c.blocked and (s.tick-c.blocked_at<38 or c.breach or u.mission.entered)
	var blocked=moving and toward and c.gap<=(RELEASE if settling else HOLD)
	if moving and (s.Assault.passing(u) or u.mission.command.following(s,u)) and not c.breach:
		var advancing=s.Assault.direction(u).dot(u.pos.direction_to(c.other)) if c.other.is_finite() else .0
		blocked=advancing>.52 and c.gap<=s.Assault.buffer(u,BUFFER)+1.5
	if moving and u.mission.plan_state.active and not c.breach:
		var axis=s.Assault.direction(u)
		var closing=c.other.is_finite() and axis.dot(u.pos.direction_to(c.other))>.47
		blocked=closing and c.gap<=s.Assault.buffer(u,BUFFER)+1.
	# Never let a straggler in the open strand the rest of a squad
	# when its forward members have reached a free capture boundary.
	if moving and u.mission.catch_up and not u.mission.opposed and not c.breach and c.gap>23.:
		blocked=false
	# One forward scout at the stop line must not strand everyone else
	# behind him. Once a firing line is established ahead of the marker,
	# let the same scheduler bring the rear element up to it.
	if blocked and not c.breach and c.gap>=SCREENED_BOUND and line_ahead(s,u):
		blocked=false
	var follow_line=not u.mission.direct and c.guns>0 and c.gap>SCREENED_BOUND and (c.center-u.pos).dot(u.pos.direction_to(u.dest))>3.
	if blocked and not c.breach and not u.mission.defending and not u.mission.entered and (c.gap>BUFFER+2. or follow_line):
		var post=u.mission.post
		var advancing=post<0 or s.owner[post]!=u.team or u.mission.opposed
		# A covered attack need not sit through the entire observation
		# interval after real covering fire and the initial dispersal.
		var ready=s.Default.attacking(u) and c.guns>0 and u.contact and u.lead>=0 and not u.people[u.lead].pressure.pinned and u.spread.until<=s.tick
		var delay=18 if ready else TURN
		if advancing and c.blocked and s.tick-c.blocked_at>=delay:
			c.bound_until=s.tick+TURN
		if advancing and s.tick<c.bound_until:blocked=false
	if blocked:
		if not c.blocked:c.blocked_at=s.tick
		c.lost_at=-1
	elif c.blocked and moving and not c.other.is_finite():
		# A brief loss at a doorway should not restart the whole column.
		if c.lost_at<0:c.lost_at=s.tick
		blocked=s.tick-c.lost_at<12
	c.blocked=blocked
	if not c.breach:return
	var left=c.center.distance_to(u.dest)
	if left<c.remaining-1.:
		c.remaining=left
		c.advanced=s.tick
	var finished=u.mission.entered and (not u.mission.opposed or left<3.)
	var exhausted=u.morale<23. or u.alive<2 or s.tick-c.advanced>55 or s.tick-c.committed>=ENTRY_TIME
	var leader=u.people[c.leader]
	if not moving or not blocked or finished or exhausted or not standing(leader) or leader.job!=0:
		release_entry(s,c)

func consider(s,u,peers):
	var c=u.link
	if not c.blocked or not c.other.is_finite() or c.breach or s.tick<c.next_entry or s.tick<next_entry:return -INF
	if u.mission.direct or u.mission.defending or u.mission.entered or u.alive<2 or u.morale<36. or u.evading*2>u.alive:return -INF
	var post=u.mission.post
	if post>=0:
		if s.owner[post]==u.team and not u.mission.opposed:return -INF
		if s.heads[u.team][post]>=s.heads[1-u.team][post]+2 and u.mission.progress>0.:return -INF
	var lead=captain(u)
	if lead<0:return -INF
	if c.gap>34. and u.mission.post>=0 and not u.mission.catch_up:return -INF
	var m=u.people[lead]
	if m.avoiding() or m.hesitate>s.tick or m.stagger_until>s.tick:return -INF
	var wait=s.tick-c.blocked_at
	var remaining=c.center.distance_to(u.mission.center)-u.mission.radius
	# A forward trench may stop the approach well outside the flag.
	# Judge the bound to that occupied line while the objective is held.
	# The same leader, covering squad and single-entry limits still apply.
	if post>=0 and s.owner[post]==1-u.team and c.gap<=COVER_BUFFER:
		remaining=minf(remaining,maxf(.0,c.gap-BUFFER*.5))
	# When both lines still have room, give the covering squad more
	# time to engage before the leader considers committing to entry.
	var observe=roundi(lerpf(38.,64.,smoothstep(BUFFER,HOLD,c.gap)))
	if s.Assault.applies(s,u) and c.gap<24. and (c.guns or c.covered_by>=0):
		observe=14 if u.mission.command.opening else 24
	if wait<observe or remaining>ENTRY_DISTANCE or m.at.distance_to(c.center)>10.:return -INF
	var ready=0
	var allies=0
	var supporting=0
	for peer in peers:
		if peer==u or peer.alive==0:continue
		allies+=1
		if peer.retreat<=0. and (peer.link.blocked or peer.mission.entered or peer.aiming>0):
			ready+=1
			if peer.link.guns and peer.link.center.distance_to(c.center)<55.:supporting+=1
	# A stalled objective raises the priority, but cannot grant permission
	# without a capable leader, a viable route and enough active members.
	if allies>0 and ready==0:return -INF
	var strength=float(u.alive-u.evading)/u.people.size()
	if u.mission.post>=0 and not u.mission.direct and (supporting or c.guns) and (c.gap<=30. or u.mission.catch_up):
		# A supporting element can help a depleted, led squad reach the
		# capture boundary. The leader, readiness and strength gates remain.
		strength+=.32 if u.mission.catch_up else .18
		if c.gap<23. and c.guns and u.evading==0:strength+=.22
		if u.mission.present and supporting:strength+=.22
	return strength*16.+u.morale*.13+ready*3.+supporting*2.5+minf(wait*.12,16.)-remaining*.45-23.

# Check the next few steps of the real path, including its bend at a
# doorway. Two squads aiming at different ends of the zone can still
# funnel into one street. The leading squad has right of way.
static func next_section(u)->Vector2:
	var from=u.pos
	var left=6.
	for p in u.path:
		var gap=p.distance_to(from)
		if gap>=left:return from.move_toward(p,left)
		left-=gap
		from=p
	return from

static func occupied_approach(s,u,peers)->bool:
	# Preserve the queue for each actual neighbour across consecutive
	# checks. Otherwise one permitted tick restarts the entire wait.
	var prior=u.link.yielding_to
	u.link.yielding_to={}
	if u.mission.direct or u.mission.defending or u.link.breach or u.mission.entered or u.mission.catch_up or u.path.is_empty():return false
	var wait=false
	var ahead=next_section(u)
	var gap=u.link.center.distance_to(u.mission.center)
	for other in peers:
		if other==u or other.alive<2 or other.retreat>0. or other.aboard or other.mission.direct:continue
		var at=other.link.center
		var lead=gap-at.distance_to(u.mission.center)
		if not other.link.breach and (lead<-.5 or (absf(lead)<=.5 and other.id>u.id)):continue
		var dist=at.distance_to(u.pos)
		if dist>19. or not s.sight.clear(u.pos,at):continue
		var limit=9.5 if other.mission.entered else 13.
		var separation=at.distance_to(ahead)
		# Always allow a diverging route, including squads regrouping
		# on the same patch after an interruption.
		if separation>=limit or separation>=dist-.25:continue
		var since=prior.get(other.id,s.tick)
		u.link.yielding_to[other.id]=since
		if other.mission.entered and (other.mission.secured or other.mission.progress>.2):wait=true
		if other.link.permitted or other.link.breach or s.tick-since<49:wait=true
		# A stationary neighbour can be passed on the outside. An
		# occupied passage stays reserved while both units would overlap.
		if separation<8. and other.link.blocked and not other.mission.entered:wait=true
	return wait

# A support assignment expires as soon as its last shooter has to
# relocate, take cover, reload or attend to someone.
static func provides_fire(s,u,m)->bool:
	return (m.mark>=0 or m.watching>=0) and s.tick-m.fired<=18 and m.lift>.75 and m.ammo>0 and not m.refill_left and not m.cast and m.aim_at.is_finite() and m.at.distance_squared_to(m.prev)<.003 and s.contact_system.eligible(u,m)

static func regroup(s,u)->bool:
	var c=u.link
	if u.mission.direct or u.mission.defending or u.mission.entered or u.mission.catch_up or u.alive<3 or not u.contact:return false
	var ahead=(u.pos-c.center).dot(s.Assault.direction(u))
	if ahead<2.7:c.regroup_until=0
	if ahead>5.4 and s.tick>=c.regroup_after and c.guns:
		c.regroup_until=s.tick+33
		c.regroup_after=s.tick+60
	return s.tick<c.regroup_until

# Match a halted fire base to the most exposed advancing squad on the
# same order. The task names only a sector. An idle guard still has to
# locate a visible opponent in it from his own position.
static func support(s,peers):
	if peers.size()<2:return
	for guard in peers:
		var c=guard.link
		if Support.cover(s,guard,peers):continue
		if c.guns==0 or not c.hold or guard.medwork>0:continue
		var best=-INF
		var target=null
		for u in peers:
			if u==guard or u.link.hold or not available(u) or u.mission.direct or u.mission.defending:continue
			if not u.contact and u.alert<=s.tick:continue
			var d=c.center.distance_to(u.link.center)
			if d>(96. if s.Assault.applies(s,guard) else 55.):continue
			var score=(30. if u.link.breach else .0)+u.evading*2.-d*.31
			# Leave routine support to one squad. A call for relief or a
			# committed entry can still draw extra fire through Support.cover.
			if u.link.covered_by>=0 and not u.link.breach:continue
			if u.id==c.partner and s.tick<c.partner_until:score+=10.
			if u.mission.plan_state.active and u.mission.plan_state.partner==guard.id:score+=18.
			if score>best:
				best=score
				target=u
		if target==null:continue
		c.covering=target.id
		if c.partner!=target.id or s.tick>=c.partner_until:
			c.partner=target.id
			c.partner_until=s.tick+24
		if target.link.covered_by<0:target.link.covered_by=guard.id
		var plan=target.mission.plan_state
		if plan.active:
			for actor in guard.people:
				if Support.in_sector(s,guard,actor,plan.sector):
					plan.support_until=s.tick+19
					break
		c.role="掩护"+Roster.title(target)
		# A commander can allocate a sector to the other squad. The task
		# cannot rotate a rifle, reveal a contact or refresh personal memory.
		if target.link.other.is_finite():c.reported=s.Tactics.patch(target.link.other)

func schedule(s,peers):
	var mobile=[]
	var moving=0
	var ready=false
	var first=null
	var waiting=0
	var entering=0
	for u in peers:
		var c=u.link
		var base=u.mission.command.anchor(s,u)
		if c.guns>0 and not c.breach and available(u):
			for peer in peers:
				var task=peer.mission.plan_state
				if task.active and task.partner==u.id and peer.alive>=2 and s.tick-task.last_push<40 and not peer.link.blocked:
					base=true
					break
		var rally=available(u) and not c.blocked and regroup(s,u)
		if base or rally or (available(u) and not c.blocked and occupied_approach(s,u,peers)):
			c.hold=true
			c.role="火力掩护" if u.mission.command.anchor(s,u) else ("掩护换位" if base else ("接应后队" if rally else "接应友班"))
			if c.permitted:c.changed=s.tick
			c.permitted=false
			continue
		if not available(u) or c.blocked:
			if c.permitted:c.changed=s.tick
			c.permitted=false
			c.hold=c.blocked and not c.breach
			if c.hold:c.role="保持间距"
			if c.breach:
				entering+=1
				c.role="奉令突入"
			if c.blocked or u.mission.entered:ready=true
			continue
		mobile.append(u)
		if c.permitted:
			var elapsed=s.tick-c.changed
			var gain=c.origin.distance_to(c.center) if s.Assault.wing(u) else c.origin.distance_to(u.dest)-c.center.distance_to(u.dest)
			if gain>=4. or elapsed>=42:ready=true
			moving+=1
			if first==null or c.changed<first.link.changed:first=u
		else:waiting+=1
	var limit=mini(mobile.size(),2-entering if ready or moving>1 else 1)
	# Handover when there has been enough actual progress, with a timeout
	# to allow a partner to replace a stuck group. No double swap in a tick.
	var handoff=false
	if first and waiting>0 and moving>=limit:
		var gain=first.link.origin.distance_to(first.dest)-first.link.center.distance_to(first.dest)
		handoff=s.tick-first.link.changed>=TURN or gain>8.
		# Do not recall a pair halfway across a gap to satisfy the timer.
		if first.relay.active and first.relay.started and not first.relay.linking and first.relay.settled_count==0 and s.tick-first.relay.since<40:handoff=false
		for u in mobile:
			if not u.link.permitted and s.tick-u.link.changed<23:handoff=false
	if first and (moving>limit or handoff):
		first.link.permitted=false
		first.link.changed=s.tick
		moving-=1
	while moving<limit:
		var best=-INF
		var chosen=null
		for u in mobile:
			var c=u.link
			if c.permitted:continue
			var value=(s.tick-c.changed)*.22-c.center.distance_to(u.dest)*.3+u.morale*.05-u.evading
			# Prefer a free lane. A squad with several guns already firing
			# is more useful in place, but accrued waiting time wins out.
			value-=minf(5.,1.4*c.guns)
			if u.mission.plan_state.active:value+=15.
			if u.mission.command.following(s,u):value+=34.
			if s.Assault.applies(s,u) and u.mission.command.opening:value+=18.
			if s.Assault.applies(s,u):
				if s.Assault.wing(u):value+=12.
				if s.Assault.providing(s,u):value-=3.
			for other in mobile:
				if not other.link.permitted:continue
				var axis=u.pos.direction_to(u.mission.center)
				var lateral=absf((other.link.center-c.center).cross(axis))
				value-=maxf(.0,13.-lateral)*.53
			if value>best:
				best=value
				chosen=u
		if not chosen:break
		var c=chosen.link
		c.permitted=true
		c.changed=s.tick
		c.origin=c.center
		moving+=1
	for u in mobile:
		var c=u.link
		c.hold=not c.permitted
		if c.hold:c.role="接应友班"
		elif peers.size()>1:c.role="交替跟进" if ready or moving>1 else "先行接近"

# Share a destination across the force, but assign covering and moving
# elements inside each platoon. Path costs and cover claims stay global.
static func platoons(units:Array)->Array:
	var groups={}
	for u in units:
		if not groups.has(u.platoon):groups[u.platoon]=[]
		groups[u.platoon].append(u)
	return groups.values()

func decide(s,side):
	var orders={}
	var active=false
	for u in s.groups[side]:
		if not u.mission or u.people.is_empty():continue
		assess(s,u)
		if u.link.breach:active=true
		var key=u.id if u.mission.defending or u.mission.direct else u.mission.center
		if not orders.has(key):orders[key]=[]
		orders[key].append(u)
	if not active:
		var chosen=null
		var best=.0
		for peers in orders.values():
			for u in peers:
				var value=consider(s,u,peers)
				if value>best:
					best=value
					chosen=u
		if chosen:
			var c=chosen.link
			c.leader=captain(chosen)
			c.breach=true
			c.committed=s.tick
			c.advanced=s.tick
			c.remaining=c.center.distance_to(chosen.dest)
			c.entrants+=1
	for assigned in orders.values():
		for peers in platoons(assigned):coordinate_platoon(s,side,peers)

func coordinate_platoon(s,side,peers):
	if not peers[0].mission.direct and not peers[0].mission.defending:
		s.Assault.Command.coordinate(s,peers)
		if s.tick%6==side:Support.review(s,peers)
	if s.tick%6==side:Plan.review(s,peers)
	schedule(s,peers)
	support(s,peers)
	if s.tick%6==side and not peers[0].mission.direct and not peers[0].mission.defending:
		for u in peers:u.mission.support.assign_fire(s,u)

# Limit only motion that would eat into the gap. Sideways movement, yielding,
# carrying and leaving the area keep their own animation and path.
static func limit_step(s,u,m,p:Vector2)->Vector2:
	if m.job!=0 or m.yielding or u.retreat>0. or not u.auto:return p
	# An approaching enemy cannot push a posted sentry out of cover.
	if m.settled and s.Default.guarding(u) and not m.avoiding():return p
	var aid=u.kind==Roster.AID
	if aid and m.aid_call>=0:return p
	var other=m.friend_pos if aid else m.rival_pos
	if not other.is_finite():return p
	if not aid and m.seat>=0 and s.Default.guarding(u) and s.behavior.taken.has(m.seat):
		var post=s.behavior.spots[m.seat]
		if (p-m.at).dot(post-m.at)>0. and u.mission.contains(p) and s.Default.guard_screen(s,u,m,m.seat,post):return p
	var buffer=AID_BUFFER if aid else (ENTRY_BUFFER if u.link.breach else BUFFER)
	if not aid and not u.link.breach:buffer=s.Assault.buffer(u,buffer)
	if m.seat>=0 and s.Default.local_watch(s,u):
		var place=s.behavior.spots[m.seat]
		if s.behavior.taken.has(m.seat) and s.Default.local_screen(s,m,m.seat,place) and (p-m.at).dot(place-m.at)>0.:
			buffer=minf(buffer,place.distance_to(other)-2.)
	if not aid and not u.link.breach and m.seat>=0 and s.Default.attacking(u):
		# A hold stops the formation, not a runner with a real reservation.
		# Ease into the protected spot, never use it to cross open ground.
		var point=s.behavior.spots[m.seat]
		if not m.settled and s.behavior.taken.has(m.seat) and (p-m.at).dot(point-m.at)>0.:
			# Only the runner holding the checked, screened reservation gets
			# a smaller stop line. Open fallback positions have no such pass.
			var minimum=COVER_BUFFER
			var screened=m.movement.screened_slot==m.seat or (u.relay.linking and m.relay_role==s.Relay.TRAVEL)
			if screened and s.behavior.screens(m.seat,point,other):
				minimum=SCREENED_BOUND
			buffer=minf(buffer,clampf(point.distance_to(other)-1.,minimum,BUFFER))
	var away=m.at-other
	var gap=away.length()
	if gap>buffer+2. or gap<.001:return p
	away/=gap
	var delta=p-m.at
	var closing=-delta.dot(away)
	if closing>0.:delta+=away*closing*(1.-smoothstep(buffer,buffer+2.,gap))
	# Let a returning team walk out of a cluster instead of oscillating
	# between two neighbours on either side of the return path.
	if aid and gap<6. and m.aid_post.is_finite():
		var next=m.detour[0] if not m.detour.is_empty() else m.aid_post
		if (next-m.at).dot(p-m.at)>0.:return p
	var step_back=buffer-.6 if aid else (7. if u.link.breach else 16.)
	if gap<step_back and not m.avoiding() and m.motion.y<.24 and m.stagger_until<=s.tick and m.hesitate<=s.tick and m.farewell_until<=s.tick:
		# Respect a real screen between the two men. Still limit forward
		# motion, but proximity alone must not push a rifle off the wall.
		if not aid and m.settled and s.behavior.faces(m,other):return m.at+delta
		var back=away*minf(.22 if aid else (.14 if u.link.breach else .23),(step_back-gap)*.32)
		if s.valid(m.at+back) and delta.dot(away)<back.length():delta=back
	return m.at+delta
