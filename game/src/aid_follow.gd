extends RefCounted
const Roster=preload("res://src/roster.gd")
const Evac=preload("res://src/evacuation.gd")
const STANDOFF=13.
const SEARCH=18.
const KEEP=23.
const GAP=8.

# The rear follows the actual infantry line, never the objective marker.
# Transient data only. Do not hold references to a match or to its members.
class Rear:
	var axis=Vector2.RIGHT
	var center=Vector2.ZERO
	var people=PackedVector2Array()
	var reports=PackedVector2Array()
	var close=PackedVector2Array()

	func survey(s,u,observer=null):
		var lines=[]
		var middle=Vector2.ZERO
		for v in s.groups[u.team]:
			if v.kind!=Roster.INF or v.alive<=0 or v.aboard:continue
			lines.append(v.link.center)
			middle+=v.link.center
			for person in v.people:
				if s.Coordination.standing(person):people.append(person.at)
		# The line is a formation reference. Use the individual medic's
		# warning and observations when rating a protected position.
		if observer:
			var warning=observer.mind.bearing(observer,s.tick)
			if warning.is_finite():reports.append(warning)
		# A visible flanker may already be behind the infantry screen.
		# Do not query distant or unseen enemy positions to plan the route.
		for foe in s.groups[1-u.team]:
			if foe.kind!=Roster.INF or foe.aboard or foe.alive<=0:continue
			for enemy in foe.people:
				if not s.Coordination.standing(enemy):continue
				for medic in u.people:
					if observer and observer!=medic:continue
					if not s.Coordination.standing(medic) or medic.at.distance_squared_to(enemy.at)>24.*24.:continue
					if not s.Mind.can_look(s,medic,medic.at,enemy.at) or s.behavior.Corner.screened(s,enemy,medic.at):continue
					if s.sight.clear(medic.at,enemy.at):
						close.append(enemy.at)
						break
		if lines.is_empty():
			center=u.pos
			axis=Vector2.RIGHT if u.team==s.attacker else Vector2.LEFT
			return
		middle/=lines.size()
		axis=-Evac.rear_axis(s,u,middle,middle)
		var depths=[]
		for p in lines:depths.append((p-middle).dot(axis))
		depths.sort()
		var tail=maxf(depths[0],depths[depths.size()/2]-14.)
		center=middle+axis*(tail-STANDOFF)

	func direction(s,m)->Vector2:
		if s.tick<m.notice_until and m.notice_origin.is_finite():return m.notice_origin
		var local=m.mind.bearing(m,s.tick)
		if local.is_finite():return local
		var closest=Vector2.INF
		for p in close if not close.is_empty() else reports:
			if m.at.distance_squared_to(p)<m.at.distance_squared_to(closest):closest=p
		# Before contact, use the line's forward bearing only.
		return closest if closest.is_finite() else center+axis*60.

	func clear_of_line(p:Vector2,margin:float)->bool:
		if (p-center).dot(axis)>STANDOFF-margin:return false
		for enemy in close:
			if p.distance_squared_to(enemy)<14.*14.:return false
		for f in people:
			if p.distance_squared_to(f)<margin*margin:return false
		return true

static func available(u,m)->bool:
	if not u.auto or u.retreat>0. or u.aboard or u.waiting or u.entrench>0. or u.dug:return false
	if m.job or m.hand or m.lost or m.wounded>0. or m.down>.01:return false
	return true

static func idle(u,m)->bool:
	return available(u,m) and m.aid_call<0

static func status(u)->String:
	if u.order!="随队待命":return u.order
	var covered=true
	for m in u.people:
		if m.lost or m.wounded>0.:continue
		if not m.aid_post.is_finite() or m.avoiding() or m.at.distance_squared_to(m.aid_post)>.36:return "转移隐蔽"
		if m.seat<0:
			if m.motion.y<.5:return "就地隐蔽"
			covered=false
		elif not m.settled:return "转移隐蔽"
	return "隐蔽待命" if covered else "卧倒待命"

