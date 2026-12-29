extends RefCounted
## One order owns its assignments. Sharing a report never shares the
## opposing roster and never reserves a slot for an entire squad.
const MEMORY=32
const REPORT_LIFE=120
var opening=0
var signal_at=-1
var report_id=-1
var base=false
var follow=0
var supported_until=-1
var relief_until=-1
var decided=-1
var trailhead=Vector2.INF
var last_confirmed=-1

# All participants keep the same axes until the assignment changes. A
# squad bending toward the objective must not swap its left and right.
var forward=Vector2.RIGHT
# Shared direction of a multi-platoon approach. A single platoon
# retains freedom to turn on either side of its own bearing.
var front_axis=Vector2.ZERO
var right=Vector2.DOWN
var target=Vector2.ZERO
var bends=PackedVector2Array()
var guard=false
var assigned=false
var next_review=0
var avoid_side=0
var avoid_until=0

func depth(p:Vector2)->float:
	return (p-target).dot(forward)

func width(p:Vector2)->float:
	return (p-target).dot(right)

static func firepower(s,u)->int:
	var rate=0
	for m in u.people:
		if not s.Coordination.standing(m) or m.job or m.helping:continue
		if s.Assault.gun(s,m) and (m.ammo>0 or m.refill_left):
			rate+=2 if m.kit==s.Roster.AUTO else 3
	return rate

static func arrange(s,peers):
	var ready=[]
	var origin=Vector2.ZERO
	var axis=Vector2.ZERO
	var guard_id=-1
	for u in peers:
		if not valid(s,u):continue
		ready.append(u)
		origin+=u.pos
		var cmd=u.mission.command
		if cmd.assigned:axis=cmd.forward
		if cmd.guard and u.alive>=2 and firepower(s,u):guard_id=u.id
	if ready.is_empty():return
	origin/=ready.size()
	var goal=ready[0].mission.center
	if axis==Vector2.ZERO:axis=origin.direction_to(goal)
	if axis==Vector2.ZERO:axis=Vector2.from_angle(ready[0].look)
	var best=-INF
	var pick=-1
	for u in ready:
		var cmd=u.mission.command
		cmd.forward=axis
		cmd.right=Vector2(-axis.y,axis.x)
		cmd.target=goal
		cmd.assigned=true
		cmd.next_review=s.tick+28
		if u.alive<2 or u.link.breach or u.mission.catch_up or u.mission.entered:continue
		var value=firepower(s,u)*18.+u.alive*.3-absf((u.pos-origin).dot(cmd.right))*.42
		if u.mission.wing or cmd.follow:value-=10.
		if value>best:
			best=value
			pick=u.id
	if guard_id<0:guard_id=pick
	var occupied=[]
	var bidders=[]
	for u in ready:
		var order=u.mission
		var cmd=order.command
		cmd.guard=ready.size()>1 and guard_id==u.id
		if cmd.guard:
			if order.wing:
				order.wing=0
				cmd.bends.clear()
				# Let the current runners finish before replacing the path.
				order.needs_route=true
			continue
		if order.wing:
			occupied.append(order.wing)
			continue
		if u.alive<2 or cmd.follow or cmd.opening or order.catch_up or order.plan_state.turned:continue
		if ready.size()==1 and not (u.link.blocked or u.contact):continue
		if u.relay.started and s.tick-u.relay.since<24:continue
		bidders.append(u)

	# Award each viable side once. Extra units retain a dispersed covered
	# approach instead of being forced into an already occupied corridor.
	var bids=[]
	for u in bidders:
		var focus=u.link.other if u.link.other.is_finite() else goal
		var points=s.Assault.Routes.shelters(s,u,focus)
		for side in [-1,1]:
			if side in occupied or (side==u.mission.command.avoid_side and s.tick<u.mission.command.avoid_until):continue
			var choice=s.Assault.Routes.offer(s,u,points,side,focus)
			if choice.side and choice.score>0.:
				bids.append([choice.score,u,choice])
	bids.sort_custom(func(a,b):return a[0]>b[0])
	for bid in bids:
		var u=bid[1]
		var choice=bid[2]
		if u.mission.wing or choice.side in occupied:continue
		occupied.append(choice.side)
		s.Assault.Routes.install(u,choice)
		if not u.path.is_empty():
			u.mission.needs_route=true

