extends RefCounted
## A member can take part in only one job. Troopers store job numbers, never
## owning references, so failed assignments and new matches release cleanly.
const Buddy=preload("res://src/buddy_aid.gd")
const Evac=preload("res://src/evacuation.gd")
const MEET=0
const UP=1
const CARRY=2
const DOWN=3
const TEND=4
const GRIP=5
const PULL=6
const SET_DOWN=7
const LABEL=["赶往伤员","抬起担架","担架转运","放下担架","就地急救","俯身扶起","后退拖行","放稳伤员"]
const END=1.61
class Job:
	var id=0
	var host
	var patient
	var squad
	var crew=[]
	var phase=0
	var since=0
	var created=0
	var bed=false
	var transferred=false
	var lowering_alone=false
	var delivered=false
	var mobile=false
	var buddy=false
	var center=Vector2.ZERO
	var previous=Vector2.ZERO
	var destination=Vector2.INF
	var drag=null
	var source=Vector2.INF
	var reconsidered=false
	var axis=Vector2.RIGHT
	var lift=0.
	var old_lift=0.
	var waiting=0
	var prepared=0
	var turning=false
	var searching=false
	func title():
		if mobile:return "就近包扎" if phase==TEND else "靠近轻伤员"
		if buddy:
			if phase==TEND:return "掩体后照护，等待医疗兵" if delivered else "照护伤员，等待医疗兵"
			if phase==MEET:return "接近伤员，准备拖救" if drag else "靠近战友，准备救护"
			if phase==GRIP:return "扶住伤员，准备后撤"
		if phase==TEND and delivered:return "转移后急救"
		if searching:return "寻找后方掩体"
		if phase==PULL:return "改道拖行" if turning or waiting>=3 else "拖向后方掩体"
		if phase==SET_DOWN:return "掩体后放稳"
		return LABEL[phase]
var jobs=[]
var lanes=[]
var yields=0
var serial=1
var pulls=[0,0]
var secured=[0,0]
var lifts=[0,0]
var deliveries=[0,0]
var saves=[0,0]
var singles=[0,0]
var relays=[0,0]
var broken=[0,0]
var handovers=[0,0]

func available(m):
	return not m.vault and not m.lost and m.wounded<=0. and m.down<.05

func free_member(m):
	m.job=0
	m.hand=0
	m.on_bed=false
	m.dragged=false
	m.job_height=0.
	m.helping=false
	m.treated=false
	m.attended=false
	m.assigned_medic=false
	m.detour.clear()

func end_job(s,j):
	if j.patient.bleeding and j.patient.bandage_job==j.id:s.Injury.interrupt(j.patient)
	for m in j.crew:
		if m.job==j.id:free_member(m)
	if j.patient.job==j.id:free_member(j.patient)
	if j.buddy:
		if j.squad.buddy_job==j.id:j.squad.buddy_job=0
		j.squad.aid_after=s.tick+4
	else:
		j.squad.medwork=maxi(0,j.squad.medwork-1)
		j.squad.decision=s.tick+6
	if j.squad.kind==2 and j.squad.medwork==0 and j.squad.auto:
		# The crew may have gone well past its old route. Only reset the
		# virtual anchor. Walking members retain their physical positions.
		var u=j.squad
		u.care=false
		u.link.patient=-1
		u.path.clear()
		u.pos=s.nearest(u.visible_center(1.))
		u.dest=u.pos
		u.decision=s.tick
		u.order="返回队后"
	jobs.erase(j)

func cancel(s,u):
	for k in range(jobs.size()-1,-1,-1):
		var j=jobs[k]
		if j.squad==u:end_job(s,j)
	u.aid_after=s.tick+14

func phase(s,j,p):
	if j.phase==TEND and p!=TEND and j.patient.bleeding:s.Injury.interrupt(j.patient)
	j.phase=p
	j.since=s.tick
	j.prepared=0

