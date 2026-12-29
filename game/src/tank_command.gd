extends RefCounted
## One instance per tank. Contacts are world-space sightings. An old
## sighting can guide a search for a firing position, never a shot.
const Steel=preload("res://src/tank.gd")
enum { NONE, INFANTRY, CREW, PORT, ARMOR }
const TARGETS=["搜索","步兵","火力组","碉堡","敌车"]
const SCREEN=26.
const KEEP_BACK=78.
const SPLASH=10.6
var state="待命"
var axis=Vector2.ZERO
var front=Vector2.INF
var wing=.0
var shoulder=Vector2.INF
var sector=Vector3.INF
var advancing=false
var report=Vector3.INF
var reported=-200
var due=-1
var incoming=Vector3.INF
var main_kind=NONE
var main_point=Vector3.INF
var main_id=-1
var mg_id=-1
var mg_point=Vector3.INF
var mg_seen=-200
var contact=Vector3.INF
var contact_kind=NONE
var last_seen=-200
var blocked_since=-1
var lane=Vector2.INF
var changing=false
var reverse=false
var next_plan=0
var expire=0
var settle=0
var ready_at=-1
var watching_until=-1
var dodged=-200

func status(s,v)->String:
	var gun="无弹" if not v.reserve else TARGETS[main_kind]
	if s.tick<v.reload_at and v.reserve>0:gun+=" 装填"
	var mount="无弹" if not v.mg else ("压制" if s.tick-v.secondary<12 else "警戒")
	return "%s    主炮 %s    机枪 %s"%[state,gun,mount]

# Measure actual positions, not the destination markers. One detached
# scout cannot pull the tank through the rest of the platoon.
func survey(s,x,v):
	if axis==Vector2.ZERO:
		axis=v.at.direction_to(v.goal)
		if axis==Vector2.ZERO:axis=Vector2.from_angle(v.angle)
	if due>=0 and s.tick>=due:
		report=incoming
		reported=s.tick
		due=-1
	if s.tick-reported>46:report=Vector3.INF
	var ranks=[]
	var centers=Vector2.ZERO
	var moving=0
	var newest=s.tick-8
	for u in s.groups[v.team]:
		if u.kind!=s.Roster.INF or u.station or u.aboard or u.waiting or u.alive<=0:continue
		var pos=Vector2.ZERO
		var heads=0
		for m in u.people:
			if not s.Coordination.standing(m):continue
			pos+=m.at
			heads+=1
			if due<0 and m.fired>=0 and m.fired>newest and m.fired_at.is_finite() and s.sight.observed(m.at,m.fired_at):
				newest=m.fired
				incoming=x.p3(s,m.fired_at.snapped(Vector2(4.,4.)),1.4)
		if not heads:continue
		ranks.append(pos/heads)
		if u.mission and not u.mission.defending and u.retreat<=0.:
			centers+=u.mission.center
			moving+=1
	if newest>s.tick-8:due=s.tick+10
	advancing=moving>0
	front=Vector2.INF
	shoulder=Vector2.INF
	sector=Vector3.INF
	if ranks.is_empty():return
	ranks.sort_custom(func(a,b):return a.dot(axis)>b.dot(axis))
	front=ranks[1] if ranks.size()>1 else ranks[0]
	if wing!=.0:
		# Stay outside the projected infantry lane when following a
		# shifting front, but keep the existing hull and sight checks.
		var side=axis.orthogonal()*wing
		var edge=-INF
		for q in ranks:edge=maxf(edge,q.dot(side))
		shoulder=front+side*(edge+7.-front.dot(side))
	if advancing:sector=x.p3(s,centers/moving,1.55)

