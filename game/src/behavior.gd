extends RefCounted
const Reflex=preload("res://src/near_miss.gd")
## Small, local decisions. Shared scene slots are indexed once and occupied by
## individual actors. No simulation object retains a reference to its owner.
const BIN=8.
const Front=preload("res://src/cover_front.gd")
var windows={}
var pits={}

func low_cover(id:int)->bool:
	return bounds.has(id) or pits.has(id)

class Offer:
	var crossing=false
	var screened_from=Vector2.INF
	var point=Vector2.INF
	var route=PackedVector2Array()
	var slot=-1

const Corner=preload("res://src/cover_corner.gd")
var corner=Corner.new()
var bins={}
var destroyed={}
var spots=PackedVector2Array()
var normals=PackedVector2Array()
var source=PackedStringArray()
var taken={}
var garrison=PackedInt32Array()
# All kinds of shelter have a finite footprint. Keep low props in
# bounds separately so a building never triggers a low-wall animation.
var footprint={}
var bounds={}
var count_claimed=0
var count_arrived=0
var count_waits=0
var count_ducks=0
var count_reforms=0
func add(s,p:Vector2,label:String,unique,normal=Vector2.ZERO,boundary=Rect2(),building=false,window=null):
	if not s.valid(p) or not s.walls.room_for_feet(p):return
	var key=Vector2i((p/1.36).round())
	if window!=null:
		windows[spots.size()]=window
		window.front.slots.append(spots.size())
	elif unique.has(key):return
	unique[key]=true
	var b=Vector2i((p/BIN).floor())
	if not bins.has(b):bins[b]=[]
	bins[b].append(spots.size())
	if boundary.has_area():
		var box=AABB(Vector3(boundary.position.x,-1.,boundary.position.y),Vector3(boundary.size.x,2.,boundary.size.y))
		footprint[spots.size()]=s.sight.turned.get(boundary,box) if building else box
		if not building:bounds[spots.size()]=box
	spots.append(p)
	normals.append(normal)
	source.append(label)

# Register the usable span on each side. The AI projects a soldier's
# approach onto it only when a reservation is requested.
func add_front(s,p:Vector2,normal:Vector2,label:String,boundary:Rect2,unique,initial=false,building=false):
	var yaw=s.sight.angle(boundary) if building else .0
	var local=normal.rotated(-yaw).round()
	var axis=Vector2(absf(local.y),absf(local.x))
	var tangent=axis.rotated(yaw)
	var length=boundary.size.dot(axis)
	var depth=(p-boundary.get_center()).dot(normal)-boundary.size.dot(local.abs())*.5
	var face=Front.new(p,tangent,length,normal,depth)
	var n=ceili(length/Front.WINDOW)
	var posts={}
	if initial:
		# Three defenders are ordered to this work at the opening. The
		# order does not cap subsequent claims or define their positions.
		for i in 3:
			var offset=(i-1)*length/3.
			posts[floori((offset+face.half)*n/length)]=offset
	for j in n:
		var lo=length*j/n-face.half
		var hi=length*(j+1)/n-face.half
		var center=p+tangent*posts.get(j,(lo+hi)*.5)
		var id=spots.size()
		add(s,center,label,unique,normal,boundary,building,Front.Interval.new(face,lo,hi,center))
		if posts.has(j):
			assert(spots.size()==id+1,"Invalid starting post at "+str(center))
			garrison.append(id)

func index_scene(s):
	var unique={}
	s.Works.seats(s,self,unique)
	for r:Rect2 in s.blockers:corner.add_edges(s,self,r,unique)
	preload("res://src/roadside.gd").seats(s,self,unique)
	for r:Rect2 in s.blockers:
		var mid=r.get_center()
		var yaw=s.sight.angle(r)
		for sign0 in [-1,1]:
			for axis in [Vector2.RIGHT,Vector2.DOWN]:
				var normal=(axis*sign0).rotated(yaw)
				var p=mid+normal*(r.size.dot(axis)*.5+1.89)
				add_front(s,p,normal,"建筑旁",r,unique,false,true)
	for piece in s.land.shelter:
		var center=Vector2(piece[0],piece[1])
		var length=maxf(piece[2],piece[3])
		var hedge=minf(piece[2],piece[3])>1.
		var dir=Vector2.RIGHT if piece[2]>piece[3] else Vector2.DOWN
		var boundary=Rect2(center-Vector2(piece[2],piece[3])*.5,Vector2(piece[2],piece[3]))
		for side in [-1,1]:
			var normal=dir.orthogonal()*side
			add_front(s,center+normal*(1.9 if hedge else 1.24),normal,"树篱边" if hedge else "矮墙旁",boundary,unique)
		# A long wall parallel to the view offers no protection along
		# its flank. Its actual end may still screen one person.
		for side in [-1.,1.]:
			var p=center+dir*side*(length*.5+1.09)
			add_front(s,p,dir*side,"树篱边" if hedge else "矮墙旁",boundary,unique)
	for t in s.land.trees:
		var p=Vector2(t[0],t[1])
		for k in 8:
			var normal=Vector2.from_angle(k*PI*.25)
			add(s,p+normal*1.12,"树旁",unique,normal,Rect2(p-Vector2.ONE*.4,Vector2.ONE*.8))

	if s.land.has("extra_cover"):s.land.extra_cover.call(s,self)
	corner.index_slots(self)

# Project from the position being considered, not the actor's old
# location. A side wall, a parallel wall and a point past its end fail
# even when the map cell is marked as being close to scenery.
const FRONT=.46
func screens(i:int,p:Vector2,focus:Vector2)->bool:
	if destroyed.has(i):return false
	if i<0 or not focus.is_finite():return false
	if pits.has(i):
		var row=pits[i]
		var c=Vector2(row.x,row.y)
		# A second occupant of the same basin is on this side of its lip.
		return p.distance_squared_to(c)<.31*row.z*row.z and focus.distance_squared_to(c)>row.z*row.z
	if normals[i].dot(p.direction_to(focus))>-FRONT:return false
	if not footprint.has(i):return false
	var box=footprint[i]
	var eye=Vector3(p.x,0.,p.y)
	if corner.exits.has(i):
		# Both shoulders must disappear in the tucked pose, including
		# on rotated walls seen from an oblique direction.
		var side=spots[i].direction_to(corner.exits[i])*.57
		for sign0 in [-1.,1.]:
			var shoulder=eye+Vector3(side.x,.0,side.y)*sign0
			if box.intersects_segment(shoulder,Vector3(focus.x,.0,focus.y))==null:return false
	return not box.has_point(eye) and box.intersects_segment(eye,Vector3(focus.x,0.,focus.y))!=null

# Only use observed game positions. A recent nearby event also supplies
# a direction when a character has lost sight during the transition.
static func cover_focus(s,u,m)->Vector2:
	if s.tick<m.notice_until:return m.notice_origin
	var target=m.aim_at if m.aim_at.is_finite() else m.rival_pos
	if s.Default.hold_sector(s,u,m,target):return s.Default.watch_front(s,u,m)
	if m.aim_at.is_finite():return m.aim_at
	if m.rival_pos.is_finite():return m.rival_pos
	var remembered=m.mind.bearing(m,s.tick)
	if remembered.is_finite():return remembered
	if s.tick<m.shelter_until:return m.shelter_focus
	# A cover reservation can be requested before the next perception
	# update. Honour a nearby alarm without granting a target to the rifle.
	var warning=s.Mind.call_bearing(s,u,m)
	if warning.is_finite():return warning
	# A delivered order may give a sector to watch, never a remote coordinate.
	if m.decision.heard<=s.tick and m.decision.order in [s.Orders.CONTACT,s.Orders.COVER] and m.decision.squad==u.id and u.alert>s.tick:
		return m.at+Vector2.from_angle(u.facing+m.decision.sector)*35.
	return Vector2.INF