func solo(s,j):
	j.bed=false
	j.lift=0.
	j.patient.on_bed=false
	j.patient.dragged=false
	j.drag=null
	j.patient.job_height=0.
	if j.crew.size()>1:
		if j.crew[0].at.distance_squared_to(j.center)>j.crew[1].at.distance_squared_to(j.center):j.crew.reverse()
		free_member(j.crew.pop_back())
	if not j.crew.is_empty():
		var m=j.crew[0]
		m.hand=1
		m.job_height=.0
		m.job_spot=bedside(s,j.center,m.at,j.source)
	singles[j.squad.team]+=1
	phase(s,j,MEET)

func bedside(s,p:Vector2,q:Vector2,source=Vector2.INF)->Vector2:
	var offset=q-p
	if offset.length_squared()<.04:offset=Vector2.DOWN
	var best=p
	var score=-INF
	for rot in [.0,.78,-.78,1.57,-1.57,PI]:
		var place=p+offset.normalized().rotated(rot)*1.12
		if not Evac.clear(s,p,place) or Evac.blast_zone(s,place):continue
		var value=3.*Evac.protection(s,place,source,.85)-absf(rot)
		if value>score:
			score=value
			best=place
	return best

func best_helper(s,u,place:Vector2,skip,urgent=false):
	var cost=INF
	var chosen=null
	for m in u.people:
		if m==skip or m.job!=0 or m.farewell_until>s.tick or not available(m):continue
		var d=m.at.distance_squared_to(place)
		if d>=19.*19.:continue
		if u.kind==s.Roster.AID:d=sqrt(d)+s.AidFollow.approach_cost(s,m,place,urgent)
		if d<cost and s.sight.clear(m.at,place):
			cost=d
			chosen=m
	return chosen

func open_span(s,first:Vector2,last:Vector2,dir:Vector2)->bool:
	var a=first-dir*END
	var b=last+dir*END
	if not s.sight.clear(a,b):return false
	var count=ceili(a.distance_to(b)/.66)
	for i in count+1:
		var p=a.lerp(b,float(i)/maxi(1,count))
		if not s.valid(p):return false
	return true

func request_drag(s,j,helper,source:Vector2)->bool:
	j.source=source
	j.destination=Vector2.INF
	j.drag=Evac.plan(s,j,helper,source,null,Buddy.MAX_HAUL if j.buddy else Evac.MAX_PATH)
	j.searching=not j.drag and source.is_finite() and not Evac.sheltered(s,j.center,source)
	if not j.drag:return false
	j.destination=j.drag.at(j.drag.length)
	j.crew=[helper]
	helper.job_spot=j.drag.at(Evac.GAP)
	return true