# Both weapons use the crew's own optics. A firing slit has to be
# identified by an exposed occupant before being ranked as a bunker.
func observe(s,x,v)->Vector3:
	var eye=x.p3(s,v.at,3.18)
	var prior=main_id
	var old_mg=mg_id
	main_point=Vector3.INF
	main_kind=NONE
	main_id=-1
	mg_id=-1
	var best=INF
	var best_mg=INF
	# An optical sighting beyond gun range can guide a move, never a shot.
	var distant=Vector3.INF
	if v.reserve>0:
		for enemy in x.armor:
			if enemy.team==v.team or enemy.hp<=0.:continue
			var gap=v.at.distance_to(enemy.at)
			if gap>Steel.OPTICS or gap>=best:continue
			var turret=x.p3(s,enemy.at,2.04)
			if not x.visible(s,eye,turret) or not safe_area(s,x,v,enemy.at):continue
			if gap>Steel.MAIN_SPAN:
				distant=turret
				continue
			main_point=turret
			main_kind=ARMOR
			best=gap
	for u in s.units:
		if u.team==v.team or u.alive<=0 or u.aboard or u.waiting or u.kind==s.Roster.AID:continue
		for i in range(u.front,u.people.size()):
			var m=u.people[i]
			if not s.Coordination.standing(m):continue
			var p=s.behavior.Corner.origin(s,m)
			var gap=v.at.distance_to(p)
			if gap>Steel.OPTICS or gap<1.:continue
			if gap>Steel.MAIN_SPAN:
				if not distant.is_finite() and main_kind==NONE and not s.behavior.Corner.screened(s,m,v.at):
					var candidate=x.exposed(s,m,p)
					if x.visible(s,eye,candidate):distant=candidate
				continue
			var wall=s.walls.by_slot.get(m.seat)
			var bay=wall!=null and x.bays.has(wall) and m.settled
			var automatic=m.kit in [s.Roster.SUPPORT,s.Roster.US_SUPPORT,s.Roster.AUTO]
			var active=m.fired>=0 and s.tick-m.fired<=18
			var kind=PORT if bay else (CREW if u.station or automatic else INFANTRY)
			var danger=(55. if active else .0)+(24. if automatic else .0)
			if front.is_finite():danger+=maxf(.0,46.-.55*front.distance_to(p))
			var cost=gap*.45-danger
			var gun_cost=cost-(18. if prior==m.identity else .0)
			var mg_cost=cost+gap*.32-(160. if v.burst else 26.)*float(m.identity==old_mg)
			var gun=v.reserve>0 and gap>16. and (kind>main_kind or (kind==main_kind and gun_cost<best))
			var mount=v.mg>0 and gap<=Steel.SECOND_SPAN and mg_cost<best_mg
			if not (gun or mount) or s.behavior.Corner.screened(s,m,v.at):continue
			var body=x.exposed(s,m,p)
			if not x.visible(s,eye,body):continue
			if mount:
				mg_id=m.identity
				mg_point=body
				best_mg=mg_cost
				mg_seen=s.tick
			if not gun:continue
			var mark=body
			if bay:
				mark=Vector3(wall.at.x,wall.base+wall.height(wall.at)+.36,wall.at.y)
				if not x.visible(s,eye,mark):mark=body
			if v.at.distance_to(x.flat(mark))>Steel.MAIN_SPAN or not safe_area(s,x,v,x.flat(mark)):continue
			main_point=mark
			main_id=m.identity
			main_kind=kind
			best=gun_cost
	if mg_id!=old_mg and mg_id>=0:v.burst=0
	if mg_id<0 and (not v.burst or s.tick-mg_seen>3 or not x.visible(s,eye,mg_point)):
		mg_point=Vector3.INF
		v.burst=0
	return distant

func safe_area(s,x,v,p:Vector2)->bool:
	return v.at.distance_squared_to(p)>16.*16. and not x.friends_near(s,v.team,p,SPLASH+1.,true)

# Use the same height-aware friendly lane test as the infantry. A high
# shot may pass over a crouched teammate, but not through one uphill.
func clear_lane(s,x,v,a:Vector3,b:Vector3)->bool:
	var end=x.flat(b)
	return s.Assault.Command.clear_lane(s,v,null,x.flat(a),a.y,end,b.y-s.site.ground(end))

# Estimate the *settled* weapon at a candidate pose, including the
# turret offset. The live shot is still checked again with suspension
# and recoil. A clear periscope alone cannot end a move.
func open(s,x,v,at:Vector2,yaw:float,point:Vector3,after_smoke=false)->bool:
	var target=x.flat(point)
	var d=at.distance_to(target)
	if d>Steel.MAIN_SPAN or d<1.:return false
	var eye=x.p3(s,at,3.18)
	if not after_smoke and s.sight.smoke_limit(at,target)<1.:return false
	if s.grenades.obstruction(eye,point)!=null:return false
	if v.reserve<=0:return d<=Steel.SECOND_SPAN
	var base=Transform3D(Basis(Vector3.UP,-yaw),x.p3(s,at,Steel.RIDE))
	var center=base*Steel.RING
	var azimuth=x.flat(center).angle_to_point(target)
	var ring=Transform3D(Basis(Vector3.UP,-azimuth),center)
	var hinge=ring*Steel.TRUNNION
	var pitch=atan2(point.y-hinge.y+.44,x.flat(hinge).distance_to(target))
	if pitch<-.17 or pitch>.39:return false
	var tip=ring*Steel.barrel(pitch,.0)*Steel.gun_tip(v.team)
	if not after_smoke and s.sight.smoke_limit(x.flat(tip),target)<1.:return false
	return s.grenades.obstruction(center,tip)==null and s.grenades.obstruction(tip,point)==null and clear_lane(s,x,v,tip,point)

