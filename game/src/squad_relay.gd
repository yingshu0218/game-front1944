extends RefCounted
## A single per-unit decision, made before any member moves. Positions,
## activity and focus come from the previous completed simulation tick.
## No view state or random draws. Never retain a member or a unit reference.
const Partner=preload("res://src/partner_motion.gd")
enum { FREE, SUPPORT, WAIT, TRAVEL, SETTLE }
var active=false
var started=false
var moving_side=1
var since=0
var quiet=0
var retry_at=0
var remaining=.0
var destination=Vector2.ZERO
var handoffs=0
var steps=0
var escapes=0
var support_count=0
var forward_count=0
var settled_count=0
var rolling_id=-1
var rolling_until=-1

static func clear_member(m):
	if m.relay_role!=FREE:m.detour.clear()
	m.relay_side=-1
	m.relay_role=FREE
	m.relay_stop=0
	m.relay_depart=-1
	m.relay_point=Vector2.INF
	m.relay_start=Vector2.INF

func reset(u,t:int,delay:int=0):
	if active:
		for m in u.people:
			if m.relay_role!=FREE:
				clear_member(m)
	active=false
	started=false
	remaining=.0
	quiet=0
	retry_at=t+delay
	support_count=0
	forward_count=0
	settled_count=0
	rolling_id=-1
	rolling_until=-1

static func available(m,t:int) -> bool:
	return not m.vault and m.spread_until<=t and not m.avoiding() and not m.lost and m.hp>.0 and m.wounded<=.0 and m.down<=.01 and m.job==0 and m.hand==0 and not m.on_bed and not m.helping and not m.yielding and m.work_pose<.12 and m.farewell_until<=t and m.stagger_until<=t and m.hesitate<=t

static func ready(m) -> bool:
	if m.ammo<=0 or (m.seat>=0 and not m.settled) or m.relay_stop<2 or m.lift<.8 or m.brace>=.1 or not m.aim_at.is_finite():return false
	return (m.mark!=-1 or m.watching!=-1) and absf(angle_difference(m.heading,(m.aim_at-m.at).angle()))<.29

static func in_burst(s,m)->bool:
	return m.mark>=0 and m.sequence_left>0 and m.sequence_left<s.Gear.TRAIN[m.kit]

# Ease out of a stride without locking the boots to a moving formation.
static func stop_point(s,m) -> Vector2:
	var slide=(m.at-m.prev).limit_length(.29)
	var p=m.at+slide*.89
	if not s.valid(p) or not s.sight.clear(m.at,p):return m.at
	return p

func join(s,m,side:int):
	m.relay_side=side
	m.relay_role=WAIT if side==moving_side else SUPPORT
	m.relay_point=stop_point(s,m)
	m.relay_start=m.at
	m.relay_stop=0
	m.detour.clear()
	m.shift_goal=Vector2.INF
	m.beat_until=-1
	m.move_style=0
	if m.relay_role==SUPPORT and m.seat>=0 and not m.settled:
		m.relay_point=s.behavior.spots[m.seat]
	elif m.seat>=0 and not m.settled:s.behavior.release(m)
	if m.relay_role==WAIT:s.contact_system.release(m,s.tick+1)

func begin(s,u):
	var first=-1
	var best=-INF
	var count=0
	for i in u.people.size():
		var m=u.people[i]
		if not available(m,s.tick) or m.at.distance_squared_to(u.pos)>72.:continue
		count+=1
		var score=m.lift+(.64 if m.settled else .0)+(.74 if m.aim_at.is_finite() else .0)-m.stride*.31
		if in_burst(s,m):score+=3.
		if score>best:
			first=i
			best=score
	if count<2:return
	active=true
	started=false
	since=s.tick
	quiet=0
	moving_side=1
	var ordinal=0
	for k in u.people.size():
		var m=u.people[(first+k)%u.people.size()]
		if not available(m,s.tick) or m.at.distance_squared_to(u.pos)>72.:continue
		join(s,m,ordinal%2)
		if u.mission and m.relay_role==SUPPORT and m.seat<0:
			s.behavior.choose(s,u,m,m.at)
			if m.seat>=0:m.relay_point=s.behavior.spots[m.seat]
		ordinal+=1
	Partner.pair(s,u)