func pick(s,u,host,patient,volunteer=null):
	if patient.lost or patient.wounded<=0. or (patient.job and (u.kind!=s.Roster.AID or not local_job(patient))):return false
	var j=Job.new()
	j.id=serial
	j.created=s.tick
	j.since=s.tick
	j.squad=u
	j.host=host
	j.patient=patient
	j.center=patient.at
	j.previous=j.center
	var d=u.pos.distance_to(j.center)
	# A lone medic can pull an exposed patient. Already protected patients
	# stay where they are. Reserve the longer stretcher trip for quiet ground.
	if u.kind==s.Roster.INF and u==host:
		if u.buddy_job:return false
		var helper=volunteer if volunteer else Buddy.choose(s,u,patient)
		if not helper:return false
		j.buddy=true
		if not request_drag(s,j,helper,Buddy.source(s,helper,patient)):
			if j.searching or Evac.blast_zone(s,j.center):return false
			j.crew=[helper]
	elif u.kind==s.Roster.AID:
		var helper=best_helper(s,u,j.center,null,patient.wounded<=6.)
		if not helper:return false
		request_drag(s,j,helper,Evac.direction(s,host,patient))
	# The stretcher has a separate route for quiet ground only.
	if u.kind==2 and not j.source.is_finite() and u!=host and d>=4. and u.alive>=2:
		var home=j.center.direction_to(u.pos)
		# Test the whole bed, including the helper at each end. If a new
		# roadside object blocks the route, try a shorter arc towards home.
		for offset in [.0,.48,-.48,.92,-.92]:
			j.axis=home.rotated(offset)
			var length=minf(8.6 if offset==.0 else 5.3,d-.7)
			var stop=j.center+j.axis*length
			if not open_span(s,j.center,stop,j.axis) or Evac.blast_zone(s,stop):continue
			if not Evac.clear(s,j.center-j.axis*END,stop+j.axis*END):continue
			var back=best_helper(s,u,j.center-j.axis*END,null)
			var front=best_helper(s,u,j.center+j.axis*END,back)
			if front and back:
				j.destination=stop
				j.drag=null
				j.crew=[back,front]
				j.bed=true
				back.job_spot=j.center-j.axis*END
				front.job_spot=j.center+j.axis*END
				break
	if not j.bed and not j.drag:
		var m=j.crew[0] if j.buddy else best_helper(s,u,j.center,null,patient.wounded<=6.)
		if m==null:return false
		j.crew=[m]
		if j.buddy:
			m.job_spot=bedside(s,j.center,m.at,j.source)
		else:solo(s,j)
	# Check the approach before consuming a post or either job slot.
	var approach=PackedVector2Array()
	if j.buddy:
		var rescuer=j.crew[0]
		approach=s.AidFollow.route(s,rescuer.at,rescuer.job_spot)
		if approach.is_empty():return false
		var walk=.0
		var last=rescuer.at
		for next in approach:
			walk+=last.distance_to(next)
			last=next
		if walk>Buddy.RANGE+3.:return false
	for m in j.crew:
		m.job=j.id
		m.hand=1
		m.job_face=(j.center-m.at).angle()
		m.detour.clear()
		m.hesitate=0
		s.behavior.release(m)
		if j.buddy:
			m.mind.exchange.cancel(m)
			m.mind.terrain.cancel(m)
			m.sense.clear_assignment()
			u.element.guards.erase(m.identity)
			if approach.size()>1:m.detour=approach
		elif u.kind==s.Roster.AID:
			var legs=s.AidFollow.route(s,m.at,m.job_spot)
			if legs.size()>1:m.detour=legs
		s.contact_system.release(m,s.tick+3)
	patient.assigned_medic=u.kind==2
	patient.job=j.id
	patient.job_spot=j.center
	patient.job_face=patient.heading
	# One rifleman is occupied, not his whole platoon or squad.
	if j.buddy:u.buddy_job=j.id
	else:u.medwork+=1
	if u.kind==2 and u.auto:
		u.care=true
		u.path.clear()
		u.order="赶往救护"
	serial+=1
	jobs.append(j)
	return true

func local_job(patient):
	if not patient.job or patient.assigned_medic:return null
	for j in jobs:
		if j.id!=patient.job or j.patient!=patient:continue
		# A medic must never detach a body while the rescuer has a grip.
		if j.phase in [GRIP,PULL,SET_DOWN]:return null
		return j
	return null