# Check both shoulders at crouching height, relative to the local terrain.
# A hedge, the wrong face of a wall or a distant obstruction is not a post.
static func protects(s,i:int,p:Vector2,source:Vector2,margin=.0)->bool:
	if not s.behavior.screens(i,p,source):return false
	if s.behavior.pits.has(i):return s.site.ground(p)-(s.elevation(p) if s.land.has("rolling") else .0)<-.55
	var side=p.direction_to(source).orthogonal()*(.28+margin)
	for q in [p,p-side,p+side]:
		if not Evac.screened(s,q,source,.61 if s.land.has("rolling") else .61+s.site.ground(q)):return false
	return true

static func available_site(s,u,m,p:Vector2)->bool:
	if not s.valid(p) or not s.walls.room_for_feet(p,m.collision_radius()) or Evac.blast_zone(s,p):return false
	for other in u.people:
		if other==m or other.lost:continue
		if other.aid_post.distance_squared_to(p)<1.96:return false
		# A partner walking past a reserved position must not evict its owner.
		if m.aid_post!=p and other.at.distance_squared_to(p)<1.15:return false
	for j in s.relief.jobs:
		if j.destination.distance_squared_to(p)<4. or j.center.distance_squared_to(p)<2.25:return false
	return true

# The navigation grid is coarser than low walls. Verify each actual leg
# and keep the turns for the individual walker, including the last metre.
static func route(s,at:Vector2,p:Vector2)->PackedVector2Array:
	if s.walls.clear_leg(s,at,p):return PackedVector2Array([p])
	var path=s.grid.get_point_path(s.cell(at),s.cell(p))
	var legs=PackedVector2Array()
	var k=0
	while k<path.size():
		var j=path.size()-1
		while j>=k:
			var end=p if j==path.size()-1 else path[j]
			if s.walls.clear_leg(s,at,end):
				legs.append(end)
				at=end
				break
			j-=1
		if j<k:
			# A narrow obstacle may lie between two clear grid centres.
			# Follow its actual end instead of rejecting the whole rear area.
			var next=p if k==path.size()-1 else path[k]
			var bend=null
			for wall in s.walls.nearby.get(Vector2i((at/s.walls.CELL).floor()),[]):
				var axis=wall.normal*signf((next-wall.at).dot(wall.normal))
				if axis.is_zero_approx() or (at-wall.at).dot(axis)>=0.:continue
				for side in [-1.,1.]:
					var option=s.walls.around(s,wall,axis,side,at,next,Vector2.INF)
					if option and (not bend or option.length<bend.length) and s.walls.clear_leg(s,option.last,next):
						bend=option
			if not bend:return PackedVector2Array()
			legs.append(bend.first)
			legs.append(bend.last)
			at=next
			legs.append(next)
			j=k
		k=j+1
	return legs

static func search(s,u,m,rear:Rear,focus:Vector2)->bool:
	var b=s.behavior
	var origin=rear.center
	var start=Vector2i(((origin-Vector2.ONE*SEARCH)/b.BIN).floor())
	var end=Vector2i(((origin+Vector2.ONE*SEARCH)/b.BIN).floor())
	var offers=[]
	for x in range(start.x,end.x+1):
		for y in range(start.y,end.y+1):
			for i in b.bins.get(Vector2i(x,y),[]):
				if b.taken.has(i) or b.corner.reserved.has(i) or (m.blocked_slot==i and m.retry_slot>s.tick):continue
				var p=b.spots[i]
				if p.distance_squared_to(origin)>(SEARCH+1.)**2 or not b.screens(i,p,focus):continue
				var window=b.windows.get(i)
				if window:
					var face=window.front
					var fit=face.fit(window,(m.at-face.center).dot(face.along),m.collision_radius(),focus)
					if not fit.is_finite():continue
					p=face.center+face.along*fit.x
				if (origin-p).dot(rear.axis)>12. or not rear.clear_of_line(p,GAP) or not available_site(s,u,m,p):continue
				var cost=p.distance_to(origin)+.76*p.distance_to(m.at)
				if not s.sight.clear(m.at,p):cost+=4.
				for other in rear.reports:
					if not b.screens(i,p,other):cost+=7.
				offers.append([cost,i,p])
	offers.sort_custom(func(a,b0):return a[0]<b0[0])
	for offer in offers:
		var i=offer[1]
		var p=offer[2]
		if not protects(s,i,p,focus,b.Front.ARRIVAL):continue
		var legs=route(s,m.at,p)
		if legs.is_empty():continue
		b.occupy(m,i,p)
		m.best_gap=INF
		m.stalled=s.tick+23
		m.shelter_focus=focus
		m.shelter_until=s.tick+14
		m.aid_post=p
		m.detour=legs if legs.size()>1 else PackedVector2Array()
		return true
	return false