# React to a lost support weapon or a stalled frontal approach, without
# reshuffling squads every time a soldier ducks, reloads or turns a corner.
static func review(s,peers):
	var troops=[]
	var incumbent=null
	var armed=false
	var stalled=false
	var unassigned=false
	for u in peers:
		if not valid(s,u):continue
		troops.append(u)
		var cmd=u.mission.command
		if not cmd.assigned:unassigned=true
		if cmd.guard and u.alive>=2:incumbent=u
		if not u.mission.wing and not cmd.follow and u.link.blocked and s.tick-u.link.blocked_at>=48:stalled=true
	if troops.is_empty() or (not unassigned and s.tick<troops[0].mission.command.next_review):return
	for u in troops:
		var order=u.mission
		var cmd=order.command
		cmd.next_review=s.tick+46
		if not cmd.guard and u.alive>=2 and firepower(s,u):armed=true
		if u.link.breach or order.catch_up or order.plan_state.turned:continue
		var blocked_path=false
		for p in u.path:
			if not s.valid(p):
				blocked_path=true
				break
		var pinned=order.wing and u.contact and s.tick-order.plan_state.gained>105 and (u.link.blocked or u.evading*2>=u.alive)
		if not blocked_path and not pinned:continue
		if order.wing:
			cmd.avoid_side=order.wing
			cmd.avoid_until=s.tick+120
			order.wing=0
			cmd.bends.clear()
		order.needs_route=true
		stalled=true
	var missing=troops.size()>1 and (not incumbent or armed and not firepower(s,incumbent))
	if missing or unassigned or stalled:arrange(s,troops)

static func valid(s,u)->bool:
	return s.Assault.applies(s,u) and not u.waiting and not u.aboard and u.alive>0 and not u.medwork and not u.dug and not u.entrench and u.stance!=s.Pose.GROUND

func anchor(s,u)->bool:
	if not valid(s,u) or u.link.breach:return false
	var support=u.mission.support
	return support.providing(s,u) or (base and not support.relocating(s,u))

func in_pursuit(u)->bool:
	return (follow!=0 or opening and not u.mission.wing) and u.auto and not u.waiting and not u.mission.entered and not u.mission.direct and not u.mission.defending and u.retreat<=0.

func following(s,u)->bool:
	return in_pursuit(u) and valid(s,u)

func can_suppress(s,u,m,origin:Vector2,tag:int)->bool:
	if s.tick-m.observed_at>MEMORY or m.observed_at<0 or not m.aim_at.is_finite():return false
	# A short burst already underway can finish from a steady position.
	# A fresh one at an empty firing slit requires a posted covering gun.
	if s.Relay.in_burst(s,m) and s.tick-m.fired<=3:return true
	if not valid(s,u) or m.refill_left or not m.ammo or m.pressure.pinned or m.avoiding() or m.relay_role in [s.Relay.WAIT,s.Relay.TRAVEL]:return false
	if not m.settled or m.seat<0 or not s.behavior.faces(m,m.aim_at):return false
	if not (base or u.link.covering>=0 or u.relay.active or u.link.guns or u.link.covered_by>=0 or u.mission.support.posting(s,u,m)):return false
	if m.rival>=0 and m.rival!=tag and m.at.distance_squared_to(m.rival_pos)<18.*18.:return false
	if origin.distance_squared_to(m.aim_at)<16.*16.:return false
	# Avoid committing the next burst down a lane the bounds team is using.
	return clear_lane(s,u,m,origin)

# Broad planning clearance and the final muzzle check share the same
# geometry. A person between shoulder and muzzle also blocks the shot.
static func clear_lane(s,u,m,origin:Vector2,muzzle_height=INF,target=Vector2.INF,level=1.16,shoulder=Vector2.INF)->bool:
	var initial=not is_finite(muzzle_height)
	if not target.is_finite():target=m.aim_at
	var delta=target-origin
	var length_sq=delta.length_squared()
	if not is_finite(length_sq) or length_sq<.000001:return false
	var rear=shoulder if shoulder.is_finite() else origin
	var end_y=.0 if initial else s.site.ground(target)+level
	for peer in s.units:
		if peer.team!=u.team or peer.aboard:continue
		for buddy in peer.people:
			if buddy==m or buddy.lost:continue
			var offset=buddy.at-origin
			var along=offset.dot(delta)
			if along>=length_sq or (buddy.at-rear).dot(delta)<=.0:continue
			var fraction=maxf(.0,along/length_sq)
			var closest=origin+delta*fraction if along>.0 else Geometry2D.get_closest_point_to_segment(buddy.at,rear,origin)
			var margin=buddy.collision_radius()+(.18 if not shoulder.is_finite() else .06)
			if buddy.at.distance_squared_to(closest)>=(1.7 if initial else margin*margin):continue
			if initial:return false
			# Respect posture, craters and patients being dragged or carried.
			var top=lerpf(s.Contact.body_height(buddy)+.56,.43,buddy.down)+buddy.height
			var h=lerpf(muzzle_height,end_y,fraction)
			if h<=s.site.ground(buddy.at)+top:return false
	return true

