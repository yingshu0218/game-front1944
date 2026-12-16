extends RefCounted
const Landing=preload("res://src/shot_landing.gd")
const Relay=preload("res://src/squad_relay.gd")
## Distances and timing are fictional scores for this 288 x 216 game board.
const Roster=preload("res://src/roster.gd")
const BLOCK=Roster.BLOCK
# One event is a game exchange, independent of rounds or real-time rates.
# Values are dimensionless fractions of a character's endurance.
# Fictional display ratings. CYCLE determines animation time. Probability
# uses a common scale for single events in full matches, scaled for clusters.
const TEMPO=[70,34,60,91,77,98,87,95,0]
const PRECISION=[74,92,65,41,63,58,48,61,0]
const IMPACT=[1.11,1.14,.55,.31,.76,.83,.33,.79,0.]
const PERSONAL_SPACE=10.
# Separate the number of animation pulses from the length of a cycle.
# Ticks below are editorial timing on the 10 Hz game timeline.
const TRAIN=[1,1,1,10,5,16,8,13,0]
const CYCLE=[11,24,14,17,16,22,15,20,0]
const JITTER=[2,3,2,2,2,2,2,2,0]
# The one-minute vignette has unequal teams and no reserves. Keep its
# balancing weights separate from full matches with equal population caps.
var vignette=false
const FIELD_WEIGHT=[.00122,.00122,.00122,.00039,.00048,.00036,.00039,.00036,0.]
const STREET_WEIGHT=[.00109,.00216,.00099,.00048,.00034,.00055,.00036,.00035,0.]
static func spacing(k:int)->int:
	return 2 if k==Roster.AUTO else 1

static func is_rifle(k:int)->bool:
	return k==Roster.SEMI or k==Roster.LONG
const STRESS=[.42,.42,.39,.45,.54,.60,.44,.588,.0]

var actions=[[0,0,0,0,0,0,0,0,0],[0,0,0,0,0,0,0,0,0]]
var endured=[.0,.0]

static func recovery(kit:int)->int:
	return CYCLE[kit]

static func chance(kit:int,quality:float,street=false)->float:
	var scale=STREET_WEIGHT[kit] if street else FIELD_WEIGHT[kit]
	return scale*PRECISION[kit]*clampf(quality,.0,1.)

static func effect(kit:int,quality:float,variance:float)->float:
	var result=IMPACT[kit]*(.59+.41*clampf(quality,0.,1.))*lerpf(.72,1.28,clampf(variance,0.,1.))
	return result*(1.12 if is_rifle(kit) else 1.)

const REACH=[96.,68.,0.]
const DRIVE_REACH=[0.,0.,68.,55.,preload("res://src/tank.gd").MAIN_SPAN,94.]
const NONE=-1
var by_id={}
var rounds=[0,0]
var hits=[0,0]
var car_rounds=[0,0]
var interrupted=0

func prepare(s):
	by_id.clear()
	for u in s.units:
		u.front=s.fleet.boarded_count(u)
		if u.aboard:continue
		by_id[u.id]=u
		var furthest=0.
		for i in range(u.front,u.people.size()):
			var m=u.people[i]
			if not m.lost and m.wounded<=0.:
				furthest=maxf(furthest,u.pos.distance_squared_to(m.at))
		u.extent=sqrt(furthest)

func legal(s,a:Vector2,b:Vector2,reach:float)->bool:
	var gap=a.distance_squared_to(b)
	return gap>=PERSONAL_SPACE*PERSONAL_SPACE and gap<=reach*reach and s.sight.clear(a,b)

func eligible(u,m):
	return not m.avoiding() and m.relay_role not in [Relay.WAIT,Relay.TRAVEL] and u.kind!=2 and not u.aboard and not u.waiting and u.entrench<=0. and u.retreat<=0. and not m.lost and m.wounded<=0. and m.down<.01 and not m.helping and not m.yielding and m.brace<.1 and (m.seat<0 or m.settled) and m.work_pose<.12 and m.job==0 and (u.path.is_empty() or m.on_route or (u.auto and u.order!="撤回" and u.order!="重整"))