# When there is no reachable solid shelter, stay low in the rear.
# Keep the two men apart and never promote this fallback to hard cover.
static func fallback(s,u,m,rear:Rear,focus:Vector2)->Vector2:
	var best=INF
	var goal=m.at
	var near=rear.center.distance_squared_to(m.at)<11.*11. and rear.clear_of_line(m.at,GAP)
	if near and available_site(s,u,m,m.at) and m.notice_until<=s.tick:
		# Don't leave a safe patch to chase small changes in squad centres.
		best=2. if s.sight.clear(m.at,focus) else -7.
	var right=rear.axis.orthogonal()
	for depth in [3.,7.,12.]:
		for offset in [-1.5,1.5,-6.,6.,-10.,10.]:
			var p=rear.center+right*offset-rear.axis*depth
			if not rear.clear_of_line(p,GAP) or not available_site(s,u,m,p):continue
			var cost=p.distance_to(rear.center)+.62*p.distance_to(m.at)
			if not s.sight.clear(p,focus):cost-=6.
			if cost>=best:continue
			var legs=route(s,m.at,p)
			if legs.is_empty():continue
			best=cost
			goal=p
			m.detour=legs if legs.size()>1 else PackedVector2Array()
	return goal

static func reserve(s,u,m,rear:Rear):
	var p=m.aid_post
	var focus=rear.direction(s,m)
	var held=m.seat>=0 and p.is_finite() and s.behavior.spots[m.seat]==p
	var safe=p.is_finite() and rear.clear_of_line(p,GAP-1.) and p.distance_squared_to(rear.center)<KEEP*KEEP and available_site(s,u,m,p)
	if safe and (rear.center-p).dot(rear.axis)>13.:safe=false
	if held and safe and protects(s,m.seat,m.at if m.settled else p,focus):
		m.shelter_focus=focus
		m.shelter_until=s.tick+14
		return
	if held and m.settled and safe:
		# A shoulder can remain exposed after crowd corrections. Don't
		# reselect the very same marginal spot every survey.
		m.blocked_slot=m.seat
		m.retry_slot=s.tick+40
	var resting=safe and not held and m.seat<0 and m.notice_until<=s.tick
	if resting and m.recheck>s.tick:return
	if m.seat>=0:s.behavior.release(m)
	if not resting:
		m.best_gap=INF
		m.stalled=s.tick+23
	if search(s,u,m,rear,focus):return
	if not resting:
		m.detour.clear()
		m.aid_post=fallback(s,u,m,rear,focus)
	m.recheck=s.tick+20

static func step(s,m)->Vector2:
	var p=m.aid_post
	if not p.is_finite():return m.at
	var gap=m.at.distance_squared_to(p)
	if gap<m.arrival_sq(.07):
		m.settled=m.seat>=0
		m.detour.clear()
		m.best_gap=INF
		return m.at
	m.settled=false
	# Measure the remaining walk, not straight-line progress through a wall.
	var remaining=m.at.distance_to(m.detour[0]) if not m.detour.is_empty() else sqrt(gap)
	for k in range(1,m.detour.size()):remaining+=m.detour[k-1].distance_to(m.detour[k])
	if remaining<m.best_gap-.05:
		m.best_gap=remaining
		m.stalled=s.tick+20
	elif s.tick>=m.stalled:
		m.detour.clear()
		m.blocked_slot=m.seat
		m.retry_slot=s.tick+40
		s.behavior.release(m)
		return m.at
	return p

# Use evidence available to this helper, not the opposing roster. When
# two helpers can reach the same casualty, prefer the screened approach.
# Urgent calls still win and a sole responder is never disqualified.
static func approach_cost(s,m,place:Vector2,urgent:bool)->float:
	var source=m.mind.bearing(m,s.tick)
	var cost=m.mind.hazard*3.+(1.-m.energy)*2.
	if m.pressure.pinned:cost+=8.
	if Evac.blast_zone(s,place):cost+=10.
	if source.is_finite() and not urgent:
		for f in [.33,.67]:
			var p=m.at.lerp(place,f)
			if Evac.protection(s,p,source,.88)==Evac.FREE:cost+=3.
	return cost

