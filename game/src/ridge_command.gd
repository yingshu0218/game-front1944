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
var decided=-1
var trailhead=Vector2.INF
var last_confirmed=-1

static func valid(s,u)->bool:
	return s.Assault.applies(s,u) and not u.detachment and not u.waiting and not u.aboard and u.alive>0 and not u.medwork and not u.dug and not u.entrench and u.stance!=s.Pose.GROUND

func anchor(s,u)->bool:
	return base and valid(s,u) and not u.link.breach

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
	if not (base or u.link.covering>=0 or u.relay.active or u.link.guns or u.link.covered_by>=0):return false
	if m.rival>=0 and m.rival!=tag and m.at.distance_squared_to(m.rival_pos)<18.*18.:return false
	if origin.distance_squared_to(m.aim_at)<16.*16.:return false
	# Avoid committing the next burst down a lane the bounds team is using.
	return clear_lane(s,u,m,origin)

# Leave space for a crossing before ordering fresh fire. Recheck
# from the actual muzzle before starting the new burst.
static func clear_lane(s,u,m,origin:Vector2,muzzle_height=INF)->bool:
	var initial=not is_finite(muzzle_height)
	var delta=m.aim_at-origin
	for peer in s.groups[u.team]:
		for buddy in peer.people:
			if buddy==m or not s.Coordination.standing(buddy):continue
			var along=(buddy.at-origin).dot(delta)
			if along<=0.:continue
			var near=Geometry2D.get_closest_point_to_segment(buddy.at,origin,m.aim_at)
			var margin=buddy.collision_radius()+.18
			if buddy.at.distance_squared_to(near)>=(1.7 if initial else margin*margin):continue
			if initial:return false
			# A teammate down in a shell hole may be below the muzzle.
			# Use the same terrain and body posture as the projectile path.
			var h=lerpf(muzzle_height,s.site.ground(m.aim_at)+1.16,clampf(along/delta.length_squared(),.0,1.))
			if h<=s.site.ground(buddy.at)+s.contact_system.target_height(buddy.identity)+.56:return false
	return true

# A route marker at the flag is not a report. Either two real members
# have a foothold at the rear of a flank, or one is inside the perimeter.
static func foothold(s,u)->int:
	var side=u.mission.wing
	var feet=0
	var shoulder=0
	for m in u.people:
		if not s.Coordination.standing(m) or m.job!=0 or m.helping:continue
		var d=m.at-u.mission.center
		if u.mission.can_contribute(m):return side if side else (-1 if d.y<0. else 1)
		if not side or d.y*side<0.:continue
		if d.x>=4. and absf(d.y)<=2.15*u.mission.radius:
			feet+=1
			if m.settled and m.seat>=0:shoulder+=1
	return side if feet>=2 and shoulder else 0