func faces(m,focus:Vector2)->bool:
	if m.seat<0:return false
	var p=spots[m.seat] if not m.settled or corner.exits.has(m.seat) else m.at
	return screens(m.seat,p,focus)

func occupy(m,id:int,p:Vector2,going_prone:bool=false):
	m.seat=id
	if windows.has(id):
		var face=windows[id].front
		m.cover_radius=m.collision_radius(going_prone)
		face.hold(id,p,m.cover_radius)
		spots[id]=p
	taken[id]=true
	corner.reserve(id,1)

# Reserve elbow room before dropping prone. A tight bay still lets its
# occupant duck, without pushing either neighbour off a firing position.
func fit_posture(s,m,ground:bool)->bool:
	var radius=m.collision_radius(ground)
	if radius==m.cover_radius:return true
	var window=windows[m.seat]
	var face=window.front
	if radius>m.cover_radius:
		var span=face.span(window,radius,m.shelter_focus,m.seat)
		var current=face.occupied[m.seat].x
		if current<span.x or current>span.y or not s.walls.room_for_feet(spots[m.seat],radius):return false
	face.hold(m.seat,spots[m.seat],radius)
	m.cover_radius=radius
	return true

func release(m):
	# Reacquiring this spot later must not revive an earlier handover.
	if m.seat>=0 and m.mind.exchange.goal==spots[m.seat]:
		m.mind.exchange.goal=Vector2.INF
	m.turn.leave()
	if m.aid_post.is_finite():
		m.aid_post=Vector2.INF
		m.detour.clear()
	m.aid_call=-1
	m.parapet.leave()
	m.movement.leave()
	m.exposed_since=-1
	Corner.clear(m)
	m.barrier=0
	m.rest_until=0
	m.expose_at=0
	m.hide_until=-1
	if m.seat>=0:
		corner.reserve(m.seat,-1)
		taken.erase(m.seat)
		if windows.has(m.seat):
			var window=windows[m.seat]
			window.front.occupied.erase(m.seat)
			spots[m.seat]=window.anchor
		m.cover_radius=.0
		m.seat=-1
	m.settled=false
	m.best_gap=INF

const Stride=preload("res://src/stride_action.gd")
func reset_unit(u,t,keep_reaction=false):
	u.relay.reset(u,t,4)
	u.shift_after=t+11
	u.beat_after=t+14
	for i in u.people.size():
		var m=u.people[i]
		# Replanning the route for the same order must not snap a
		# prone member upright or give away a reserved shelter.
		if not u.mission:m.movement.watch_at=Vector2.INF
		if not keep_reaction:
			m.movement.sprint_until=-1
			m.movement.alerted=-100
			m.movement.bound_after=-1
			m.movement.gait=m.movement.WALK
			m.turn.cleared=-1
			m.movement.last_walk=-100
			m.movement.passing_tick=-100
			m.movement.slide_tick=-100
			m.movement.failed_until=-1
			m.movement.prior_until=-1
			m.movement.left_at=-100
		if keep_reaction and m.avoiding():continue
		if keep_reaction and m.turn.post>=0 and u.mission and not u.mission.defending and not u.mission.direct:continue
		# A squad reroute changes the next leg. Finish a short screened
		# crossing already in progress, keeping its original deadline.
		# An actual new order clears the element before resetting the men.
		if keep_reaction and m.seat<0 and m.spread_at<=t and t<m.spread_until and u.element.active and u.element.movers.has(m.identity):
			if u.mission and not u.mission.direct and not u.mission.defending and not u.mission.catch_up and not u.link.breach and m.at.distance_squared_to(m.spread_goal)<9.**2:continue
		if keep_reaction and m.seat>=0 and (u.contact or u.alert>t) and u.mission and not u.mission.direct and not u.mission.defending and not u.mission.catch_up:
			# Same objective, different squad route. Keep a short final
			# approach that is still making progress, not just the sentry.
			if m.settled or (t<m.stalled and t<m.seat_until and m.best_gap<36.):continue
		release(m)
		if not keep_reaction:m.shoulder_until=-1
		if not keep_reaction:Reflex.cancel(self,m)
		m.spread_until=-1
		m.field_offset=Vector2.INF
		m.cover_for=-1
		m.cover_mark=-1
		m.space_after=-1
		Stride.reset(m,t)
		m.hesitate=0
		m.farewell_until=-1
		m.seek_after=-1
		m.recheck=t+(i*7+u.id)%8
		# Route corrections on the same mission do not reissue the order.
		m.start_at=t if u.kind==0 and u.auto else t+(i*3+u.id)%5
		m.check_until=-1
		m.step_around_until=-1
		m.detour.clear()
	u.gather=0
	u.drift=0.

func shock(s,u,center:Vector2,amount:float):
	u.alert=maxi(u.alert,s.tick+38)
	for m in u.people:
		if m.lost or m.wounded>0. or m.job!=0:continue
		var d=m.at.distance_squared_to(center)
		if d>52.:continue
		m.strain=minf(1.,m.strain+amount*maxf(.23,1.-d*.018)/m.nerve)
		# Hearing a nearby casualty can tuck the shoulders without
		# cancelling a committed run into shelter for the whole file.
		if m.strain>.58 and m.spread_until>s.tick and m.spread_at<=s.tick and not m.pressure.pinned and d>3.24 and s.tick>m.hit_tick+3:
			m.flinch=maxf(m.flinch,.38)
			continue
		if m.strain>.58 and m.breath<=s.tick and u.entrench<=0 and not u.waiting and u.retreat<=0 and (u.auto or u.path.is_empty()):
			m.hesitate=s.tick+4+int((1.38-m.nerve)*9.)
			m.breath=s.tick+28+int(m.stamina*9.)
			m.recheck=m.hesitate
			count_ducks+=1

func pace(s,u):
	# A brief catch-up window with a hard expiry. A stranded member can never
	# freeze a whole group or prevent a player move.
	if u.waiting or u.retreat>0 or u.order=="撤回" or not u.auto or u.path.is_empty():
		u.gather=0
		return 1.
	if s.tick%4==u.id%4:
		var behind=0
		var healthy=0
		var speed=0.
		for m in u.people:
			if m.lost or m.wounded>0. or m.job!=0:continue
			healthy+=1
			if m.at.distance_squared_to(u.pos)>58. and (u.pos-m.at).dot(s.Assault.direction(u))>5.:behind+=1
			speed+=m.energy
		u.drift=float(behind)/maxi(1,healthy)
		u.vigor=speed/maxi(1,healthy)
		if behind>=2 and u.drift>=.29 and s.tick>=u.next_wait:
			u.gather=s.tick+13
			u.next_wait=s.tick+72
			count_waits+=1
		if behind==0 and u.gather>s.tick:
			u.gather=0
			count_reforms+=1
	if u.gather>s.tick:return .09
	return (1.-.33*u.drift)*(.78+.22*u.vigor)

# Slow the autonomous squad center before two approaching groups overlap.
# A stalled group retains its objective. Re-evaluate the moving gap, and
# release on loss of contact or a new command. Jobs are not movement orders.
func allow_space(s,u):
	if u.mission and not s.groups[u.team].is_empty():
		u.contact_hold=u.link.hold
		u.line_dir=u.pos.direction_to(u.link.other) if u.link.blocked and u.link.other.is_finite() else Vector2.ZERO
		return u.link.hold
	if not u.auto or u.kind==2 or u.waiting or u.medwork or u.retreat>0. or u.path.is_empty() or u.order in ["撤回","重整"] or (not u.contact and u.alert<=s.tick):
		u.contact_hold=false
		u.check_space=0
		return false
	if s.tick<u.check_space:return u.contact_hold
	u.check_space=s.tick+4
	var forward=(u.path[0]-u.pos).normalized()
	var limit=s.Coordination.RELEASE if u.contact_hold else s.Coordination.HOLD
	var nearest=limit*limit
	var axis=Vector2.ZERO
	for other in s.units:
		if other.team==u.team or other.aboard or other.alive<=0 or other.kind==2:continue
		var rel=other.pos-u.pos
		var d=rel.length_squared()
		if d>=nearest or d<.01 or rel.dot(forward)<.19*sqrt(d):continue
		if not s.sight.clear(u.pos,other.pos):continue
		nearest=d
		axis=rel.normalized()
	u.line_dir=axis
	u.contact_hold=not axis.is_zero_approx()
	return u.contact_hold

