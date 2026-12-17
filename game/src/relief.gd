extends RefCounted
## A member can take part in only one job. Troopers store job numbers, never
## owning references, so failed assignments and new matches release cleanly.
const MEET=0
const UP=1
const CARRY=2
const DOWN=3
const TEND=4
const LABEL=["赶往伤员","抬起担架","担架转运","放下担架","就地照护"]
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
	var center=Vector2.ZERO
	var previous=Vector2.ZERO
	var destination=Vector2.ZERO
	var axis=Vector2.RIGHT
	var lift=0.
	var old_lift=0.
	var waiting=0
	func title():
		return "送达照护" if delivered and phase==4 else ["赶往伤员","抬起担架","担架转运","放下担架","就地照护"][phase]
var jobs=[]
var lanes=[]
var yields=0
var serial=1
var lifts=[0,0]
var deliveries=[0,0]
var saves=[0,0]
var singles=[0,0]
var relays=[0,0]
var broken=[0,0]

func available(m):
	return not m.vault and not m.lost and m.wounded<=0. and m.down<.05

func free_member(m):
	m.job=0
	m.hand=0
	m.on_bed=false
	m.job_height=0.
	m.helping=false
	m.treated=false
	m.attended=false
	m.assigned_medic=false
	m.detour.clear()

func end_job(s,j):
	for m in j.crew:
		if m.job==j.id:free_member(m)
	if j.patient.job==j.id:free_member(j.patient)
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
	j.phase=p
	j.since=s.tick

func solo(s,j):
	j.bed=false
	j.lift=0.
	j.patient.on_bed=false
	j.patient.job_height=0.
	if j.crew.size()>1:
		if j.crew[0].at.distance_squared_to(j.center)>j.crew[1].at.distance_squared_to(j.center):j.crew.reverse()
		free_member(j.crew.pop_back())
	if not j.crew.is_empty():
		var m=j.crew[0]
		m.hand=1
		m.job_spot=bedside(s,j.center,m.at)
	singles[j.squad.team]+=1
	phase(s,j,MEET)

func bedside(s,p:Vector2,q:Vector2)->Vector2:
	var offset=q-p
	if offset.length_squared()<.04:offset=Vector2.DOWN
	for rot in [0.,1.57,-1.57,PI]:
		var place=p+offset.normalized().rotated(rot)*1.12
		if s.valid(place) and s.sight.clear(p,place):return place
	return p

func best_helper(s,u,place:Vector2,skip):
	var cost=19.*19.
	var chosen=null
	for m in u.people:
		if m==skip or m.job!=0 or m.farewell_until>s.tick or not available(m):continue
		var d=m.at.distance_squared_to(place)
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

func pick(s,u,host,patient):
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
	# If a medic group is already next to the patient, stay there. For an
	# outlying patient, draw a short unobstructed return path to the group.
	if u.kind==2 and u!=host and d>=4. and u.alive>=2:
		var home=j.center.direction_to(u.pos)
		# Test the whole bed, including the helper at each end. If a new
		# roadside object blocks the route, try a shorter arc towards home.
		for offset in [.0,.48,-.48,.92,-.92]:
			j.axis=home.rotated(offset)
			var length=minf(8.6 if offset==.0 else 5.3,d-.7)
			j.destination=j.center+j.axis*length
			if not open_span(s,j.center,j.destination,j.axis):continue
			var back=best_helper(s,u,j.center-j.axis*END,null)
			var front=best_helper(s,u,j.center+j.axis*END,back)
			if front and back:
				j.crew=[back,front]
				j.bed=true
				back.job_spot=j.center-j.axis*END
				front.job_spot=j.center+j.axis*END
				break
	if not j.bed:
		var m=best_helper(s,u,j.center,null)
		if m==null:return false
		j.crew=[m]
		solo(s,j)
	for m in j.crew:
		m.job=j.id
		m.hand=1
		m.job_face=(j.center-m.at).angle()
		m.detour.clear()
		m.hesitate=0
		s.behavior.release(m)
		s.contact_system.release(m,s.tick+3)
	patient.assigned_medic=u.kind==2
	patient.job=j.id
	patient.job_spot=j.center
	patient.job_face=patient.heading
	u.medwork+=1
	if u.kind==2 and u.auto:
		u.care=true
		u.path.clear()
		u.order="赶往救护"
	serial+=1
	jobs.append(j)
	return true