static func coordinate(s,peers):
	var lead=null
	var relief=null
	var best=-INF
	var center=null
	var moving=false
	var viable=[]
	for u in peers:
		var order=u.mission
		var cmd=order.ridge
		cmd.base=false
		if order.direct or order.defending or u.kind!=s.Roster.INF or not u.auto or u.waiting or u.detachment or u.retreat>0. or u.alive<1:continue
		if order.post>=0 and (order.entered or valid(s,u)) and foothold(s,u):
			if not relief or order.present>relief.mission.present:relief=u
		if not valid(s,u):continue
		if u.lane==1:
			center=u
			continue
		if not order.wing:continue
		moving=true
		if u.alive>=2:viable.append(order.wing)
		var at=u.link.center-order.center
		if not (order.present or u.link.breach or (at.x> -27. and at.y*order.wing>order.radius*2 and u.alive>=4 and u.evading*2<u.alive)):continue
		var score=order.present*10.+u.alive+at.x*.34-absf(at.y)*.22-u.evading
		if score>best:
			lead=u
			best=score
	if relief:
		var side=foothold(s,relief)
		for u in peers:
			if u==relief or not valid(s,u) or u.link.breach or u.mission.catch_up:continue
			u.mission.ridge.answer(s,u,relief,side)
	else:
		# A lost lodgement stops granting entry priority. Keep a short
		# grace period for cover changes and the evacuation of a casualty.
		for u in peers:
			var report=u.mission.ridge
			if report.opening and s.tick-report.last_confirmed>REPORT_LIFE:
				report.opening=0
				report.signal_at=-1
				report.report_id=-1
	if not center:return
	var cmd=center.mission.ridge
	if cmd.follow and not cmd.opening and cmd.follow not in viable and s.tick-cmd.decided>90:
		cmd.follow=0
		cmd.trailhead=Vector2.INF
		center.mission.last_progress=s.tick-140
	if s.tick%6==0 and lead and cmd.follow==0 and center.alive>=2 and not center.link.breach and not center.mission.catch_up:
		cmd.attach(s,center,lead)
	if cmd.follow or cmd.opening or not moving or center.mission.catch_up:return
	var c=center.link
	if c.center.x>=center.mission.center.x-29.:return
	for m in center.people:
		if not s.Assault.gun(s,m) or not s.Coordination.standing(m):continue
		if m.settled and s.tick-m.fired<=20 and m.fired>0:cmd.supported_until=s.tick+64
		cmd.base=cmd.supported_until>=s.tick
	if c.guns>=2 and c.center.x<center.mission.center.x-40.:cmd.base=true

func answer(s,u,lead,side:int):
	if u.alive<2:return
	last_confirmed=s.tick
	if signal_at>=0:return
	signal_at=s.tick
	report_id=lead.id
	opening=side
	var order=u.mission
	# An opposite wing comes in from its own side. A lateral crossing in
	# front of the post would undo its whole detour and jam the gap.
	if order.wing:
		if u.link.center.x>=order.center.x-2.:
			order.plan_state.converge(s,u)
		return
	if follow==0 or (follow!=side and u.link.center.x<order.center.x-24.):
		attach(s,u,lead)
	u.link.bound_until=maxi(u.link.bound_until,s.tick+48)

func attach(s,u,lead):
	var side=lead.mission.wing
	var shoulder=lead.link.center
	var best=INF
	var pivot=Vector2.INF
	# A route references the depression, never an individual's seat.
	# Allocation at the next bound still checks the live occupancy map.
	for hole in s.site.CRATERS:
		var p=Vector2(hole.x,hole.y)
		if side*(p.y-u.mission.center.y)<10. or p.x<=u.pos.x+4. or p.x>shoulder.x+5.:continue
		var d=p.distance_to(u.pos)+p.distance_to(shoulder)+absf(p.y-shoulder.y*.65)
		if d<best:
			pivot=p
			best=d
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
	for peer in s.groups[u.team]:
		if peer.id==u.link.covering:flank=peer.mission.wing if peer.mission else 0
	for group in s.groups[1-u.team]:
		if group.kind!=s.Roster.INF or group.aboard or group.alive==0:continue
		for actor in group.people:
			var id=actor.identity
			if system.masked(s,m,id):continue
			var p=system.point(s,u.team,id,origin)
			if not p.is_finite() or not system.legal(s,origin,p,reach):continue
			if m.settled and m.seat>=0 and not s.behavior.faces(m,p):continue
			var distance=origin.distance_to(p)
			var score=-distance*.17
			if actor.fired>0 and s.tick-actor.fired<23:score+=9.-.29*(s.tick-actor.fired)
			if actor.kit==s.Roster.SUPPORT:score+=13.
			if id==reported:score+=3.
			if distance<23.:score+=15.
			if gun and flank and (p.y-u.mission.center.y)*flank>10.:score+=8.
			if score<=best:continue
			var cap=s.walls.support(actor)
			var h=maxf(system.target_height(id)+s.site.ground(p),cap+.16)
			if s.grenades.obstruction(Vector3(origin.x,1.38+s.site.ground(origin),origin.y),Vector3(p.x,h+.09,p.y))!=null:score-=10.
			if score>best:
				best=score
				pick=id
	return pick