enum { NORMAL, OVERWATCH, REJOIN, MARCH, COVER_BOUND, FOLLOW, ANGLE, REFUGE, DODGE, APPROACH, RELIEF }
const CoverPath=preload("res://src/cover_path.gd")
const REFUGE_REACH=22.
const MARCH_REACH=13.
const COVER_REACH=17.
const KEEP_COVER=19.
const CROSSING_REACH=28.

# Let a small element reserve the next screen across an open gap.
# Count the runners until their feet arrive, even after a handoff.
static func can_cross(s,u,m,focus:Vector2,from_cover=false)->bool:
	if u.link.breach or u.mission.catch_up or not focus.is_finite():return false
	if m.seat>=0:
		if not from_cover or not m.movement.opening(s,u,m,focus):return false
		# Send one volunteer at a time across the larger gap. The others
		# retain their original cover until this runner has arrived.
		for peer in u.people:
			if peer!=m and peer.movement.long_dash and peer.seat>=0 and not peer.settled:return false
	# One scout reaching the stop line does not put the rear men
	# at his range. They may close up to him, but never pass him.
	var stop=s.Coordination.HOLD**2
	if m.at.distance_squared_to(focus)<=stop or m.at.distance_squared_to(m.rival_pos)<=stop:return false
	if u.link.gap<=s.Coordination.HOLD:
		if not u.link.other.is_finite() or m.at.distance_squared_to(u.link.other)<=stop:return false
	if m.decision.gun or m.pressure.value>=s.Suppression.ALERT or not m.decision.willing(s,m,true):return false
	# A covering element with a single live weapon can only release
	# one rifleman. Overlapping fire permits a pair or a third runner.
	var available=mini(3,u.alive/2)
	if u.link.hold:available=mini(available,maxi(1,u.link.guns-1))
	for other in u.people:
		if other.movement.long_dash and other.seat>=0 and not other.settled:available-=1
	return available>0

# A soldier can get to the next wall before the squad centre does. A
# wider release radius keeps the assigned place during the last steps.
static func reach_limit(s,u,m=null)->float:
	if m and m.movement.long_dash and s.Default.attacking(u):
		if u.mission.approach and u.mission.approach.claimed(m):return (u.mission.approach.FRONT+1.)**2
		return (CROSSING_REACH+1.)**2
	if u.spread.deployed(s,u):return KEEP_COVER*KEEP_COVER
	return 15.*15. if s.Default.attacking(u) else 91.

# Check offers without releasing a seat or claiming one during selection.
func preview(s,u,m,q:Vector2,arrival=false,spreading=false,intent=NORMAL)->Vector2:
	var offer=Offer.new()
	find_cover(s,u,m,q,arrival,Vector2.INF,spreading,intent,offer)
	return offer.point