# No owning references between opponents. Positive IDs refer to the current
# roster and negative IDs to a vehicle. Revalidate each before applying effects.
func find_infantry(s,team:int,at:Vector2,reach:float,salt:int)->int:
	var pool=[]
	var best=INF
	var choice=-1
	for u in s.units:
		if u.team==team or u.alive<=0 or u.aboard or u.front>=u.people.size():continue
		var d=at.distance_squared_to(u.pos)
		var radius=reach+u.extent
		if d>radius*radius:continue
		pool.append(u)
		var rank=d*(.87+.04*((u.id+salt)%7))
		if rank<best:
			best=rank
			choice=pool.size()-1
	# Try the closest group first. A blocked group must not hide another.
	while choice>=0:
		var u=pool[choice]
		for turn in u.people.size():
			var i=(salt+turn)%u.people.size()
			if i<u.front:continue
			var target=u.people[i]
			if not target.lost and target.wounded<=0. and legal(s,at,target.at,reach):
				return u.id*BLOCK+i
		pool[choice]=pool[-1]
		pool.pop_back()
		choice=pool.size()-1
	return NONE

func find_car(s,team:int,at:Vector2,reach:float)->int:
	var result=NONE
	var best=reach*reach
	for v in s.fleet.armor.roster:
		if v.team==team or not v.active or v.hp<=0.:continue
		var d=at.distance_squared_to(v.body)
		if d>=PERSONAL_SPACE*PERSONAL_SPACE and d<=best and s.sight.clear(at,v.body):
			best=d
			result=-v.kind
	return result

func point(s,team:int,tag:int)->Vector2:
	if tag==NONE:return Vector2.INF
	if tag<0:
		var vehicle=s.fleet.car(1-team,-tag)
		if vehicle.active and vehicle.hp>0.:return vehicle.body
	else:
		var u=by_id.get(tag/BLOCK)
		if u!=null and u.team!=team and not u.aboard and tag%BLOCK>=u.front and tag%BLOCK<u.people.size():
			var m=u.people[tag%BLOCK]
			if not m.lost and m.wounded<=0.:return m.at
	return Vector2.INF

func falloff(d:float,reach:float)->float:
	var f=clampf(d/reach,0.,1.)
	return 1.-.49*f*f

func release(m,t:int):
	m.mark=NONE
	m.watching=NONE
	m.sequence_left=0
	m.next_scan=t
	m.until=0
	m.aim_at=Vector2.INF

func stop(u,t):
	for m in u.people:release(m,t+2)

func update_focus(s,u,m,i,allow,reach):
	# A finished action is different from losing sight of a character.
	# During the gap the gaze can persist, but normal walking, choosing
	# another spot and interruptions all take priority over the animation.
	var resting=m.watching!=NONE
	var tag=m.watching if resting else m.mark
	if tag==NONE:return
	var p=point(s,u.team,tag)
	var steady=m.tracking_step or (m.stride<.15 and m.at.distance_squared_to(m.prev)<.005)
	var valid=allow and p.is_finite() and legal(s,m.at,p,reach)
	if not valid or (resting and not steady):
		if not resting and s.tick<m.until and m.sequence_left>0:interrupted+=1
		release(m,maxi(m.rest,s.tick+1+(i%3)))
		return
	m.aim_at=p
	if not resting and s.tick>=m.until:
		if m.sequence_left>0 or not steady:
			release(m,maxi(m.rest,s.tick+1+(i%3)))
			return
		m.watching=m.mark
		m.mark=NONE
		m.until=0
	if m.watching!=NONE and s.tick>=m.rest:
		# The entry animation has already played. Don't charge it twice.
		m.mark=m.watching
		m.watching=NONE
		m.sequence_left=TRAIN[m.kit]
		m.ready=s.tick
		m.until=s.tick+9

func target_height(tag:int) -> float:
	if tag<0:return 1.53
	var at=by_id[tag/BLOCK].people[tag%BLOCK]
	return lerpf(1.2-.38*at.motion.x,.36,at.motion.y)