# A route marker at the flag is not a report. Either two real members
# have a foothold at the rear of a flank, or one is inside the perimeter.
static func foothold(s,u)->int:
	var side=u.mission.wing
	var feet=0
	var shoulder=0
	for m in u.people:
		if not s.Coordination.standing(m) or m.job!=0 or m.helping:continue
		var depth0=u.mission.command.depth(m.at)
		var across=u.mission.command.width(m.at)
		if u.mission.can_contribute(m):return side if side else (-1 if across<0. else 1)
		if not side or across*side<0.:continue
		if depth0>=4. and depth0<=u.mission.radius*1.8 and absf(across)<=2.15*u.mission.radius:
			feet+=1
			if m.settled and m.seat>=0:shoulder+=1
	return side if feet>=2 and shoulder else 0

# Once a forward squad is firing from retained cover it can take
# over while the rear guard closes one bound. An explicit support
# assignment always wins. Use actual feet, not route markers.
func can_relay(s,unit,peers)->bool:
	if unit.mission.support.providing(s,unit) or unit.evading*2>unit.alive:return false
	if s.tick<relief_until:return true
	for peer in peers:
		if peer==unit or not valid(s,peer) or peer.link.guns==0 or peer.link.breach:continue
		var delta=peer.link.center-unit.link.center
		if delta.dot(forward)<9. or delta.length_squared()>55.*55.:continue
		for m in peer.people:
			if not s.Default.covered(s,m) or not s.Coordination.provides_fire(s,peer,m):continue
			if unit.link.other.is_finite() and m.aim_at.distance_to(unit.link.other)>18.:continue
			relief_until=s.tick+39
			return true
	return false

static func coordinate(s,peers):
	review(s,peers)
	var lead=null
	var relief=null
	var best=-INF
	var center=null
	var moving=false
	var viable=[]
	for u in peers:
		var order=u.mission
		var cmd=order.command
		cmd.base=false
		# Allow a temporary loss of contact, but a different foothold
		# cannot keep a report for a lost side alive indefinitely.
		if cmd.opening and s.tick-cmd.last_confirmed>REPORT_LIFE:
			cmd.opening=0
			cmd.signal_at=-1
			cmd.report_id=-1
		if order.direct or order.defending or u.kind!=s.Roster.INF or not u.auto or u.waiting or u.retreat>0. or u.alive<1:continue
		if (order.entered or valid(s,u)) and foothold(s,u):
			if not relief or order.present>relief.mission.present:relief=u
		if not valid(s,u):continue
		if cmd.guard:
			center=u
			continue
		moving=true
		if not order.wing:continue
		if u.alive>=2:viable.append(order.wing)
		var progress=cmd.depth(u.link.center)
		var offset=cmd.width(u.link.center)
		if not (order.present or u.link.breach or (progress> -27. and offset*order.wing>order.radius*2 and u.alive>=4 and u.evading*2<u.alive)):continue
		var score=order.present*10.+u.alive+progress*.34-absf(offset)*.22-u.evading
		if score>best:
			lead=u
			best=score
	if relief:
		var side=foothold(s,relief)
		for u in peers:
			if u==relief or not valid(s,u) or u.link.breach or u.mission.catch_up:continue
			u.mission.command.answer(s,u,relief,side)
	if not center:return
	var cmd=center.mission.command
	if cmd.follow and not cmd.opening and cmd.follow not in viable and s.tick-cmd.decided>90:
		cmd.follow=0
		cmd.decided=s.tick
		cmd.trailhead=Vector2.INF
		center.mission.needs_route=true
	var relief_job=center.mission.support
	if s.tick%6==0 and lead and cmd.follow==0 and s.tick-cmd.decided>60 and center.alive>=2:
		if not center.link.breach and not center.mission.catch_up and not relief_job.providing(s,center) and not relief_job.relocating(s,center):
			cmd.attach(s,center,lead)
	if cmd.follow or cmd.opening or not moving or center.mission.catch_up:return
	var c=center.link
	if cmd.depth(c.center)>=-29.:return
	for m in center.people:
		if not s.Assault.gun(s,m) or not s.Coordination.standing(m):continue
		if m.settled and s.tick-m.fired<=20 and m.fired>0:cmd.supported_until=s.tick+64
		cmd.base=cmd.supported_until>=s.tick
	# A few rifles firing from the open at a distant contact do not
	# constitute a fixed base. Keep the gun covering the first bound,
	# but let the riflemen take their turns finding a protected line.
	if c.guns>=2 and cmd.depth(c.center)<-40.:
		if c.gap<=s.Coordination.RELEASE or center.sheltered*2>=center.alive:cmd.base=true
	if cmd.base and cmd.can_relay(s,center,peers):cmd.base=false