func find_cover(s,u,m,q:Vector2,arrival=false,from_point=Vector2.INF,spreading=false,intent=NORMAL,offer=null,emergency=null):
	var inbound=intent==APPROACH
	var refuge=intent==REFUGE or inbound
	var changing=refuge and m.settled and m.seat>=0
	var relief=intent==REJOIN
	var joining=intent==FOLLOW
	var marching=intent==MARCH
	var deployed=u.spread.deployed(s,u)
	var local=s.Default.local_watch(s,u) and not from_point.is_finite()
	var reach=COVER_REACH if deployed else sqrt(85.)
	if refuge:reach=REFUGE_REACH
	if local:reach=s.Default.EXPOSED_REACH if deployed and not m.settled else s.Default.LOCAL_REACH
	if changing:reach=9.
	if marching or joining:reach=MARCH_REACH
	if from_point.is_finite():reach=8. if deployed and not m.pressure.pinned else 5.
	var dash_risk=.0
	if emergency!=null:
		# At most a few extra strides, even if the whole squad is firing.
		reach=minf(m.at.distance_to(emergency.point)+3.,11.)
		dash_risk=m.movement.risk(s.tick,m.at,emergency.point)
	if intent==ANGLE:reach=8.
	if intent==RELIEF:reach=clampf(m.mind.exchange.limit+2.,10.,COVER_REACH)
	if intent==OVERWATCH:reach=minf(reach,9. if u.aiming>=2 else 4.5)
	var radius=COVER_REACH if deployed else (MARCH_REACH if marching or joining else sqrt(89.))
	if refuge:radius=KEEP_COVER-.5
	var best=INF
	var focus=from_point if from_point.is_finite() else cover_focus(s,u,m)
	if inbound and not focus.is_finite():focus=u.mission.center
	if refuge and not focus.is_finite():return -1
	# Before contact use the route ahead, never a hidden opponent. This
	# direction only tests geometry, it does not create a contact report.
	if marching and not focus.is_finite():focus=u.pos+s.Assault.direction(u)*35. if s.Assault.wing(u) or u.mission.plan_state.active else u.dest
	if joining and not focus.is_finite():focus=q+m.at.direction_to(q)*22.
	# A squad can begin a bound with no personal contact yet. Rejoining
	# walkers can be moving across the formation, towards their own leg.
	var bound_order=arrival and u.auto and u.mission and not u.mission.direct and not u.mission.defending
	if not focus.is_finite() and (bound_order or s.Default.attacking(u)) and intent in [NORMAL,OVERWATCH,REJOIN]:
		var axis=m.at.direction_to(q) if relief else s.Assault.direction(u)
		if axis==Vector2.ZERO:axis=m.at.direction_to(u.mission.center)
		if axis!=Vector2.ZERO:focus=m.at+axis*35.
	# A protected fire-and-movement bid requires a known sector.
	if not focus.is_finite() and intent==COVER_BOUND:return -1
	var advance=(joining or marching or arrival or intent==RELIEF) and not relief and not from_point.is_finite() and s.Default.attacking(u) and not u.mission.catch_up
	var checks=0
	var direction=m.at.direction_to(focus) if focus.is_finite() else Vector2.from_angle(m.heading)
	var organized=u.kind==0 and u.auto
	var disperse=organized and (not from_point.is_finite() or intent==DODGE)
	var second=m.movement.crossfire(s,u,m,focus) if organized and (spreading or u.contact) else Vector2.INF
	var forward=m.at.direction_to(q) if relief or joining else s.Assault.direction(u)
	# Assess a handoff relative to where this step ends.
	var anchor=u.relay.destination if arrival and u.relay.active and u.relay.started else u.pos
	if joining:anchor=m.at.move_toward(q,7.)
	if local:
		anchor=m.at
		radius=reach
	if intent==ANGLE:anchor=m.at
	if intent==RELIEF:
		# A straggler may close the gap from outside the normal radius.
		# Do not let the step increase that separation.
		radius=maxf(radius,minf(KEEP_COVER,m.at.distance_to(u.pos)))
	var limited=u.mission and u.mission.restrict_position(u,m) and not joining and intent!=ANGLE
	var separate=organized and not limited and not from_point.is_finite() and not (u.mission and (u.mission.defending or u.mission.direct))
	var bound=(deployed or inbound) and s.Default.attacking(u) and not from_point.is_finite()
	var objective=m.at.direction_to(u.mission.center) if bound else Vector2.ZERO
	# The halt applies to the squad centre. A man ahead of it can
	# still reach a short, screened leg on his own side of the lane.
	var rescue=from_point.is_finite() and deployed and s.Default.attacking(u)
	var personal=(rescue or (bound and (spreading or refuge))) and m.seat<0 and not u.mission.catch_up and not u.link.breach
	var ordinary=radius
	if personal:radius=REFUGE_REACH if not rescue else CROSSING_REACH
	var stranded=refuge and bound and not changing and m.motion.y>=.46 and s.Default.exposed(s,u,m)
	# Initial scatter can reach the first hedge while the marker holds.
	# A closer move requires an actual covering element in the relay.
	var supported=bound and intent==COVER_BOUND
	# A stranded rifleman can close to the normal covered stop line
	# only behind an actual supporting shot. Entry remains a squad decision.
	var backed=refuge and bound and m.movement.backed(s,u,m,focus)
	# A crowded emergency slot is for the initial reaction. In a lull
	# with a covering shot, check beyond the immediate parapet.
	var widen=changing and backed and m.parapet.temporary and m.parapet.neighbour>=0 and s.tick-m.parapet.close_since>=30 and m.pressure.value<s.Suppression.ALERT
	if widen:reach=COVER_REACH
	var forward_pair=inbound and u.mission.approach.vanguard(s,u,m)
	# An uncovered advance has its own, smaller limit on long runs.
	# A normal handover still requires a local covering shot.
	var crossing=inbound or ((supported or backed) and can_cross(s,u,m,focus,supported) and (backed or m.movement.backed(s,u,m,focus)))
	if crossing:
		reach=u.mission.approach.OPEN_RUN if forward_pair else CROSSING_REACH
		radius=u.mission.approach.FRONT if inbound else CROSSING_REACH
	var extent=Vector2.ONE*(reach+Front.WINDOW)
	var first=Vector2i(((m.at-extent)/BIN).floor())
	var last=Vector2i(((m.at+extent)/BIN).floor())
	var buffer=s.Coordination.SCREENED_BOUND if supported else s.Coordination.BUFFER
	if backed:buffer=s.Coordination.COVER_BUFFER
	buffer=s.Assault.buffer(u,buffer)
	# The running best already includes bonuses. Use an upper bound on
	# every possible discount for this query before pruning by distance.
	# Otherwise the first bin visited can hide a nearer or safer offer.
	var continuing=advance and (joining or m.settled or u.relay.handoffs>0 or u.mission.plan_state.active)
	var discount=.8
	if advance and s.Assault.applies(s,u):discount+=2.1+1.6
	if continuing:discount+=1.45+1.8
	if joining:discount+=MARCH_REACH*.34
	var selected=-1
	var body_radius=m.collision_radius(m.preference==s.Pose.GROUND)
	for x in range(first.x,last.x+1):
		for y in range(first.y,last.y+1):
			var cell=Vector2i(x,y)
			if not bins.has(cell):continue
			for i in bins[cell]:
				if taken.has(i) or corner.reserved.has(i):continue
				if i==m.turn.cleared and s.tick<m.turn.until and intent in [MARCH,FOLLOW] and not from_point.is_finite():continue
				if i==m.blocked_slot and s.tick<m.retry_slot and not from_point.is_finite():continue
				var p=spots[i]
				if intent==OVERWATCH and m.settled and pits.has(i) and pits.get(m.seat)==pits[i] and s.Default.attacking(u):
					if not m.mind.exchange.opens_lane(s,u,m,p,i,focus):continue
				var window=windows.get(i)
				var packing=.0
				if window!=null:
					var face=window.front
					if (intent==OVERWATCH or changing) and windows.has(m.seat) and windows[m.seat].front==face:continue
					if m.at.distance_squared_to(p)>(minf(reach,best+discount)+Front.WINDOW)**2:continue
					if focus.is_finite() and normals[i].dot(focus-p)>=.0:continue
					var allowed=Vector2(-INF,INF)
					if refuge and limited:allowed=face.within(u.mission.center,u.mission.radius)
					var placement=face.fit(window,(m.at-face.center).dot(face.along),body_radius,focus,Front.INTERVAL if disperse else Front.CLEARANCE,allowed)
					if not placement.is_finite():continue
					# On a long occupied face, try leaving room for a prone
					# neighbour before accepting the last tighter opening.
					if disperse and intent!=DODGE and face.occupied.size()>=2:
						var wide=face.fit(window,placement.x,body_radius,focus,Front.GROUP_INTERVAL,allowed)
						if wide.is_finite():placement=wide
					p=face.center+face.along*placement.x
					packing=placement.y
					if not s.valid(p) or not s.walls.room_for_feet(p,body_radius):continue
				if limited and not u.mission.contains(p):continue
				if local and not s.Default.nearby(m,p):continue
				# Do not send a following rifleman back to the wall his
				# group just left. Incoming rounds override this preference.
				if joining:
					if (p-m.at).dot(forward)<2. or p.distance_to(q)>m.at.distance_to(q)-1.5 or absf((p-m.at).cross(forward))>6.:continue
				var fallback=false
				if bound and not joining:
					var gain_here=(p-m.at).dot(forward)
					var direct=(p-m.at).dot(objective)
					var ahead=personal and direct>1. and absf((p-m.at).cross(objective))<=COVER_REACH
					# A bend in a flank route can make a distant rear post
					# look like a forward move. Keep short refuges available.
					if personal and direct< -3. and p.distance_squared_to(m.at)>36.:continue
					if not s.Assault.corridor(u,p) or (refuge and gain_here< -3.):
						if not (ahead and s.Assault.inside_edge(s,u,m,p)):
							if not stranded or not s.Assault.local_refuge(s,u,m,p):continue
							# A short step back into the squad is allowed only
							# from the open. No backing away along the approach.
							if gain_here< -3. and (m.at.distance_squared_to(p)>36. or p.distance_squared_to(u.pos)>=m.at.distance_squared_to(u.pos)):continue
						fallback=true
					var depth=(p-anchor).dot(forward)
					if depth< -6.8 and (not (refuge or intent==RELIEF) or gain_here<1.) and not (fallback and ahead):continue
					# A long diagonal run can reach a flank. Do not let a
					# single reservation outrun the whole supporting line.
					if depth>(16. if supported or backed else 14.) and not u.link.breach and not crossing and not ahead:continue
					# Let an exposed soldier search farther along his own
					# flank when the nearest section is already occupied.
					var lateral=11. if m.seat<0 and not arrival else 9.
					if refuge:lateral=COVER_REACH
					if not u.link.breach and not ahead and absf((p-m.at).cross(forward))>lateral:continue
				if u.contact_hold and not bound and (p-u.pos).dot(u.line_dir)>3.5:
					# The shooter can already be beyond the squad's halt.
					# Only a real, close screen can justify the last steps.
					if not personal or not rescue or p.distance_squared_to(focus)<buffer**2:continue
				if m.rival_pos.is_finite() and not u.link.breach and p.distance_squared_to(m.rival_pos)<minf(buffer*buffer,m.at.distance_squared_to(m.rival_pos)):
					# Allow a short step behind a nearby wall inside the halt line.
					if not (local and s.Default.local_screen(s,m,i,p)) and not (refuge and s.Default.guard_screen(s,u,m,i,p)):continue
				var d=m.at.distance_squared_to(p)
				if d>reach*reach or p.distance_squared_to(anchor)>radius*radius:continue
				var outside=personal and p.distance_squared_to(anchor)>ordinary**2
				if inbound:
					if d>16. and (p-m.at).dot(objective)<.0:continue
					if p.distance_squared_to(u.pos)>CROSSING_REACH**2 and not (forward_pair or backed):continue
					if not u.mission.approach.clear_trees(m.at,p):continue
				if outside and not crossing and not rescue:
					if d>COVER_REACH**2 or (p-m.at).dot(objective)<.0:continue
					if d>8.**2:
						if u.link.gap<=s.Coordination.HOLD and not backed:continue
						if p.distance_squared_to(focus)<s.Coordination.BUFFER**2:continue
						if u.link.other.is_finite() and p.distance_squared_to(u.link.other)<s.Coordination.BUFFER**2:continue
				if emergency!=null:
					# A continuous shelter can straddle the edge of a squad's
					# approach. Allow its far end without changing the order.
					var same=window!=null and windows.has(emergency.slot) and windows[emergency.slot].front==window.front
					if not same and not s.Assault.corridor(u,p):continue
					if m.movement.risk(s.tick,m.at,p)>maxf(1.,dash_risk):continue
					if s.Default.local_watch(s,u) and not s.Default.nearby(m,p):continue
				var edge=corner.exits.has(i)
				var front=p.direction_to(focus) if focus.is_finite() else direction
				if (organized or from_point.is_finite()) and focus.is_finite() and not screens(i,p,focus):continue
				if edge and (not organized or not corner.usable(s,self,i,front)):continue
				if intent==ANGLE or changing:
					if not focus.is_finite() or d<1. or (u.mission and u.mission.contains(p)!=u.mission.contains(m.at)):continue
					var view=corner.exits[i] if edge else p
					if not edge and not low_cover(i):continue
					if not s.sight.clear(view,focus) or not s.Assault.Command.channel(s,view,focus,i):continue
				if from_point.is_finite():
					# A free slot beside scenery may be on the exposed side.
					# Only short, reachable detours count as a reaction.
					if not s.valid(p):continue
					if not s.valid(m.at.lerp(p,.25)) or not s.valid(m.at.lerp(p,.75)):continue
				var offset=q.distance_squared_to(p)
				var gain=(p-m.at).dot(forward)
				if marching:
					if gain<.85 or gain>m.at.distance_to(u.dest):continue
					if absf((p-m.at).cross(forward))>6.5:continue
				if supported:
					if not focus.is_finite() or p.distance_squared_to(focus)<s.Coordination.SCREENED_BOUND**2:continue
					if gain<2. or (not edge and not low_cover(i)):continue
					if u.mission.command.base and not edge and focus.is_finite():
						if not s.sight.clear(p,focus) or not s.Assault.Command.channel(s,p,focus,i):continue
					if absf((p-m.at).cross(forward))>gain+2.:continue
				if relief and (gain<1.4 or offset>80. or d>132.25):continue
				if arrival and (d<.8 or gain<(.85 if bound and forward!=Vector2.ZERO else .0)):continue
				if arrival and not supported and (offset>196. or d>q.distance_squared_to(m.at)+172.):continue
				# Rank usable positions by the soldier's run, not distance
				# to a formation marker. Break near ties by firing angle,
				# spacing and the direction of the next bound.
				var score=sqrt(d)+packing
				if (bound or marching) and not joining:score+=m.movement.backtrack_cost(s,u,m,p)
				if fallback:score+=REFUGE_REACH*2.
				if bound and gain< -1.5:score+=(-gain-1.5)*.65
				if local and d>s.Default.LOCAL_REACH**2:score+=4.
				if selected>=0 and score>best+discount:continue
				if advance and s.Assault.applies(s,u):
					if pits.has(i):score-=1.7
					elif low_cover(i) or corner.exits.has(i):score-=2.1
					score-=minf(5.,gain)*.32
				if continuing:
					var route=u.mission.plan_state
					if route.turning():
						score+=clampf((p.distance_to(route.via)-m.at.distance_to(route.via))*.6,-5.,6.)
					score+=u.mission.trail.continuation(s,p,forward)
					# Finishing the last protected leg is worth more than another
					# step alongside the objective.
					if u.mission.contains(p):score-=1.8
					elif gain<1.8:score+=.8
				# A blank building wall can shield a man in a sudden contact,
				# but cannot serve as a firing position. A usable corner has
				# a separate protected spot and a checked path to lean out.
				if not edge and not low_cover(i):
					if intent==OVERWATCH:continue
					if refuge and m.relay_role==s.Relay.SUPPORT:continue
					if arrival:score+=reach
				if joining:score+=1.23*absf((p-m.at).cross(forward))-.34*gain
				if supported:
					# Avoid leapfrogging into the same narrow lane. Favour
					# useful depth over the next slot along the current wall.
					score+=.46*absf((p-m.at).cross(forward))+.83*maxf(0.,6.-gain)
					var room=s.spacing.room(u.team,m.identity,p,true,body_radius)
					if room<.0:continue
					score+=1.6*maxf(.0,3.4-sqrt(room))
				if arrival or marching:score+=minf(.38,sqrt(offset)*.045)
				elif bound:score+=clampf(-gain*.09,-.12,.34)
				if spreading:
					var flank=(p-u.pos).cross(direction)
					if flank*(m.at-u.pos).cross(direction)<-2.:score+=.35
				if window!=null:
					# Include feet and incoming claims on adjacent obstacles.
					# Only a reflex dash can take the last narrow interval.
					var room=s.spacing.room(u.team,m.identity,p,separate,body_radius,Front.POST_GAP**2-.001 if disperse else .0)
					if room<.0:continue
					score+=maxf(.0,2.85-sqrt(room))*(2.5+.6*m.decision.spacing)
				elif deployed or marching or joining or inbound:
					var room=s.spacing.room(u.team,m.identity,p,separate)
					if room<4.:continue
					score+=maxf(.0,12.-room)*(.03+.045*m.decision.spacing)
				if window==null and disperse:
					# Reserved places count before actors arrive, also across squads.
					var crowded=false
					for j in taken:
						var room=p.distance_squared_to(spots[j])
						if room<Front.POST_GAP**2:
							crowded=true
							break
						if room<9.:score+=(9.-room)*.035
					if crowded:continue
				# Keep the incoming-fire check and the distance ranking.
				# Among close alternatives a gunner values a usable rest.
				if m.decision.gun and bounds.has(i) and not edge:score-=.17
				if edge:score-=.14
				elif pits.has(i):score-=.3
				elif bounds.has(i):score-=.09
				score+=normals[i].dot(front)*.14
				# Prefer a short dash. Longer runs need a continuous path
				# to a protected, unreserved landing.
				var distant=crossing and (d>REFUGE_REACH**2 or p.distance_squared_to(u.pos)>KEEP_COVER**2 or (p-anchor).dot(forward)>16.)
				if distant:
					if p.distance_squared_to(focus)<s.Coordination.BUFFER**2:continue
					if u.link.other.is_finite():
						var halt=maxf(s.Coordination.BUFFER,u.link.gap-1.) if u.link.gap<=s.Coordination.HOLD else s.Coordination.BUFFER
						if p.distance_squared_to(u.link.other)<halt*halt:continue
					score+=6.
				if selected>=0 and score>=best:continue
				# Prefer a refuge that also masks an observed crossfire. A
				# single usable front remains better than no protection.
				if second.is_finite() and not screens(i,p,second) and s.sight.clear(p,second):
					score+=3.8 if m.pressure.value>s.Suppression.ALERT else 2.6
				var via=PackedVector2Array()
				var clear=s.valid(m.at.lerp(p,.5)) and s.sight.clear(m.at,p)
				if organized and clear:clear=s.valid(m.at.lerp(p,.25)) and s.valid(m.at.lerp(p,.75))
				if distant or outside:
					for step in range(1,ceili(sqrt(d))):
						var point=m.at.move_toward(p,step)
						if not s.valid(point) or not s.walls.room_for_feet(point,body_radius):
							clear=false
							break
					if not clear:continue
				if not clear:
					if (changing and not widen) or not (advance or refuge) or checks>=3 or d>(289. if refuge else 169.) or s.Relay.in_burst(s,m):continue
					checks+=1
					via=CoverPath.around(s,m.at,p)
					if via.is_empty():continue
					if refuge and limited and u.mission.contains(m.at):
						var inside=true
						for step in via:
							if not u.mission.contains(step):
								inside=false
								break
						if not inside:continue
					var last_point=m.at
					score-=sqrt(d)
					for step in via:
						score+=last_point.distance_to(step)
						last_point=step
					score+=.75
				if organized and not from_point.is_finite() and (not u.mission or not u.mission.direct):
					score+=(1.+m.mind.hazard)*m.movement.risk(s.tick,m.at,p,via)
					# Compare exposure on the way in as well as the landing.
					if score<best and d>6.25 and (deployed or inbound or marching):
						var direction_to_check=m.mind.terrain.bearing(s,m)
						if not direction_to_check.is_finite() and s.Default.attacking(u):direction_to_check=u.mission.center
						score+=m.mind.terrain.exposure(s,m,p,direction_to_check,via)
				if m.decision.gun and focus.is_finite() and s.Assault.fire_base(s,u) and not edge and not from_point.is_finite():
					# Stay in cover, but prefer a gun position with a clear
					# channel to the observed contact over a blind bay.
					if not s.sight.clear(p,focus):score+=5.5
					elif s.Assault.applies(s,u) and not u.mission.command.channel(s,p,focus,i):score+=6.
				if score>=best:continue
				# Keep the last safe gap available when there is no other
				# shelter. Prefer another bay to completing a tight group.
				if disperse and intent!=DODGE and s.spacing.group_peer(s.spacing.goals[u.team],m.identity,p)>=0:
					# A man behind a working screen can wait for the next
					# opening. An exposed man still gets the last safe gap.
					if bound and m.settled and not u.link.breach and not u.mission.catch_up and faces(m,focus) and s.Default.covered(s,m):continue
					score+=6.
					if score>=best:continue
				if window==null and s.occupied.has(Vector2i((p/.97).round())) and d>1.:continue
				if not from_point.is_finite() and m.movement.obstructed(s.tick,m,p):continue
				if organized:
					if not s.spacing.clear_landing(p,s.traffic.landing_radius(s,u,m,window!=null)):continue
					var busy=false
					for peer in u.people:
						if peer==m or peer.lost or peer.wounded>0.:continue
						var gap=body_radius+peer.collision_radius()+.035 if window!=null else 1.5
						if peer.at.distance_squared_to(p)<gap*gap and peer.relay_role!=s.Relay.TRAVEL:
							busy=true
							break
					if busy:continue
				if intent==RELIEF and not m.mind.exchange.usable(s,u,m,p,i,focus):continue
				selected=i
				if offer!=null:
					offer.screened_from=focus
					offer.crossing=distant or (outside and p.distance_squared_to(u.pos)>KEEP_COVER**2)
					offer.slot=i
					offer.point=p
					offer.route=via
				best=score
	return selected