func assign(s,u):
	if s.injuries[u.team]==0 or u.aboard or u.waiting or u.alive==0 or u.entrench>0. or u.retreat>0. or u.aid_after>s.tick:return
	if u.kind==s.Roster.INF:
		if not u.auto or not u.hurt or u.buddy_job or u.medwork or u.stance!=s.Pose.FREE:return
		if u.order in ["撤回","重整"] or (u.mission and u.mission.direct):return
		u.aid_after=s.tick+5
		var bids=[]
		for p in u.people:
			if p.job or p.lost or p.wounded<=0. or p.wounded>15.26 or not s.Response.support_lost(p,true):continue
			var helper=Buddy.choose(s,u,p)
			if helper:bids.append([p.wounded+.16*p.at.distance_to(helper.at),p,helper])
		bids.sort_custom(func(a,b):return a[0]<b[0] if a[0]!=b[0] else a[1].identity<b[1].identity)
		for bid in bids:
			if pick(s,u,u,bid[1],bid[2]):break
		return
	if not u.path.is_empty() and (u.kind!=2 or not u.auto):return
	if u.kind!=2 and (u.hurt==0 or u.medwork>=1):return
	if u.medwork>=2:return
	if u.kind==2 and s.tick%4!=u.id%4 and u.hurt<=0:return
	var score=-INF
	var owner=null
	var candidate=null
	for other in s.units if u.kind==2 else [u]:
		if other.team!=u.team or other.hurt==0 or other.aboard:continue
		for patient in other.people:
			if patient.lost or patient.wounded<=0. or not s.Response.support_lost(patient,true):continue
			if patient.job!=0 and (u.kind!=s.Roster.AID or not local_job(patient)):continue
			var d=patient.at.distance_squared_to(u.pos)
			if u.kind==2:
				var helper=best_helper(s,u,patient.at,null,patient.wounded<=6.)
				if helper==null:continue
				d=patient.at.distance_squared_to(helper.at)
				# Keep a present helper until the medic can actually take over.
				var old=local_job(patient)
				if old and old.buddy and d>3.*3. and (old.phase==TEND or old.crew[0].at.distance_squared_to(patient.at)<d):continue
				if d>256. and patient.wounded>10. and u.medwork==0:continue
			elif d>115.:continue
			# Allow the dedicated team to claim a casualty before local aid.
			if u.kind!=2 and patient.wounded>15.26:continue
			var rate=16.-patient.wounded+.55*(1.-patient.hp)-.009*d
			if rate>score and (u.kind==2 or s.sight.clear(u.pos,patient.at)):
				owner=other
				candidate=patient
				score=rate
	if candidate!=null:
		# Do not strand an exposed casualty in a buddy's unfinished job.
		# The new claim is committed before the previous helper is released.
		var old=local_job(candidate)
		if pick(s,u,owner,candidate) and old:
			candidate.attended=false
			end_job(s,old)
			handovers[u.team]+=1

func position_pair(j):
	for k in 2:
		var m=j.crew[k]
		m.job_spot=j.center+j.axis*((2*k-1)*END)
		m.job_face=j.axis.angle()
		m.hand=2
		m.job_height=j.lift
	j.patient.job_spot=j.center
	j.patient.job_face=j.axis.angle()
	j.patient.job_height=j.lift
	j.patient.on_bed=true

func blocked(s,j,next:Vector2):
	return not s.sight.clear(j.center,next+j.axis*END)

# Only the route parameter advances. The rescuer backs along the same
# curve a fixed distance ahead. Both positions count in subsequent tests.
func coupled(j):
	var m=j.crew[0]
	var p=j.patient
	j.center=j.drag.at(j.drag.walked)
	m.job_spot=j.drag.at(j.drag.walked+Evac.GAP)
	j.axis=j.center.direction_to(m.job_spot)
	m.job_face=(-j.axis).angle()
	m.hand=3
	m.job_height=j.lift
	p.job_spot=j.center
	p.job_face=j.axis.angle() if p.impact_pose.w>.75 else (-j.axis).angle()
	p.dragged=true
	p.job_height=j.lift

# A new route always starts under the casualty, preserving the original
# pickup point and rear direction. Keep a grip while the medic turns.
func redirect(s,j,source:Vector2):
	var m=j.crew[0]
	var route=Evac.plan(s,j,m,source,j.drag,Buddy.MAX_HAUL if j.buddy else Evac.MAX_PATH)
	# Never abandon a held casualty if the only way out of a newly
	# blocked lane is now longer than the original short-haul budget.
	if not route and j.buddy and j.waiting>=9:route=Evac.plan(s,j,m,source,j.drag)
	if route==null:return false
	j.drag=route
	j.source=source
	j.destination=route.points[-2]
	j.waiting=0
	j.lift=1.
	j.turning=true
	phase(s,j,PULL)
	return true

