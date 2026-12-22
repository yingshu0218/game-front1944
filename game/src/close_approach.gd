extends RefCounted
## Per-person choice for the last short leg of an area order.
## No actor references, map IDs, world axes or reads of unseen defenders.
enum { FREE, COVER, SHIFT, ENTER }
const REACH=10.
const NEAR=34.
var choice=FREE
var ready_at=-1
var goal=Vector2.INF
var sheltered=false
var retry=-1
var last_scan=-100
var start=-1
var closest=INF
var progress=-1
var last_seen=-100
var danger=Vector2.INF

func clear():
	choice=FREE
	goal=Vector2.INF
	ready_at=-1
	start=-1

func observe(s,m):
	if m.rival_pos.is_finite():
		last_seen=s.tick
		danger=m.rival_pos
	elif m.notice_until>s.tick and m.notice_origin.is_finite():
		last_seen=s.tick
		danger=m.notice_origin

func focus(s,u,m)->Vector2:
	if m.rival_pos.is_finite():return m.rival_pos
	if s.tick-last_seen<15:return danger
	if u.link.other.is_finite():return u.link.other
	return m.aim_at

static func fit(s,m)->bool:
	return s.Relay.available(m,s.tick) and m.preference==s.Pose.FREE and not m.cast and not m.escape and m.cover_for<0 and m.hide_until<=s.tick

# The last active shooter watches, even if nearest to the boundary.
func willing(s,u,m,p:Vector2,protected:bool)->bool:
	if not fit(s,m) or m.refill_left or m.ammo<=0 or s.Relay.in_burst(s,m):return false
	if not m.decision.willing(s,m,protected) or not u.mission.contains(p):return false
	if s.spacing.room(u.team,m.identity,p,true)<3.24 or not s.valid(p):return false
	var at=focus(s,u,m)
	var exposed=at.is_finite() and m.at.distance_squared_to(at)<NEAR*NEAR and (m.rival_pos.is_finite() or s.sight.clear(p,at) or s.tick-last_seen<15)
	if exposed:
		if not u.link.breach or p.distance_squared_to(at)<s.Coordination.ENTRY_BUFFER**2:return false
		if not m.movement.backed(s,u,m,at):
			m.movement.called=s.tick
			return false
	elif m.movement.risk(s.tick,m.at,p)>1.5 and not protected:return false
	if s.Coordination.provides_fire(s,u,m) and not m.movement.backed(s,u,m,m.aim_at):return false
	return true

# Walkable places just inside the boundary. Never count a through-wall
# straight line as a short dash. Prefer a reachable firing position.
func landing(s,u,m)->Vector2:
	var a=u.mission
	var delta=m.at.direction_to(a.center)
	var target=m.at+delta*(m.at.distance_to(a.center)-a.radius+2.)
	var threat=focus(s,u,m)
	var limit=threat.is_finite() and m.at.distance_squared_to(threat)<NEAR*NEAR
	var seat=s.behavior.preview(s,u,m,target,true,false,s.behavior.REJOIN)
	sheltered=seat.is_finite() and a.contains(seat) and m.at.distance_squared_to(seat)<144.
	if limit and sheltered and seat.distance_squared_to(threat)<s.Coordination.ENTRY_BUFFER**2:sheltered=false
	if sheltered:return seat
	var best=INF
	var point=Vector2.INF
	for k in [0.,-1.,1.,-2.,2.,-3.,3.]:
		var q=target+delta.orthogonal()*k*1.6
		if not a.contains(q) or not s.valid(q) or m.at.distance_squared_to(q)>144.:continue
		if limit and q.distance_squared_to(threat)<s.Coordination.ENTRY_BUFFER**2:continue
		var room=s.spacing.room(u.team,m.identity,q,true)
		if room<3.24 or not s.walls.room_for_feet(q,m.collision_radius()):continue
		var score=m.at.distance_to(q)+m.movement.risk(s.tick,m.at,q)+maxf(.0,9.-room)*.18
		if score>=best:continue
		if not s.sight.clear(m.at,q) or not s.valid(m.at.lerp(q,.5)) or not s.valid(m.at.lerp(q,.75)):continue
		best=score
		point=q
	return point

func reserve(s,u,m,p:Vector2):
	goal=p
	choice=ENTER
	ready_at=m.decision.depart(s,m)
	s.spacing.claim(u.team,m.identity,p)

# The old seat and the ability to fire survive until the first real step.
func launch(s,u,m)->bool:
	if not willing(s,u,m,goal,sheltered):return false
	if sheltered:
		var a=u.mission
		var target=m.at.move_toward(a.center,m.at.distance_to(a.center)-a.radius+2.)
		var seat=s.behavior.preview(s,u,m,target,true,false,s.behavior.REJOIN)
		if not seat.is_equal_approx(goal) or not s.behavior.choose(s,u,m,target,true,Vector2.INF,false,s.behavior.REJOIN):return false
		goal=s.behavior.spots[m.seat]
	else:
		if not s.sight.clear(m.at,goal) or not s.walls.room_for_feet(goal,m.collision_radius()):return false
		s.behavior.release(m)
		m.detour.clear()
		s.contact_system.release(m,s.tick+1)
	m.relay_role=s.Relay.TRAVEL
	m.relay_point=goal
	m.relay_start=m.at
	m.relay_depart=s.tick
	m.relay_stop=0
	m.field_offset=(goal-u.pos).limit_length(8.6)
	s.spacing.claim(u.team,m.identity,goal)
	start=s.tick
	progress=start
	closest=m.at.distance_to(goal)
	return true