func choose(s,u,m,q:Vector2,arrival=false,from_point=Vector2.INF,spreading=false,intent=NORMAL):
	if u.element.active and not from_point.is_finite() and not u.element.room(s,u,m):return false
	var offer=Offer.new()
	find_cover(s,u,m,q,arrival,from_point,spreading,intent,offer)
	return reserve(s,u,m,offer,from_point,intent)

# Selection and reservation run in the same soldier's turn. Comparing
# two offers must not put a temporary claim on either firing position.
func reserve(s,u,m,offer:Offer,from_point:Vector2,intent:int)->bool:
	var selected=offer.slot
	if destroyed.has(selected):return false
	if selected>=0:
		# Explicit danger at the feet can always send a man into shelter.
		if u.element.active and not from_point.is_finite() and not u.element.depart(s,u,m,true):return false
		var focus=from_point if from_point.is_finite() else cover_focus(s,u,m)
		var deployed=u.spread.deployed(s,u)
		# Swap a held position only after a viable forward slot is known.
		if m.settled and m.seat>=0 and s.Default.attacking(u):
			if not from_point.is_finite() and intent in [NORMAL,OVERWATCH,REJOIN,MARCH,COVER_BOUND,FOLLOW]:
				m.mind.exchange.accompany(s,u,m,offer.point,focus)
			m.movement.previous_post=m.at
			m.movement.left_at=s.tick
		if m.seat>=0:release(m)
		# A marching route can supply the screening direction before a
		# sighting. Remember the geometry for a subsequent handover, but
		# never start or renew a threat memory for a route direction.
		if not focus.is_finite() and offer.screened_from.is_finite():
			m.shelter_focus=offer.screened_from
			m.shelter_until=-1
		elif focus.is_finite() and (focus!=m.shelter_focus or m.aim_at.is_finite() or from_point.is_finite()):
			m.shelter_focus=focus
			m.shelter_until=s.tick+23
		m.exposed_since=-1
		occupy(m,selected,offer.point,m.preference==s.Pose.GROUND)
		m.movement.rounding=intent==FOLLOW
		m.movement.long_dash=offer.crossing
		m.movement.inside_edge=not from_point.is_finite() and not s.Assault.corridor(u,offer.point) and s.Assault.inside_edge(s,u,m,offer.point)
		m.movement.screened_slot=selected if intent==COVER_BOUND else -1
		m.approach_step=Vector2.ZERO
		m.reversed_at=-100
		if deployed or intent==MARCH or m.cover_radius>.0:s.spacing.claim(u.team,m.identity,spots[selected])
		m.seat_until=s.tick+maxi(34+int(m.nerve*12.),ceili(m.at.distance_to(spots[selected])*3.5)+10)
		m.best_gap=INF
		m.stalled=s.tick+16
		s.contact_system.release(m,s.tick+1)
		m.detour=offer.route
		if not m.detour.is_empty():
			m.seat_until+=14
			m.stalled+=12
		count_claimed+=1
	return selected>=0