func new_fire(s,j,m)->Vector2:
	# Retain the last observed threat while moving through a blind spot.
	# Do not aim the evacuation at an unseen opponent across the map.
	if m.notice_until>s.tick and m.notice_origin.is_finite() and m.notice_origin.distance_squared_to(j.center)>1.:
		return m.notice_origin
	# A fleeting shot from the flank can invalidate every reachable stop.
	# Once that warning has expired, ask the closest squad in contact for
	# a current bearing. Do not discard a real threat just because we wait.
	if j.waiting>=9 and j.waiting%9==0 and s.tick>=m.notice_until+9:
		var contact=m.mind.bearing(m,s.tick)
		if contact.is_finite() and contact.distance_squared_to(j.center)>1.:return contact
		if j.buddy:return j.source
		# Ask a member close enough to reply. Use the report only to
		# orient the drag, never to aim or to authorise an unsafe drop.
		for u in s.groups[j.squad.team]:
			if u.aboard or u.kind!=s.Roster.INF or not u.link.other.is_finite() or u.link.other.distance_squared_to(j.center)<=1.:continue
			for buddy in u.people:
				if not s.Coordination.standing(buddy) or buddy.pressure.pinned:continue
				if buddy.at.distance_squared_to(m.at)>s.Tactics.REPORT_RANGE**2 or not s.sight.clear(m.at,buddy.at):continue
				if buddy.rival_pos.is_finite():return buddy.rival_pos
				if s.Mind.can_look(s,buddy,buddy.at,u.link.other) and s.sight.clear(buddy.at,u.link.other):return u.link.other
	return j.source

func ready_to_lower(s,j,source:Vector2)->bool:
	var p=j.patient.at
	var m=j.crew[0]
	if p.distance_squared_to(j.destination)>.012 or m.at.distance_squared_to(j.drag.points[-1])>.09:return false
	if not j.drag.behind(p) or not Evac.sheltered(s,p,source):return false
	if not Evac.screened(s,m.at,source,.82) or Evac.blast_zone(s,m.at):return false
	return Evac.clear(s,p,m.at) and Evac.free_place(s,j,m,p) and Evac.free_place(s,j,m,m.at)