# Sample a fixed place on the current order's polyline. The shared unit
# marker can advance only that far before the movers actually settle.
func next_place(u):
	var p=u.pos
	remaining=.0
	var span=3.08+.18*(u.id%3)
	for point in u.path:
		var d=p.distance_to(point)
		var part=minf(d,span-remaining)
		p=p.move_toward(point,part)
		remaining+=part
		if remaining>=span-.001:break
	destination=p

func start_step(s,u,swap:bool):
	if swap:
		moving_side=1-moving_side
		handoffs+=1
	steps+=1
	since=s.tick
	started=true
	next_place(u)
	var rank=0
	for i in u.people.size():
		var m=u.people[i]
		if m.relay_side<0:continue
		m.detour.clear()
		if m.relay_side!=moving_side:
			# Preserve a finished foot plant and action across the handoff.
			if m.relay_role!=SUPPORT:
				if m.seat>=0 and not m.settled:s.behavior.release(m)
				m.relay_point=m.at if m.relay_stop>0 else stop_point(s,m)
			m.relay_role=SUPPORT
			if m.seat<0:
				s.behavior.choose(s,u,m,m.at)
				if m.seat>=0:m.relay_point=s.behavior.spots[m.seat]
			continue
		m.relay_stop=0
		if m.seat>=0:s.behavior.release(m)
		m.relay_start=m.at
		m.relay_depart=s.tick+1+mini(rank*2,8)+(u.id+steps)%2
		if m.cue_role==Partner.ACK:m.relay_depart=maxi(m.relay_depart,m.cue_start+7)
		rank+=1
		# Limit formation corrections across corners. Preserve the requested
		# route, formation and the original grid collision solver.
		var slot=s.formation_point(u,m,i)
		var goal=m.at+(destination-u.pos)+(slot-m.at).limit_length(3.65)
		m.relay_point=goal if s.valid(goal) else s.nearest(goal)
		if u.auto:
			s.behavior.choose(s,u,m,m.relay_point,true)
			if m.seat>=0:m.relay_point=s.behavior.spots[m.seat]
			elif u.spread.deployed(s,u):
				m.relay_point=u.spread.open_place(s,u,m,destination,m.relay_point,true)
		m.relay_role=TRAVEL
		s.contact_system.release(m,s.tick+1)
	if swap:
		Partner.pair(s,u)
		for m in u.people:
			if m.relay_role==TRAVEL and m.cue_start==s.tick and m.cue_role==Partner.ACK:m.relay_depart=s.tick+7