func answer(s,u,lead,side:int):
	if u.alive<2 or (signal_at>=0 and opening!=side):return
	last_confirmed=s.tick
	if signal_at>=0:return
	signal_at=s.tick
	report_id=lead.id
	opening=side
	var order=u.mission
	# An opposite wing comes in from its own side. A lateral crossing in
	# front of the post would undo its whole detour and jam the gap.
	if order.wing:
		if depth(u.link.center)>=-2.:
			order.plan_state.converge(s,u)
		return
	if follow==0 or (follow!=side and depth(u.link.center)<-24.):
		attach(s,u,lead,side)
	u.link.bound_until=maxi(u.link.bound_until,s.tick+48)

func attach(s,u,lead,side=0):
	if not side:side=lead.mission.wing
	if not side:return
	var pivot=s.Assault.Routes.relay(s,u,lead,side)
	if not pivot.is_finite():return
	var first=s.grid.get_point_path(s.cell(u.pos),s.cell(pivot))
	var last=s.grid.get_point_path(s.cell(pivot),s.cell(u.dest))
	if first.size()<2 or last.is_empty():return
	first.append_array(last.slice(1))
	var path=u.mission.trail.follow(s,u,first,u.dest)
	if path.is_empty():return
	if path[-1]!=u.dest:path.append(u.dest)
	u.path=path.slice(1)
	u.mission.plan_state.active=false
	u.mission.last_progress=s.tick
	u.mission.reroutes+=1
	decided=s.tick
	trailhead=pivot
	follow=side

# Low works do not block the map visibility ray. A gun can still be
# looking into the back of a parapet. Rank positions by their muzzle lane.
static func channel(s,at:Vector2,aim:Vector2,id:int)->bool:
	var h=s.site.ground(at)+1.34
	if s.behavior.pits.has(id):h=s.site.ground(at)+1.3
	var end=at.move_toward(aim,6.)
	return s.grenades.obstruction(Vector3(at.x,h,at.y),Vector3(end.x,h,end.y))==null

# Request the observed enemy currently pinning a wing. Every shooter
# still has to confirm identity, exposure and a clear lane independently.
static func priority(s,u,m,origin:Vector2,reach:float,reported:int)->int:
	var system=s.contact_system
	var best=-INF
	var pick=-1
	var gun=s.Assault.gun(s,m)
	var flank=0
	var job=u.mission.support
	for peer in s.groups[u.team]:
		if peer.id==u.link.covering:flank=peer.mission.wing if peer.mission else 0
	for group in s.groups[1-u.team]:
		if group.kind!=s.Roster.INF or group.aboard or group.alive==0:continue
		for actor in group.people:
			var id=actor.identity
			if system.masked(s,m,id):continue
			var p=system.point(s,u.team,id,origin)
			if not s.Mind.can_look(s,m,origin,p) or not system.legal(s,origin,p,reach):continue
			if m.settled and m.seat>=0 and not s.behavior.faces(m,p):continue
			var distance=origin.distance_to(p)
			var score=-distance*.17
			if actor.fired>0 and s.tick-actor.fired<23:score+=9.-.29*(s.tick-actor.fired)
			if s.Assault.gun(s,actor):score+=13.
			if id==reported:score+=3.
			if distance>17. and job.posting(s,u,m):
				score+=maxf(.0,1.-p.distance_to(job.sector)/14.)*26.
			if job.receiver>=0 and distance>17. and (gun or u.link.assigned==m.identity):
				if p.distance_to(job.focus)<10.:score+=12.
			if distance<23.:score+=15.
			if gun and flank and u.mission.command.width(p)*flank>10.:score+=8.
			if score<=best:continue
			var cap=s.walls.support(actor)
			var h=maxf(system.target_height(id)+s.site.ground(p),cap+.16)
			if s.grenades.obstruction(Vector3(origin.x,1.38+s.site.ground(origin),origin.y),Vector3(p.x,h+.09,p.y))!=null:score-=10.
			if score>best:
				best=score
				pick=id
	return pick