func drag_step(s,j,elapsed:int):
	var m=j.crew[0]
	var path=j.drag
	var source=new_fire(s,j,m)
	if source!=j.source:
		j.source=source
		path.threat=source
	if j.phase==GRIP:
		j.lift=smoothstep(1.,9.,float(elapsed))
		if elapsed>=9:
			pulls[j.squad.team]+=1
			phase(s,j,PULL)
	elif j.phase==PULL:
		if j.turning:
			var grip=path.at(Evac.GAP)
			if m.at.distance_squared_to(grip)>.012:
				var a=j.center.direction_to(m.at).angle()
				var b=j.center.direction_to(grip).angle()
				var pivot=j.center+Vector2.from_angle(rotate_toward(a,b,.16))*Evac.GAP
				if Evac.clear(s,m.at,pivot) and Evac.clear(s,j.center,pivot):
					m.job_spot=pivot
					m.job_face=(j.center-pivot).angle()
					return
				j.waiting+=1
				if j.waiting%7==0:redirect(s,j,source)
				return
			j.turning=false
		var remain=path.length-path.walked
		var amount=.186*lerpf(.5,1.,smoothstep(.0,4.,elapsed))*lerpf(.52,1.,smoothstep(.0,.63,remain))
		var next=minf(path.walked+amount,path.length)
		var ahead=path.at(next+Evac.GAP)
		var blocked=m.at.distance_squared_to(m.job_spot)>.12
		blocked=blocked or not Evac.clear(s,j.center,path.at(next)) or not Evac.clear(s,m.at,ahead) or not Evac.clear(s,path.at(next),ahead)
		blocked=blocked or Evac.blast_zone(s,ahead) or Evac.blast_zone(s,path.at(next))
		# Re-check reservations and the incoming angle on the way. A soldier
		# or a fresh grenade may have invalidated the originally safe stop.
		if not path.covered_pair(s,j.destination,path.points[-1]) or ((s.tick%7==j.id%7 or remain<.2 or j.waiting>0) and not path.usable(s,j,m)):
			blocked=true
			j.waiting=maxi(j.waiting,2)
		if blocked:
			j.waiting+=1
			if j.waiting==3 or j.waiting%9==0:redirect(s,j,source)
			return
		if remain<=.0001:
			# The medic crosses the wall first. Wait for the actual patient,
			# not just the leader or a route counter, to be screened as well.
			if ready_to_lower(s,j,source):
				j.source=source
				j.waiting=0
				phase(s,j,SET_DOWN)
			else:
				j.waiting+=1
				if j.waiting%6==0:redirect(s,j,source)
			return
		path.walked=next
		j.waiting=0
	elif j.phase==SET_DOWN:
		if not ready_to_lower(s,j,source):
			j.lift=1.
			phase(s,j,PULL)
			redirect(s,j,source)
			return
		j.lift=1.-smoothstep(.0,7.,float(elapsed))
		if elapsed>=7:
			j.delivered=true
			secured[j.squad.team]+=1
			j.transferred=true
			# The approach timer does not consume the treatment window.
			j.created=s.tick
			solo(s,j)
			m.job_spot=m.at
			phase(s,j,TEND)
			return
	coupled(j)