# Pin the support element to real positions, not the squad marker.
# If the current view is blind, look for another screened firing angle.
func cover(s,u,m,can_shift:bool):
	var at=focus(s,u,m)
	var seen=at.is_finite()
	var armed=not m.refill_left and m.ammo>0
	var firing=s.Relay.in_burst(s,m) or s.Coordination.provides_fire(s,u,m)
	if can_shift and seen and armed and not firing and not m.aim_at.is_finite() and s.tick-last_scan>=17 and s.tick-m.fired>14 and m.edge==0:
		last_scan=s.tick
		if s.behavior.choose(s,u,m,m.at,false,Vector2.INF,false,s.behavior.ANGLE):
			choice=SHIFT
			m.relay_role=s.Relay.SUPPORT
			m.relay_point=s.behavior.spots[m.seat]
			m.relay_stop=0
			return
	choice=COVER
	if m.relay_role!=s.Relay.SUPPORT:u.relay.join(s,m,1-u.relay.moving_side)
	m.relay_stop=mini(10,m.relay_stop+1) if m.at.distance_squared_to(m.prev)<.0016 else 0

func advance(s,u,m)->bool:
	if choice==SHIFT:
		if m.seat<0 or s.tick>m.seat_until:
			s.Relay.clear_member(m)
		elif m.at.distance_squared_to(s.behavior.spots[m.seat])<=m.arrival_sq(.19):
			m.settled=true
			s.behavior.count_arrived+=1
			last_scan=s.tick
			choice=COVER
		return false
	if choice!=ENTER:return false
	if start<0:
		if s.tick<ready_at:
			s.spacing.claim(u.team,m.identity,goal)
			return true
		if launch(s,u,m):return true
		retry=s.tick+5
	else:
		var left=m.at.distance_to(goal)
		if left<closest-.3:
			closest=left
			progress=s.tick
		if left*left<=m.arrival_sq(.19) and u.mission.contains(m.at):
			if m.seat>=0 and not m.settled:
				m.settled=true
				s.behavior.count_arrived+=1
			m.next_scan=mini(m.next_scan,s.tick+1)
			last_scan=s.tick
		elif m.relay_point==goal and s.tick-progress<14 and s.tick-start<51:
			if u.link.breach or not m.rival_pos.is_finite() or m.at.distance_squared_to(m.rival_pos)>NEAR*NEAR or u.mission.contains(m.at):
				return true
		if m.seat>=0 and not m.settled and s.behavior.spots[m.seat]==goal:
			s.behavior.release(m)
		retry=s.tick+8
	s.Relay.clear_member(m)
	return false

static func applies(s,u)->bool:
	var a=u.mission
	if not s.Assault.applies(s,u) or u.alive<2:return false
	if not a.catch_up and not u.link.breach and not (u.link.blocked and u.pos.distance_to(a.center)<=a.radius+9.):return false
	for m in u.people:
		if s.Coordination.standing(m) and m.at.distance_squared_to(a.center)<=(a.radius+REACH)**2:return true
	return false

static func review(s,u):
	var r=u.relay
	var t=s.tick
	var a=u.mission
	if not r.finishing:
		if r.active:r.reset(u,t)
		r.finishing=true
		r.active=true
		r.started=true
		r.linking=true
		r.closing=true
		r.since=t
		r.remaining=u.pos.distance_to(u.dest)+16.
	var busy=false
	var nearby=[]
	var shifting=false
	for m in u.people:
		var step=m.movement.approach
		step.observe(s,m)
		if not fit(s,m):
			if step.choice!=FREE:s.Relay.clear_member(m)
			continue
		if step.advance(s,u,m):
			busy=true
			continue
		if step.choice==SHIFT:
			shifting=true
			continue
		if m.at.distance_to(a.center)>a.radius+REACH:
			if step.choice!=FREE:s.Relay.clear_member(m)
			continue
		nearby.append(m)
	var runner=null
	var to=Vector2.INF
	var best=-INF
	if not busy and t>=r.retry_at:
		r.retry_at=t+4
		for m in nearby:
			var step=m.movement.approach
			if a.contains(m.at) or t<step.retry or m.refill_left or m.cast or s.Relay.in_burst(s,m):continue
			var q=step.landing(s,u,m)
			if not q.is_finite() or not step.willing(s,u,m,q,step.sheltered):continue
			var bid=m.decision.bid(m)-s.Relay.fire_value(s,m)-m.at.distance_to(q)*.42-m.movement.risk(t,m.at,q)
			if step.sheltered:bid+=3.
			if bid>best:
				best=bid
				runner=m
				to=q
	for m in nearby:
		var step=m.movement.approach
		if m==runner:
			if m.relay_role!=s.Relay.SUPPORT:r.join(s,m,1-r.moving_side)
			step.reserve(s,u,m,to)
		elif a.contains(m.at) or m.rival_pos.is_finite() or m.aim_at.is_finite() or (step.focus(s,u,m).is_finite() and m.settled):
			step.cover(s,u,m,not shifting)
			if step.choice==SHIFT:shifting=true
		elif step.choice!=FREE:s.Relay.clear_member(m)