# An occupied final step can be rejected by the crowd solver even if
# the route was clear when selected. Two reversals within half a second
# mean we should give the place up. Never count a real peek or reaction.
func blocked_approach(s,m)->bool:
	# A route can be obstructed without reversing, particularly in a
	# relay where the formation pass does not update the arrival timer.
	var waiting=m.relay_role==s.Relay.WAIT or (m.relay_role==s.Relay.TRAVEL and s.tick<m.relay_depart)
	var paused=waiting or m.bypass or m.evade or m.edge or m.cast or m.hand or m.pressure.pinned or s.tick<maxi(m.hesitate,m.stagger_until)
	if paused or m.settled or s.tick<m.spread_at or m.at.distance_squared_to(m.prev)>.0004 or m.at.distance_squared_to(spots[m.seat])<m.arrival_sq(.19):
		m.movement.held_up=0
	else:
		m.movement.held_up+=1
		if m.movement.held_up>=15:
			m.movement.reject_post(s,m)
			return true
	if m.settled or m.bypass or m.edge or m.evade or m.relay_role==s.Relay.WAIT or m.at.distance_squared_to(spots[m.seat])>4.:
		m.approach_step=Vector2.ZERO
		m.reversed_at=-100
		return false
	var step=m.at-m.prev
	var back=step.dot(m.approach_step)<-.0036
	m.approach_step=step
	if not back:return false
	if s.tick-m.reversed_at>5:
		m.reversed_at=s.tick
		return false
	m.movement.reject_post(s,m)
	return true