func update(s,j):
	var u=j.squad
	var p=j.patient
	if j.mobile:
		p.attended=false
		p.treated=false
	var invalid=not mobile_safe(s,j.host,p) if j.mobile else p.wounded<=0.
	if p.lost or invalid or u.aboard or u.waiting or u.retreat>0. or u.entrench>0. or (not u.path.is_empty() and not u.auto) or not s.units.has(u) or not s.units.has(j.host):
		end_job(s,j)
		return
	j.previous=j.center
	j.old_lift=j.lift
	for k in range(j.crew.size()-1,-1,-1):
		var m=j.crew[k]
		if not available(m):
			free_member(m)
			j.crew.remove_at(k)
	if j.crew.is_empty() or (s.tick-j.created>184 and j.phase not in [GRIP,PULL,SET_DOWN]):
		broken[u.team]+=1
		end_job(s,j)
		return
	if j.bed and j.crew.size()<2:
		if not j.lowering_alone:
			relays[u.team]+=1
			j.lowering_alone=true
			phase(s,j,DOWN)
		j.lift=maxf(0.,j.lift-.16)
		j.patient.job_height=j.lift
		j.crew[0].job_height=j.lift
		if j.lift<=0.:solo(s,j)
		return
	var elapsed=s.tick-j.since
	if j.phase in [GRIP,PULL,SET_DOWN]:
		drag_step(s,j,elapsed)
	elif j.phase==MEET:
		# A volunteer can still break off before gripping a casualty.
		# A dedicated team or another witness can then take over.
		if j.buddy and (j.crew[0].pressure.pinned or j.crew[0].avoiding() or j.crew[0].escape or (elapsed>58 and not j.transferred)):
			end_job(s,j)
			return
		var here=true
		for m in j.crew:
			m.job_face=(j.center-m.at).angle()
			if m.at.distance_squared_to(m.job_spot)>.10 or not Evac.clear(s,m.at,p.at):here=false
		if not here:j.prepared=0
		if here:
			# Kneel and reach during the last two ticks of settling. Credit
			# that time only if the medic stays at the same pickup point.
			# Do not rotate, lift, heal or move a falling patient.
			if not j.mobile and p.down<1.:
				if j.drag and p.down>=.8:j.prepared=mini(2,j.prepared+1)
				return
			# Check the actual pickup point again after the approach. A
			# casualty can be screened, or a new threat can arrive meanwhile.
			if (j.buddy or u.kind==s.Roster.AID) and not j.mobile and not j.bed and not j.transferred:
				var helper=j.crew[0]
				var source=Buddy.source(s,helper,p) if j.buddy else Evac.direction(s,j.host,p)
				if not source.is_finite():source=j.source
				# Impact inertia can change the pickup point while the helper
				# is approaching. Never snap a fallen body to an old plan.
				var moved=j.center.distance_squared_to(p.at)>.0001
				if moved:
					j.center=p.at
					j.previous=j.center
				var invalid_site=j.drag and (moved or not j.drag.usable(s,j,helper) or not Evac.sheltered(s,j.destination,source))
				if j.searching or invalid_site or (not j.drag and source.is_finite() and not Evac.sheltered(s,j.center,source)):
					if j.searching and s.tick%9!=j.id%9:return
					if request_drag(s,j,helper,source):
						phase(s,j,MEET)
						return
					if j.searching:
						if j.buddy:end_job(s,j)
						return
			if j.drag:
				var ready=j.prepared
				phase(s,j,GRIP)
				j.since-=ready
				coupled(j)
				s.events.append(["cloth",p.at,.9])
			elif j.bed:
				lifts[u.team]+=1
				phase(s,j,UP)
				position_pair(j)
			else:phase(s,j,TEND)
		elif elapsed>58:
			if j.bed or j.drag:
				j.searching=j.drag!=null
				solo(s,j)
			else:end_job(s,j)
	elif j.phase==UP:
		j.lift=smoothstep(.0,9.,float(elapsed))
		if elapsed>=9:phase(s,j,CARRY)
		position_pair(j)
	elif j.phase==CARRY:
		var next=j.center.move_toward(j.destination,.235)
		if blocked(s,j,next):
			j.waiting+=1
			if j.waiting>=7:phase(s,j,DOWN)
		else:
			j.center=next
			j.waiting=0
			if next==j.destination:
				j.delivered=true
				deliveries[u.team]+=1
				phase(s,j,DOWN)
		position_pair(j)
	elif j.phase==DOWN:
		j.lift=1.-smoothstep(.0,8.,float(elapsed))
		position_pair(j)
		if elapsed>=8:
			j.transferred=true
			p.wounded=maxf(5.,p.wounded)
			solo(s,j)
	elif j.phase==TEND:
		var medic=j.crew[0]
		# A new grenade or a shot at the medic can invalidate a previously
		# protected treatment position. Only re-route once per rescue.
		if (u.kind==s.Roster.AID or j.buddy) and not j.mobile and not j.reconsidered:
			var danger=Vector2.INF
			if medic.notice_until>s.tick and medic.notice_origin.is_finite() and (j.buddy or medic.hit_tick>=j.since):
				danger=medic.notice_origin
			if Evac.blast_zone(s,p.at):
				for g in s.grenades.live:
					if g.warned and g.flat().distance_to(p.at)<s.Grenades.RADIUS:
						danger=g.flat()
						break
			if danger.is_finite():
				j.reconsidered=true
				if request_drag(s,j,medic,danger) or j.searching:
					if j.buddy and j.searching:
						end_job(s,j)
						return
					j.transferred=false
					j.delivered=false
					phase(s,j,MEET)
					return
		if medic.at.distance_squared_to(p.at)<2.33 and Evac.clear(s,medic.at,p.at):
			p.attended=true
			s.Reactions.together(s,medic,p)
			p.treated=u.kind==2
			if p.treated:
				if medic.hit_tick+3>=s.tick or medic.avoiding():
					s.Injury.interrupt(p)
				else:s.Injury.dress(p,j.id,s.tick)
			medic.job_face=(p.at-medic.at).angle()
		else:
			medic.job_spot=bedside(s,j.center,medic.at,j.source)
			phase(s,j,MEET)