func update(s,u,blocked:bool):
	var t=s.tick
	if blocked or u.path.is_empty() or u.kind==s.Roster.AID or u.waiting or u.aboard or u.arriving or u.medwork>0 or u.retreat>0. or u.dug or u.entrench>0. or u.order in ["撤回","重整"] or u.stance==s.Pose.GROUND:
		if active:reset(u,t)
		return
	if not active:
		if t<retry_at or not u.contact or u.aiming==0 or u.gather>t:return
		begin(s,u)
		if not active:return
	quiet=0 if u.contact or u.aiming>0 else quiet+1
	if quiet>=9:
		reset(u,t,4)
		return
	var waiting=0
	var safe=0
	var engaged=0
	var inbound=0
	var stationary=0
	var willing=0
	var reserve=false
	for m in u.people:
		if not available(m,t) or m.at.distance_squared_to(u.pos)>91.:
			if m.relay_role!=FREE:clear_member(m)
			continue
		if m.relay_role==FREE:
			reserve=true
			continue
		# A teammate may have vacated a usable spot since the handoff.
		# Look again without interrupting a reserved path or a corner.
		var en_route=m.relay_role==TRAVEL and remaining>.9 and m.at.distance_squared_to(m.relay_point)>1.
		if u.auto and m.seat<0 and (en_route or m.relay_role==SUPPORT) and t>=m.recheck:
			m.recheck=t+8+m.number%4
			s.behavior.choose(s,u,m,m.relay_point,m.relay_role==TRAVEL)
			if m.seat>=0:
				m.relay_point=s.behavior.spots[m.seat]
				m.relay_stop=0
		var still=m.at.distance_squared_to(m.prev)<.0016 and m.stride<.15
		m.relay_stop=mini(m.relay_stop+1,10) if still else 0
		if m.relay_role==SUPPORT:
			if m.seat>=0 and not m.settled and m.at.distance_squared_to(m.relay_point)<.13:
				m.settled=true
				s.behavior.count_arrived+=1
			waiting+=1
			if ready(m):
				safe+=1
				if t-m.fired<=12:engaged+=1
		else:
			inbound+=1
			var gap=m.at.distance_squared_to(m.relay_point)
			if m.seat>=0 and not m.settled and gap<.19:
				m.settled=true
				s.behavior.count_arrived+=1
			if m.relay_role==TRAVEL and t>=m.relay_depart and gap<(.19 if m.seat>=0 else .62):
				m.relay_role=SETTLE
				m.next_scan=mini(t+1,m.next_scan)
			if m.relay_role==SETTLE and m.relay_stop>=2 and gap<.23:
				stationary+=1
				if ready(m) and m.at.distance_squared_to(m.relay_start)>.36:willing+=1
	if reserve:
		for m in u.people:
			if m.relay_role!=FREE or not available(m,t) or m.at.distance_squared_to(u.pos)>64.:continue
			if waiting<=inbound or (started and remaining<1.4):
				join(s,m,1-moving_side)
				waiting+=1
			else:
				join(s,m,moving_side)
				inbound+=1
	if waiting==0 or inbound==0:
		# Rebuild the two groups from the available members next tick.
		reset(u,t,1)
		return
	if not started and safe>0 and (engaged>0 or t-since>=9):
		start_step(s,u,false)
	elif started and remaining<.025 and willing>0 and stationary*2>=inbound:
		# A voluntary exchange can wait for the last few rounds. Only
		# delay a short tail, never a new burst or a direct movement order.
		if t-since<53:
			for m in u.people:
				if m.relay_role==SUPPORT and in_burst(s,m) and m.sequence_left<=3 and t-m.fired<=2:return
		start_step(s,u,true)
	elif t-since>=(58 if started else 26):
		# A blocked destination must not manufacture a successful handoff.
		escapes+=1
		reset(u,t,13)

# Take the HUD counts after movement, relief and damage. A newly unavailable
# member must not remain visible as part of the handoff for one more tick.
func finish(u,t:int):
	support_count=0
	forward_count=0
	settled_count=0
	for m in u.people:
		if m.relay_role==FREE:continue
		if not available(m,t):
			clear_member(m)
		elif m.relay_role==SUPPORT:
			support_count+=1
		else:
			forward_count+=1
			if m.relay_role==SETTLE and m.relay_stop>=2 and m.at.distance_squared_to(m.relay_point)<.23:
				settled_count+=1
	if support_count==0 or forward_count==0:
		reset(u,t,1)
		if u.alive>0 and u.retreat<=0 and not u.path.is_empty():u.state=u.order

func allowance(distance:float) -> float:
	if not active:return distance
	return minf(distance,remaining) if started else .0

static func point(s,m) -> Vector2:
	m.on_route=m.relay_role==SUPPORT or m.relay_role==SETTLE
	m.tracking_step=m.on_route and m.relay_stop<2 and m.aim_at.is_finite() and m.at.distance_squared_to(m.relay_point)>.027
	m.move_style=0
	m.strain=maxf(.0,m.strain-(.032 if m.cover else .021))
	if m.relay_role==TRAVEL and s.tick<m.relay_depart:return m.at
	if m.relay_role in [SUPPORT,WAIT] and m.relay_stop>0 and (m.seat<0 or m.settled):m.relay_point=m.at
	return m.relay_point

static func label(m) -> String:
	match m.relay_role:
		SUPPORT:return "留步掩护" if ready(m) else "掩护就位"
		WAIT:return "等待队友"
		TRAVEL:return "交替前进" if m.walking.x>.28 else "准备起步"
		SETTLE:return "接替掩护" if ready(m) else "收步就位"
	return ""