func advance(s,u):
	u.contact=u.shock>s.tick
	u.range_now=-1.
	u.aiming=0
	var reach=REACH[u.kind]
	var nearest=INF
	for i in u.people.size():
		var m=u.people[i]
		var mobile=not u.path.is_empty()
		var allow=eligible(u,m) and s.tick>=m.hit_tick+6 and s.tick>=m.stagger_until and (not mobile or m.at.distance_squared_to(u.pos)<82.)
		if m.mark!=NONE or m.watching!=NONE:update_focus(s,u,m,i,allow,reach)
		if allow and m.mark==NONE and m.watching==NONE and s.tick>=maxi(m.next_scan,m.rest):
			var salt=s.rng.randi_range(0,39)
			m.mark=find_infantry(s,u.team,m.at,reach,salt)
			if m.mark==NONE:m.mark=find_car(s,u.team,m.at,reach)
			if m.mark==NONE:
				m.next_scan=s.tick+5+(i+u.id+s.tick)%6
			else:
				m.aim_at=point(s,u.team,m.mark)
				m.ready=s.tick+s.rng.randi_range(5,10)
				m.sequence_left=TRAIN[m.kit]
				m.until=m.ready+9
		var focused=m.mark!=NONE or m.watching!=NONE
		var drain=.34 if not allow or m.stride>.14 else .146
		var age=s.tick-m.fired
		var cycling=m.kit==Roster.LONG and age<=13 and m.lift>.92 and (m.stride<.15 or m.tracking_step) and m.hit_tick<m.fired and allow
		var lift_goal=1. if focused or cycling else .0
		if m.relay_role in [Relay.WAIT,Relay.TRAVEL] and not m.lost and m.wounded<=0. and m.hand==0 and m.brace<.1:
			# Keep a transitional carry through the handoff. It has no
			# action queue and never generates an event of its own.
			lift_goal=.43 if m.relay_role==Relay.WAIT or s.tick<m.relay_depart else .235
			drain=.152
		elif m.relay_role!=Relay.FREE and not focused and not cycling and m.brace<.1:
			lift_goal=.46
			drain=.142
		m.lift=move_toward(m.lift,lift_goal,.192 if m.relay_role!=Relay.FREE and focused else (.245 if focused or cycling else drain))
		m.kick=move_toward(m.kick,0.,1. if TRAIN[m.kit]>1 else .34)
		if cycling and (age==4 or age==9):
			s.events.append(["cycle",m.at,u.id*BLOCK+i,s.tick,age==9])
		if not focused:continue
		u.contact=true
		u.alert=maxi(u.alert,s.tick+30)
		u.aiming+=1
		var dist=m.at.distance_to(m.aim_at)
		var direction=(m.aim_at-m.at).angle()
		if dist<nearest:
			nearest=dist
			u.range_now=dist
			u.look=direction
		if m.mark==NONE or s.tick<m.ready or m.sequence_left<=0:continue
		if absf(angle_difference(m.heading,direction))>.16 or (m.stride>.14 and not m.tracking_step) or m.lift<.95:continue
		# The final post-collision displacement is authoritative. A member
		# hurrying to join the group cannot fire while still in transit.
		var velocity=m.at.distance_squared_to(m.prev)
		if velocity>.0016:
			if u.relay.active and (not m.tracking_step or velocity>.026):continue
			if u.alive>1 and velocity>.0676:continue
			if u.relay.rolling_until>=s.tick and u.relay.rolling_id!=i:continue
			u.relay.rolling_id=i
			u.relay.rolling_until=s.tick+3
		# Each pulse has its own animation, cue, visibility check and outcome.
		# A broken lock cancels every pending pulse. No deferred hit timers.
		if m.sequence_left==TRAIN[m.kit]:
			var variance=JITTER[m.kit]
			m.rest=s.tick+recovery(m.kit)+s.rng.randi_range(-variance,variance)+(7 if mobile else 0)
		m.sequence_left-=1
		m.series_step=TRAIN[m.kit]-m.sequence_left
		m.last_span=dist
		m.fired=s.tick
		m.ready=s.tick+spacing(m.kit)
		m.until=s.tick+4
		m.kick=1.
		u.last_shot=s.tick
		m.exchanges+=1
		rounds[u.team]+=1
		actions[u.team][m.kit]+=1
		var bias=(.56+.0044*u.morale)*falloff(dist,reach)
		var landing=Landing.sample(s,m.at,m.aim_at,chance(m.kit,bias,vignette),s.rng.randf(),u.id*BLOCK+i,target_height(m.mark),m.mark<0)
		var success=landing.w==Landing.ACTOR
		s.events.append(["shot",m.at,m.aim_at,u.team,lerpf(m.motion.x,2.58,m.motion.y),success,s.tick,m.kit,m.series_step,u.id*BLOCK+i,m.mark,landing])
		if not success:continue
		m.successes+=1
		hits[u.team]+=1
		if m.mark<0:
			var v=s.fleet.car(1-u.team,-m.mark)
			v.hp=maxf(0.,v.hp-s.rng.randf_range(.11,.33))
			v.flash=maxf(v.flash,.18)
		else:
			var unit=by_id[m.mark/BLOCK]
			var person=unit.people[m.mark%BLOCK]
			var loss=effect(m.kit,falloff(dist,reach),s.rng.randf())
			var before=person.hp
			s.apply_pressure(unit,person,loss,false,STRESS[m.kit],is_rifle(m.kit))
			endured[unit.team]+=before-person.hp
	if u.aiming>0 and u.entrench<=0 and not u.waiting:
		u.state="交火中" if u.last_shot+5>=s.tick else "瞄准中"