# The whole hull must be able to turn, drive to the new position and
# brake there. Recheck moving people at the next step, even on a route
# that was clear when selected.
func hull_clear(s,x,v,p:Vector2,yaw:float,planning=false)->bool:
	if not x.room(s,v,p,yaw):return false
	for other in x.armor:
		if planning and other.team!=v.team:continue
		if other!=v and p.distance_squared_to(other.at)<30.25:return false
	var along=Vector2.from_angle(yaw)
	for u in s.units:
		if u.aboard or u.waiting or (planning and u.team!=v.team):continue
		for m in u.people:
			if m.lost or m.at.distance_squared_to(p)>14.:continue
			var d=m.at-p
			if absf(d.dot(along))<3.05 and absf(d.cross(along))<1.87:return false
	return true

func reachable(s,x,v,p:Vector2,yaw:float)->bool:
	var steps=maxi(1,ceili(absf(angle_difference(v.angle,yaw))/.16))
	for i in range(1,steps+1):
		if not hull_clear(s,x,v,v.at,lerp_angle(v.angle,yaw,float(i)/steps),true):return false
	steps=ceili(v.at.distance_to(p)/1.2)
	for i in range(1,steps+1):
		if not hull_clear(s,x,v,v.at.lerp(p,float(i)/steps),yaw,true):return false
	return true

func plan(s,x,v,focus:Vector3,shift:bool):
	next_plan=s.tick+14
	var best=INF
	var target=Vector2.INF
	var backing=false
	var toward=v.at.direction_to(x.flat(focus)) if shift else axis
	if not shift and advancing:
		var follow=shoulder if shoulder.is_finite() else front
		toward=axis.lerp(v.at.direction_to(follow),.6).normalized()
	var limit=maxf(.0,(front-v.at).dot(axis)-SCREEN) if front.is_finite() else INF
	if not advancing and front.is_finite():limit=minf(6.,limit)
	if not shift and not advancing:limit=minf(limit,(v.goal-v.at).dot(axis))
	# After a hit in smoke, consider one short displacement while the
	# crew reloads. A clear lane outranks one that may open later.
	var displace=shift and contact_kind>=PORT and v.hit>dodged and s.tick-v.hit<35
	var old_range=v.at.distance_to(x.flat(focus))
	var floor_range=minf(old_range,KEEP_BACK)
	var steps=[.78,-.78,1.24,-1.24,1.59,-1.59,2.18,-2.18,.32,-.32] if shift else [.0,.38,-.38,.76,-.76]
	for radius in ([5.,10.,16.,24.] if shift else [14.,9.,5.]):
		if shift and radius>best:break
		for offset in steps:
			var dir=toward.rotated(offset)
			var run=radius if shift else minf(radius,limit)
			var depth=dir.dot(axis)*run
			if depth>limit+.01 or (not shift and depth<2.):continue
			var p=v.at+dir*run
			var gap=p.distance_to(x.flat(focus))
			if gap<floor_range-.05:continue
			var back=absf(angle_difference(v.angle,dir.angle()))>PI*.5 and shift
			var yaw=dir.angle()+(PI if back else .0)
			var cost=absf(angle_difference(v.angle,yaw))*2.5+(.7 if back else .0)
			if shoulder.is_finite():
				var inside=(shoulder-p).dot(axis.orthogonal())*wing
				cost+=maxf(.0,inside)*(.46 if shift else .93)
			if shift:
				cost+=run+absf(depth)*.38
				if v.reserve==0 and gap>Steel.SECOND_SPAN:continue
				if cost>=best:continue
				if not open(s,x,v,p,yaw,focus):
					if not displace or run>10. or absf(offset)<.7:continue
					cost+=32.
					if cost>=best or not open(s,x,v,p,yaw,focus,true):continue
			else:
				cost-=depth
				if cost>=best:continue
			if not reachable(s,x,v,p,yaw):continue
			best=cost
			target=p
			backing=back
	if not target.is_finite():return
	if displace:dodged=v.hit
	lane=target
	reverse=backing
	changing=shift
	expire=s.tick+150

func halt(s):
	if lane.is_finite():
		lane=Vector2.INF
		changing=false
		settle=s.tick+13