static func lane_axis(j,p:Vector2)->Vector2:
	return j.center+j.axis*clampf((p-j.center).dot(j.axis),-1.95,3.55)

func make_room(s,m,desired:Vector2)->Vector2:
	for j in lanes:
		if m.at.distance_squared_to(j.center)>43.:continue
		var spine=lane_axis(j,desired)
		if desired.distance_squared_to(spine)>2.43:continue
		var side=j.axis.orthogonal()
		var sign0=1. if side.dot(m.at-j.center)>0. else -1.
		var q=spine+side*sign0*1.72
		# A grid cell can straddle a low wall. Only give up a firing
		# position if the whole sidestep clears the casualty lane.
		if m.at.distance_squared_to(q)<19. and s.walls.clear_leg(s,m.at,q):
			if not m.yielding:yields+=1
			m.yielding=true
			return q
	m.yielding=false
	return desired

func mobile_safe(s,host,p)->bool:
	return p.bleeding and available(p) and not p.helping and not p.avoiding() and not p.cast and p.notice_until<=s.tick and p.hit_tick+9<s.tick and not host.aboard and not host.waiting and host.retreat<=0. and host.path.is_empty() and s.injuries[host.team]==0 and not Evac.blast_zone(s,p.at)

# Walking wounded keep their place. Only a free medic close by and with a
# clear path can tend them. Any downed casualty pre-empts this work.
func dress_nearby(s,u):
	if u.medwork or not u.auto or u.aboard or u.waiting or u.retreat>0. or u.entrench>0. or u.aid_after>s.tick:return
	for host in s.units:
		if host.team!=u.team:continue
		for p in host.people:
			if not p.bleeding or p.job or p.speed>.15 or not mobile_safe(s,host,p):continue
			var medic=best_helper(s,u,p.at,p)
			if not medic or medic.at.distance_squared_to(p.at)>6.*6. or medic.notice_until>s.tick:continue
			var j=Job.new()
			j.mobile=true
			j.id=serial
			serial+=1
			j.created=s.tick
			j.squad=u
			j.host=host
			j.patient=p
			j.center=p.at
			j.crew=[medic]
			s.behavior.release(medic)
			medic.detour.clear()
			medic.job_spot=bedside(s,p.at,medic.at)
			medic.job_face=(p.at-medic.at).angle()
			medic.job=j.id
			medic.hand=1
			p.job=j.id
			p.assigned_medic=true
			p.job_spot=p.at
			p.job_face=medic.job_face+PI
			s.contact_system.release(p,s.tick+3)
			u.medwork+=1
			u.care=true
			u.path.clear()
			phase(s,j,MEET)
			jobs.append(j)
			return

func step(s):
	for u in s.units:
		u.tasks.clear()
		if u.hurt>0:
			for m in u.people:
				m.treated=false
				m.attended=false
	lanes.clear()
	for k in range(jobs.size()-1,-1,-1):update(s,jobs[k])
	if s.tick%6==0:
		for u in s.units:
			if u.kind==s.Roster.AID and s.injuries[u.team]==0:dress_nearby(s,u)
	for u in s.units:
		if u.kind==2:assign(s,u)
	for u in s.units:
		if u.kind!=2:assign(s,u)
	for j in jobs:
		j.squad.tasks[j.id]=j.center
		if j.bed or j.phase in [GRIP,PULL,SET_DOWN]:lanes.append(j)

func finish(s):
	for k in range(jobs.size()-1,-1,-1):
		var j=jobs[k]
		if j.patient.lost or (not j.patient.bleeding if j.mobile else j.patient.wounded<=0.):
			if not j.patient.lost and j.delivered:saves[j.squad.team]+=1
			end_job(s,j)