func recover_route(s,u,m)->bool:
	if m.settled or m.edge or m.escape or m.cast or m.hand or m.relay_role==s.Relay.WAIT:return false
	if m.evade and m.evade!=Reflex.SEEK:return false
	if not s.Default.engaged(s,u) or (u.mission and u.mission.direct):return false
	if not m.movement.circling(s.tick,m):return false
	m.bypass=null
	m.detour.clear()
	m.retry=.0
	m.spread_until=-1
	m.shift_goal=Vector2.INF
	m.recheck=s.tick
	m.seek_after=s.tick
	if m.seat>=0:
		m.movement.reject_post(s,m)
		release(m)
	if m.evade==Reflex.SEEK:
		m.evade=Reflex.CLEAR
		m.evade_next=s.tick+6
	# Reroute in this tick. No timed halt at the collision point.
	choose(s,u,m,m.at,false,Vector2.INF,false,REFUGE)
	var next=spots[m.seat] if m.seat>=0 else m.movement.continue_bound(s,u,m)
	if m.relay_role!=s.Relay.FREE:
		m.relay_point=next
		m.relay_stop=0
	return true

# Recheck the assignment during travel, handoffs and guard duty. Give
# momentary changes a few frames to settle. Keep the current order.
func reconsider(s,u):
	if u.kind!=s.Roster.INF or not u.auto or u.aboard or u.waiting or u.retreat>0.:return
	for j in u.people.size():
		var m=u.people[j]
		if m.lost or m.wounded>0. or m.job or m.vault or m.yielding:continue
		if m.turn.post>=0 and m.turn.update(s,u,m):continue
		if recover_route(s,u,m) or m.seat<0 or m.avoiding():continue
		if m.settled and m.movement.arrived<0:m.movement.arrived=s.tick
		var focus=cover_focus(s,u,m)
		if m.parapet.adjust(s,u,m,focus):continue
		var blocked=blocked_approach(s,m)
		# A casualty can close a valid post after the runner has left.
		# The snapshot updates when the casualty is moved or picked up.
		if not blocked and not m.settled and not s.spacing.clear_landing(spots[m.seat],s.traffic.landing_radius(s,u,m,windows.has(m.seat))):
			blocked=true
		var assault=s.Default.attacking(u) and not u.mission.catch_up
		if not blocked:
			if not focus.is_finite() or faces(m,focus):
				m.exposed_since=-1
				continue
			if m.exposed_since<0:m.exposed_since=s.tick
			# A different distant contact can briefly come into sight on a
			# crossing. React promptly to fire, allow a report to stabilise.
			var report=assault and not m.settled and m.notice_until<=s.tick and not m.pressure.pinned and not m.aim_at.is_finite()
			if s.tick-m.exposed_since<(8 if report else 3):continue
			if report and m.mind.exchange.keep_leg(s,m,focus):continue
		if m.edge in [Corner.LOOK,Corner.OUT]:
			m.edge=Corner.BACK
			m.edge_deadline=s.tick+24
		if m.edge==Corner.BACK:continue
		var former=spots[m.seat]
		release(m)
		m.bypass=null
		m.spread_until=-1
		m.detour.clear()
		m.recheck=s.tick
		m.seek_after=s.tick
		m.shelter_focus=focus
		m.shelter_until=s.tick+23
		if assault and not u.link.breach and m.relay_role==s.Relay.FREE and (blocked or (u.link.hold and m.at.distance_squared_to(u.pos)>144.)):
			# A halted line can be a long way from the flank. Search at
			# the actual position before taking a step back across the lane.
			if choose(s,u,m,m.at,false,Vector2.INF,false,REFUGE):continue
		if m.relay_role in [s.Relay.SUPPORT,s.Relay.SETTLE,s.Relay.TRAVEL]:
			var advancing=m.relay_role==s.Relay.TRAVEL
			if advancing and assault and not u.link.breach:
				# The old slot no longer screens this approach. Replan from the
				# runner, never back to an open offset behind the support team.
				var step=m.at.direction_to(u.mission.center)
				var goal=former if (former-m.at).dot(step)>1. else m.at+step*5.
				if not choose(s,u,m,goal,true):
					choose(s,u,m,m.at,false,Vector2.INF,false,REFUGE)
				m.relay_point=spots[m.seat] if m.seat>=0 else (m.movement.continue_bound(s,u,m) if blocked else m.at)
				m.relay_stop=0
				continue
			m.relay_point=s.formation_point(u,m,j) if advancing else m.at
			if not s.valid(m.relay_point):m.relay_point=s.nearest(m.relay_point)
			choose(s,u,m,m.relay_point,advancing)
			if m.seat>=0:m.relay_point=spots[m.seat]

static func assault_post(s,u,m,p:Vector2)->bool:
	return s.Default.attacking(u) and u.mission.approach and u.mission.approach.claimed(m) and p.distance_squared_to(u.pos)<=reach_limit(s,u,m) and (p-u.pos).dot(u.pos.direction_to(u.mission.center))>.0