func assign(s,u):
	if s.injuries[u.team]==0 or u.aboard or u.waiting or u.alive==0 or u.entrench>0. or u.retreat>0. or u.aid_after>s.tick:return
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
			if patient.lost or patient.job!=0 or patient.wounded<=0. or patient.down<.24:continue
			var d=patient.at.distance_squared_to(u.pos)
			if u.kind==2:
				var helper=best_helper(s,u,patient.at,null)
				if helper==null:continue
				d=patient.at.distance_squared_to(helper.at)
				if d>256. and patient.wounded>10. and u.medwork==0:continue
			elif d>115.:continue
			# Allow the dedicated team to claim a casualty before local aid.
			if u.kind!=2 and patient.wounded>15.26:continue
			var rate=16.-patient.wounded+.55*(1.-patient.hp)-.009*d
			if rate>score and (u.kind==2 or s.sight.clear(u.pos,patient.at)):
				owner=other
				candidate=patient
				score=rate
	if candidate!=null:pick(s,u,owner,candidate)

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

func update(s,j):
	var u=j.squad
	var p=j.patient
	if p.lost or p.wounded<=0. or u.aboard or u.waiting or u.retreat>0. or u.entrench>0. or (not u.path.is_empty() and not u.auto) or not s.units.has(u) or not s.units.has(j.host):
		end_job(s,j)
		return
	j.previous=j.center
	j.old_lift=j.lift
	for k in range(j.crew.size()-1,-1,-1):
		var m=j.crew[k]
		if not available(m):
			free_member(m)
			j.crew.remove_at(k)
	if j.crew.is_empty() or s.tick-j.created>184:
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
	if j.phase==MEET:
		var here=true
		for m in j.crew:
			m.job_face=(j.center-m.at).angle()
			if m.at.distance_squared_to(m.job_spot)>.10:here=false
		if here:
			if j.bed:
				lifts[u.team]+=1
				phase(s,j,UP)
				position_pair(j)
			else:phase(s,j,TEND)
		elif elapsed>58:
			if j.bed:solo(s,j)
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
		if medic.at.distance_squared_to(p.at)<2.33 and s.sight.clear(medic.at,p.at):
			p.attended=true
			s.Reactions.together(s,medic,p)
			p.treated=u.kind==2
			medic.job_face=(p.at-medic.at).angle()
		else:
			medic.job_spot=bedside(s,j.center,medic.at)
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
		if s.valid(q) and m.at.distance_squared_to(q)<19. and s.sight.clear(m.at,q):
			if not m.yielding:yields+=1
			m.yielding=true
			return q
	m.yielding=false
	return desired

func step(s):
	for u in s.units:
		u.tasks.clear()
		if u.hurt>0:
			for m in u.people:
				m.treated=false
				m.attended=false
	lanes.clear()
	for k in range(jobs.size()-1,-1,-1):update(s,jobs[k])
	if s.injuries[0]+s.injuries[1]==0:return
	for u in s.units:
		if u.kind==2:assign(s,u)
	for u in s.units:
		if u.kind!=2:assign(s,u)
	for j in jobs:
		j.squad.tasks[j.id]=j.center
		if j.bed:lanes.append(j)

func finish(s):
	for k in range(jobs.size()-1,-1,-1):
		var j=jobs[k]
		if j.patient.lost or j.patient.wounded<=0.:
			if not j.patient.lost and j.delivered:saves[j.squad.team]+=1
			end_job(s,j)
