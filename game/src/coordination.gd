extends RefCounted
## All squads read the same pre-move positions. Retain numbers and points only,
## never references back to the match or squad.
const Roster=preload("res://src/roster.gd")
const HOLD=56.
const RELEASE=64.
const BUFFER=40.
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
	var breach=false
	var leader=-1
	var next_entry=0
	var committed=0
	var advanced=0
	var remaining=INF
	var entrants=0
	var yielding_since=-1
	var patient=-1

var next_entry=0

static func standing(m):
	return not m.lost and m.wounded<=0. and m.down<.14 and not m.on_bed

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
	# Symmetric visibility. Ignore a pair only when neither could improve
	# their current nearest neighbour. A wall is never a contact.
	for a in lines[0]:
		var m=a[2]
		for b in lines[1]:
			var n=b[2]
			var d=m.at.distance_squared_to(n.at)
			if d>RELEASE*RELEASE:continue
			var left=d<m.at.distance_squared_to(m.rival_pos)
			var right=d<n.at.distance_squared_to(n.rival_pos)
			if not (left or right) or not s.sight.clear(m.at,n.at):continue
			if left:
				m.rival_pos=n.at
				m.rival=n.identity
			if right:
				n.rival_pos=m.at
				n.rival=m.identity
	for side in 2:
		for item in lines[side]:
			var c=item[0].link
			var m=item[2]
			var gap=m.at.distance_to(m.rival_pos)
			if gap<c.gap:
				c.gap=gap
				c.other=m.rival_pos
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

func assess(s,u):
	var c=u.link
	c.hold=false
	c.role=""
	var moving=available(u)
	var toward=c.other.is_finite() and (u.dest-c.center).dot(c.other-c.center)>0.
	# The wider release band prevents rapid start/stop oscillations. Once
	# the formation is steady and the original spacing has been restored,
	# let the ordinary scheduler allocate another step toward the zone.
	var settling=c.blocked and (s.tick-c.blocked_at<38 or c.breach or u.mission.entered)
	var blocked=moving and toward and c.gap<=(RELEASE if settling else HOLD)
	# On the outer approaches, give covering fire one full turn before
	# offering a short bound to the squad scheduler. Nobody gets to close
	# inside the personal buffer without the usual leader authorisation.
	if blocked and not c.breach and not u.mission.defending and not u.mission.entered and c.gap>BUFFER+2.:
		var post=u.mission.post
		var advancing=post<0 or s.owner[post]!=u.team or u.mission.opposed
		if advancing and c.blocked and s.tick-c.blocked_at>=TURN:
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
	if u.mission.defending or u.mission.entered or u.alive<2 or u.morale<36. or u.evading*2>u.alive:return -INF
	var post=u.mission.post
	if post>=0:
		if s.owner[post]==u.team and not u.mission.opposed:return -INF
		if s.heads[u.team][post]>=s.heads[1-u.team][post]+2 and u.mission.progress>0.:return -INF
	var lead=captain(u)
	if lead<0:return -INF
	var m=u.people[lead]
	if m.avoiding() or m.hesitate>s.tick or m.stagger_until>s.tick:return -INF
	var wait=s.tick-c.blocked_at
	var remaining=c.center.distance_to(u.mission.center)-u.mission.radius
	# When both lines still have room, give the covering squad more
	# time to engage before the leader considers committing to entry.
	var observe=roundi(lerpf(38.,64.,smoothstep(BUFFER,HOLD,c.gap)))
	if wait<observe or remaining>ENTRY_DISTANCE or m.at.distance_to(c.center)>10.:return -INF
	var ready=0
	var allies=0
	for peer in peers:
		if peer==u or peer.alive==0:continue
		allies+=1
		if peer.retreat<=0. and (peer.link.blocked or peer.mission.entered or peer.aiming>0):ready+=1
	# A stalled objective raises the priority, but cannot grant permission
	# without a capable leader, a viable route and enough active members.
	if allies>0 and ready==0:return -INF
	var strength=float(u.alive-u.evading)/u.people.size()
	return strength*16.+u.morale*.13+ready*3.+minf(wait*.12,16.)-remaining*.45-23.

# Leave a common approach free for a squad already using it. Do not
# block independent orders, an authorised entry or a stalled capture.
static func occupied_approach(s,u,peers)->bool:
	if u.mission.direct or u.mission.defending or u.link.breach or u.mission.entered or u.path.is_empty():return false
	var toward=u.pos.direction_to(u.dest)
	for other in peers:
		if other==u or other.alive<2 or other.retreat>0. or other.aboard:continue
		var rel=other.link.center-u.pos
		if rel.length_squared()>169. or rel.dot(toward)<3. or absf(rel.cross(toward))>8.:continue
		if other.link.center.distance_to(u.mission.center)>=u.pos.distance_to(u.mission.center)-1.:continue
		if not s.sight.clear(u.pos,other.link.center):continue
		if other.mission.entered and (other.mission.secured or other.mission.progress>.2):return true
		if u.link.yielding_since<0:u.link.yielding_since=s.tick
		if s.tick-u.link.yielding_since<49:return true
		return false
	u.link.yielding_since=-1
	return false

func schedule(s,peers):
	var mobile=[]
	var moving=0
	var ready=false
	var first=null
	var waiting=0
	var entering=0
	for u in peers:
		var c=u.link
		if available(u) and not c.blocked and occupied_approach(s,u,peers):
			c.hold=true
			c.role="接应友班"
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
			var gain=c.origin.distance_to(u.dest)-c.center.distance_to(u.dest)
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

func decide(s,side):
	var orders={}
	var active=false
	for u in s.groups[side]:
		if not u.mission or u.people.is_empty():continue
		assess(s,u)
		if u.link.breach:active=true
		var key=u.id if u.mission.defending else u.mission.center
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
	for peers in orders.values():schedule(s,peers)

# Limit only motion that would eat into the gap. Sideways movement, yielding,
# carrying and leaving the area keep their own animation and path.
static func limit_step(s,u,m,p:Vector2)->Vector2:
	if m.job!=0 or m.yielding or u.retreat>0. or not u.auto:return p
	var aid=u.kind==Roster.AID
	if aid and u.care and not u.medwork:return p
	var other=m.friend_pos if aid else m.rival_pos
	if not other.is_finite():return p
	var buffer=AID_BUFFER if aid else (ENTRY_BUFFER if u.link.breach else BUFFER)
	var away=m.at-other
	var gap=away.length()
	if gap>buffer+2. or gap<.001:return p
	away/=gap
	var delta=p-m.at
	var closing=-delta.dot(away)
	if closing>0.:delta+=away*closing*(1.-smoothstep(buffer,buffer+2.,gap))
	# Let a returning team walk out of a cluster instead of oscillating
	# between two neighbours on either side of the return path.
	if aid and gap<6. and u.order=="返回队后" and (u.dest-m.at).dot(p-m.at)>0.:return p
	var step_back=buffer-.6 if aid else (7. if u.link.breach else 16.)
	if gap<step_back and not m.avoiding() and m.motion.y<.24 and m.stagger_until<=s.tick and m.hesitate<=s.tick and m.farewell_until<=s.tick:
		var back=away*minf(.22 if aid else (.14 if u.link.breach else .23),(step_back-gap)*.32)
		if s.valid(m.at+back) and delta.dot(away)<back.length():delta=back
	return m.at+delta