# Wounded soldiers can call out at short range. Farther away, the
# casualty must be visible or a nearby conscious witness has to call.
# Keep an accepted call on the way round an obstruction.
static func knows_patient(s,m,patient,unit)->bool:
	if m.aid_call==patient.identity:return true
	var d=m.at.distance_squared_to(patient.at)
	if d<=20.*20.:return true
	if d<=40.*40. and s.Mind.can_look(s,m,m.at,patient.at) and s.sight.clear(m.at,patient.at):return true
	if d>60.*60.:return false
	for peer in unit.people:
		if not s.Coordination.standing(peer) or peer.pressure.pinned:continue
		if peer.at.distance_squared_to(patient.at)>12.*12. or not s.sight.clear(peer.at,patient.at):continue
		if peer.at.distance_squared_to(m.at)<=s.Mind.EARSHOT*s.Mind.EARSHOT:return true
	return false

# Allocate the approach per person. The regular relief system takes over
# at the actual pickup radius, including two-person stretcher jobs.
static func dispatch(s,u):
	var calls=[]
	for v in s.groups[u.team]:
		if v.aboard or v.hurt==0:continue
		for patient in v.people:
			if patient.lost or patient.wounded<=0. or (patient.job and not s.relief.local_job(patient)):continue
			for m in u.people:
				if not available(u,m) or m.avoiding() or m.yielding:continue
				if not knows_patient(s,m,patient,v):continue
				var cost=m.at.distance_to(patient.at)+patient.wounded*.62+approach_cost(s,m,patient.at,patient.wounded<=6.)
				if not s.sight.clear(m.at,patient.at):cost+=5.
				if m.aid_call==patient.identity:cost-=11.
				calls.append([cost,m,patient])
	calls.sort_custom(func(a,b):return a[0]<b[0])
	var assigned={}
	var patients={}
	u.link.patient=-1
	for call in calls:
		var m=call[1]
		var patient=call[2]
		if assigned.has(m.identity) or patients.has(patient.identity):continue
		if m.aid_call!=patient.identity or m.aid_post.distance_squared_to(patient.at)>2.25:
			var end=s.nearest(patient.at)
			var legs=route(s,m.at,end)
			if legs.is_empty():
				# The casualty can lie against a wall or in a blocked cell.
				# Approach a reachable neighbour with a clear view of them.
				for offset in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
					end=patient.at+offset*1.4
					if not s.valid(end) or not s.sight.clear(end,patient.at):continue
					legs=route(s,m.at,end)
					if not legs.is_empty():break
			if legs.is_empty():continue
			s.behavior.release(m)
			m.detour=legs if legs.size()>1 else PackedVector2Array()
			m.aid_call=patient.identity
			m.aid_post=end
			m.best_gap=INF
			m.stalled=s.tick+23
		assigned[m.identity]=true
		patients[patient.identity]=true
		if u.link.patient<0:u.link.patient=patient.identity
	for m in u.people:
		if m.aid_call>=0 and not assigned.has(m.identity) and not m.avoiding():s.behavior.release(m)
	u.care=u.medwork>0 or not assigned.is_empty()

static func plan(s,u):
	u.decision=s.tick+5
	if u.retreat>0. or u.kind!=Roster.AID or u.waiting or u.aboard or not u.auto:return
	dispatch(s,u)
	var rear:Rear
	var arrived=true
	for m in u.people:
		if not idle(u,m):continue
		if m.avoiding() or m.yielding:
			arrived=false
			continue
		rear=Rear.new()
		rear.survey(s,u,m)
		reserve(s,u,m,rear)
		if m.at.distance_squared_to(m.aid_post)>.36 or (m.seat>=0 and not m.settled) or not rear.clear_of_line(m.aid_post,GAP-1.):arrived=false
	if u.medwork==0:
		# Keep the camera and the next stretcher's reference point with
		# the real crew. No shared route can pull the idle partner away.
		u.path.clear()
		u.pos=s.nearest(u.visible_center(1.))
		u.dest=u.pos
		if u.care:u.order="赶往救护"
		elif arrived:u.order="随队待命"
		else:u.order="返回队后" if u.link.aid_gap<6. else "转移隐蔽"