func adjust(s,u,m,q:Vector2,index:int)->Vector2:
	m.strain=maxf(0.,m.strain-(.032 if m.cover else .021))
	if u.kind==s.Roster.AID and s.AidFollow.available(u,m):
		return s.AidFollow.step(s,m)
	var advancing=not u.path.is_empty()
	var local=s.Default.local_watch(s,u)
	var catch_up=not local and u.pos.distance_squared_to(m.at)>(reach_limit(s,u,m) if m.seat>=0 else (144. if u.spread.deployed(s,u) else 78.))
	var obey=advancing and (not u.auto or u.order in ["撤回","重整","赶往救护","返回队后"])
	var free=not (obey or u.waiting or u.dug or u.entrench>0. or u.retreat>0 or m.job!=0 or m.down>.01)
	var leading=free and m.movement.ahead_of_line(s,u,m)
	if leading:
		catch_up=false
		if (q-m.at).dot(u.pos.direction_to(u.mission.center))<-.65:
			q=m.at
			if m.seat<0:m.detour.clear()
	if free and catch_up and s.Default.attacking(u) and not m.bypass and m.preference==s.Pose.FREE and m.at.distance_squared_to(q)>100.:
		# Keep a separated runner moving from one actual shelter to the
		# next. A moving marker alone can otherwise revoke every reservation.
		if m.seat>=0 and not m.settled and s.tick<m.seat_until:
			var place=spots[m.seat]
			var gap=m.at.distance_squared_to(place)
			if gap<m.best_gap-.053:
				m.best_gap=gap
				m.stalled=s.tick+18
			if gap<m.arrival_sq(.19):
				m.settled=true
				count_arrived+=1
				m.recheck=s.tick+2+index%3
			elif s.tick<m.stalled and (m.movement.rounding or place.distance_squared_to(q)<m.at.distance_squared_to(q)):return place
		if m.settled and (s.tick<m.recheck or s.Relay.in_burst(s,m)):return spots[m.seat]
		if m.settled and m.movement.wait_for_gap(s,u,m,q,false):return spots[m.seat]
		if s.tick>=m.recheck and m.hesitate<=s.tick:
			m.recheck=s.tick+6+index%4
			var next=m.movement.next_leg(s,m,q)
			if m.at.distance_squared_to(next)>4. and choose(s,u,m,next,false,Vector2.INF,false,FOLLOW):return spots[m.seat]
	if catch_up:free=false
	if not free:
		if m.seat>=0:release(m)
		m.hesitate=0
		return q
	if m.hesitate>s.tick:
		if m.seat<0 and m.hesitate-s.tick<=3 and m.strain>.25:
			m.hesitate=s.tick
		else:return m.at
	var watching=leading or local or Corner.on_watch(s,u,m) or (s.Default.guarding(u) and u.mission.contains(u.pos))
	var marching=not watching and advancing and u.auto and u.kind==s.Roster.INF and u.mission and not u.mission.direct and not u.mission.entered and (not u.link.hold or m.seat>=0) and m.preference==s.Pose.FREE
	if not watching and not marching:
		m.seek_after=-1
		if m.seat>=0:
			release(m)
			count_reforms+=1
		return q
	if m.seat>=0:
		var p=spots[m.seat]
		var gap=m.at.distance_squared_to(p)
		if watching and advancing and m.settled and m.movement.move_up(s,u,m):return spots[m.seat]
		if marching and not u.link.hold and m.settled and (p-u.pos).dot(s.Assault.direction(u))<=1. and not s.Assault.posted(s,u,m):
			if m.movement.arrived>=0 and s.tick-m.movement.arrived<6:return p
			# The team has caught up. Continue along the original order.
			# Reserve the next leg before walking away from a good position.
			if s.tick>=m.recheck and s.Default.attacking(u):
				m.recheck=s.tick+5
				if choose(s,u,m,m.at+s.Assault.direction(u)*7.,false,Vector2.INF,false,MARCH):return spots[m.seat]
			if u.element.keep_cover(s,u,m):return p
			release(m)
			m.recheck=s.tick+2
			return q
		if gap<m.best_gap-.053:
			m.best_gap=gap
			m.stalled=s.tick+16
		var waiting=advancing and not u.contact_hold
		# A stuck member can rejoin the moving group after losing focus.
		# Stagger releases, preserve reserved spaces for those still active.
		if u.auto and not s.Default.guarding(u) and m.settled and m.mind.aware(m,s.tick) and u.shift_after<=s.tick and m.mark==-1 and m.watching==-1 and s.tick>m.seat_until+7 and s.tick-m.fired>39 and u.aiming>0 and s.tick>=m.hide_until and m.refill_left==0:
			# An unsuccessful search delays this rifle only. Do not spend
			# the squad's movement window without a reservation.
			m.seat_until=s.tick+18+index%5
			if m.edge in [Corner.FREE,Corner.TUCKED] and choose(s,u,m,m.at,false,Vector2.INF,false,OVERWATCH):
				u.shift_after=s.tick+11
				return spots[m.seat]
		var stale=not m.settled and (s.tick>=m.stalled or s.tick>=m.seat_until)
		var outside=u.mission and (u.mission.direct or u.mission.defending) and u.mission.restrict_position(u,m) and not u.mission.contains(p)
		# A moving formation can cross the previous lane or swing around a
		# corner in one update. Keep valid approaches and forward posts.
		# Loss of screening, actual blockage and new orders still take priority.
		var running=not m.settled and not stale and s.Default.attacking(u) and not u.mission.catch_up and p.distance_squared_to(u.pos)<=(CROSSING_REACH+1.)**2
		var keep=running or (leading and (p-u.pos).dot(u.pos.direction_to(u.mission.center))>0.)
		if not keep and not stale and assault_post(s,u,m,p):keep=true
		var behind_lane=not keep and not s.Assault.corridor(u,p) and (p-u.pos).length_squared()>100. and not m.movement.inside_edge
		var lagging=not keep and waiting and m.settled and (u.pos-p).dot(s.Assault.direction(u))>7.5 and not s.Assault.posted(s,u,m)
		# A reservation timeout is for a failed approach. A posted shooter
		# can wait for a real handoff while still within the formation.
		var posted=m.settled and s.Default.attacking(u) and u.spread.deployed(s,u)
		var expired=not keep and ((not local and p.distance_squared_to(u.pos)>reach_limit(s,u,m)) or (waiting and not posted and s.tick>=m.seat_until))
		if expired or stale or lagging or outside or (waiting and behind_lane and not s.Relay.in_burst(s,m)):
			if stale:
				m.movement.reject_post(s,m)
				m.detour.clear()
				m.bypass=null
				m.retry=.0
				if s.Default.engaged(s,u) and not outside and choose(s,u,m,m.at,false,Vector2.INF,false,REFUGE):
					return spots[m.seat]
			if m.movement.can_stage(s,u,m) and (lagging or behind_lane) and s.tick>=m.start_at:
				if m.movement.wait_for_gap(s,u,m,q,false):return p
				# Try one reachable intermediate shelter before an open
				# catch-up step. Never give up the old slot during a check.
				if choose(s,u,m,q,false,Vector2.INF,false,FOLLOW):return spots[m.seat]
			if not outside and not stale and u.element.keep_cover(s,u,m):return p
			release(m)
			m.recheck=s.tick+3+index%4
			if stale and not outside:
				var next=m.movement.continue_bound(s,u,m)
				if next!=m.at:return next
			return q
		if m.edge!=Corner.FREE:return p
		if not m.settled and gap<m.arrival_sq(.19):
			m.settled=true
			count_arrived+=1
		if gap>1.17:
			if m.settled:
				m.best_gap=INF
				m.seat_until=s.tick+30
			m.settled=false
		return p
	# Looking at a character cannot lock the actor on the spot indefinitely.
	# Stagger responses and preserve explicit movement, aid and work orders.
	if m.seek_after<0:
		m.seek_after=s.tick+index%4
	var searching=u.mission!=null or s.Default.engaged(s,u) or not advancing or u.contact_hold or u.gather>s.tick or m.strain>.18 or (index+u.id)%3==0
	if not m.bypass and s.tick>=maxi(m.recheck,m.seek_after) and searching and not s.Relay.in_burst(s,m):
		m.recheck=s.tick+3+(u.id+index)%4
		if marching:
			# The opening movement already dispatched the next group.
			# Let the rest follow in loose files without a second simultaneous
			# set of runs to the same hedge. Personal warnings take priority.
			if u.mission.approach and not s.Default.engaged(s,u) and not m.mind.aware(m,s.tick) and m.notice_until<=s.tick:
				return q
			m.recheck=s.tick+3+index%3
			choose(s,u,m,m.at+s.Assault.direction(u)*7.,false,Vector2.INF,false,MARCH)
		else:choose(s,u,m,m.at if s.Default.guarding(u) else q)
		if m.seat>=0:return spots[m.seat]
	return q

# The previous movement pass may have seen a teammate occupying this
# place. Check again at the start of a volley, never between its rounds.
func leave_open_ground(s,u,m)->bool:
	if m.seat>=0 or m.relay_role!=s.Relay.FREE or m.cover_for>=0 or m.bypass:return false
	if m.preference!=s.Pose.FREE or not s.Default.engaged(s,u):return false
	if not s.Default.local_watch(s,u) and m.at.distance_squared_to(u.pos)>144.:return false
	if u.order in ["撤回","重整"] or (u.mission and u.mission.direct):return false
	return choose(s,u,m,m.at)

func finish(s,u):
	u.sheltered=0
	u.regaining=0
	u.hurrying=0
	u.resting=0
	for m in u.people:
		if m.lost or m.wounded>0. or m.job!=0:continue
		if m.settled and m.edge in [Corner.FREE,Corner.TUCKED] and m.rise<.53:
			var focus=cover_focus(s,u,m)
			if not focus.is_finite() or faces(m,focus):u.sheltered+=1
		elif u.dug and m.stride<.1:u.sheltered+=1
		elif m.seat>=0 and not m.settled:u.hurrying+=1
		if m.hesitate>s.tick:u.regaining+=1
		if m.energy<.34:u.resting+=1
	if u.aboard or u.waiting or u.entrench>0 or u.alive<=0 or u.retreat>0:return
	if u.medwork>0:u.state="救护中"
	elif u.spread.until>s.tick:u.state="遇敌散开"
	elif u.gather>s.tick:u.state="等候队友"
	elif u.relay.active:
		u.state=("掩护就位" if not u.relay.started else ("接替掩护" if u.relay.remaining<.025 else "交替前进"))
	elif u.regaining>=maxi(1,ceili(u.alive*.36)):u.state="暂避中"
	elif u.hurrying>0 and u.aiming==0:u.state="寻找掩护"
	elif u.sheltered>0 and not u.dug and u.aiming==0 and u.path.is_empty():u.state="隐蔽驻守"