func decide(s,x,v):
	if axis==Vector2.ZERO or (s.tick+v.team)%6==0:survey(s,x,v)
	var distant=observe(s,x,v)
	if v.reserve<=0 and v.mg<=0:
		halt(s)
		state="弹药耗尽"
		contact=Vector3.INF
		contact_kind=NONE
		move(s,x,v)
		return
	if ready_at<0:ready_at=s.tick+7
	# When the contact vanishes into smoke, do not follow the hidden
	# actor. Discard the bearing when that patch is visible and empty.
	var lost=contact_kind>main_kind and s.tick-last_seen<85 and not open(s,x,v,v.at,v.angle,contact)
	if not lost:
		contact=main_point
		contact_kind=main_kind
		if main_kind!=NONE:last_seen=s.tick
		elif mg_id>=0:
			contact=mg_point
			contact_kind=INFANTRY
			last_seen=s.tick
	var focus=contact if contact.is_finite() else distant
	if not focus.is_finite():focus=report if report.is_finite() else sector
	# A distant objective is a direction of advance. A search for a firing
	# lane cannot close a gap larger than the displacement radius. Follow
	# the friendly screen until the crew can actually reach the bearing.
	var closing=advancing and focus.is_finite() and v.at.distance_to(x.flat(focus))>Steel.MAIN_SPAN
	var obstructed=focus.is_finite() and not closing and (lost or v.masked>=6 or not open(s,x,v,v.at,v.angle,focus))
	if obstructed:
		if blocked_since<0:blocked_since=s.tick
	else:blocked_since=-1
	# Give the turret time to identify a more important target. The
	# roof gun still works while the main armament is held in reserve.
	var waiting=lost and (s.tick-last_seen<36 or changing)
	if waiting or (main_kind<PORT and s.tick<ready_at):
		main_kind=NONE
		main_point=Vector3.INF
	var covering=main_kind!=NONE or mg_id>=0
	var isolated=not front.is_finite()
	if covering and not obstructed and (not isolated or v.reserve>0):
		watching_until=s.tick+19
	var follow=advancing and (front-v.at).dot(axis)>SCREEN+22.
	if follow and sector.is_finite():
		follow=v.at.distance_to(x.flat(sector))>KEEP_BACK+12.
	# When the supported line outgrows the roof gun's reach, close one
	# bound between rounds if doing so does not abandon an armor duel.
	var catching_up=follow and main_kind<PORT and mg_id<0 and s.tick+35<v.reload_at and contact.is_finite() and v.at.distance_to(x.flat(contact))>Steel.SECOND_SPAN+8.
	var watch=s.tick<watching_until and not catching_up
	if lane.is_finite():
		var arrived=v.at.distance_to(lane)<.65 or s.tick>=expire
		var regained=changing and not obstructed
		var close=not isolated and (front-v.at).dot(axis)<SCREEN and (lane-v.at).dot(axis)>.1
		if arrived or regained or close or (not changing and (watch or obstructed)):halt(s)
	if not lane.is_finite() and s.tick>=next_plan and s.tick>=settle and v.speed<.4:
		if obstructed and s.tick-blocked_since>=(4 if v.masked>=3 else 10):
			plan(s,x,v,focus,true)
		elif not obstructed and not watch and (follow or (isolated and (v.goal-v.at).dot(axis)>2.)):
			plan(s,x,v,sector if sector.is_finite() else x.p3(s,v.goal+axis*KEEP_BACK,1.5),false)
	state="换位寻敌" if changing else ("跟进支援" if lane.is_finite() else ("观察射界" if obstructed else "远程掩护"))
	move(s,x,v)

func move(s,x,v):
	var pace=.0
	if lane.is_finite():
		var yaw=v.at.angle_to_point(lane)+(PI if reverse else .0)
		var turn=rotate_toward(v.angle,yaw,.049)
		if hull_clear(s,x,v,v.at,turn):
			v.angle=turn
			if absf(angle_difference(turn,yaw))<.18:
				pace=minf(2.65 if reverse else 4.35,sqrt(maxf(.0,5.*(v.at.distance_to(lane)-.42))))
		else:halt(s)
	v.spin+=angle_difference(v.last_angle,v.angle)
	v.speed=move_toward(v.speed,pace,.35 if pace<v.speed else .155)
	if v.speed<=.0:return
	var step=v.speed*s.STEP*(-1. if reverse else 1.)
	var dest=v.at+Vector2.from_angle(v.angle)*step
	if hull_clear(s,x,v,dest,v.angle):
		v.at=dest
		v.travel+=step
	else:
		v.speed=.0
		halt(s)
