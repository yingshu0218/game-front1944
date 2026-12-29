extends RefCounted
## Local reactions to resolved scene events. No health changes, actor
## references, or random draws. Time advances only on simulation steps.
const Reaction=preload("res://src/grenade_response.gd")
const Landing=preload("res://src/shot_landing.gd")
const Relay=preload("res://src/squad_relay.gd")
enum { CLEAR, TUCK, DUCK, DROP, SEEK, HIDE, RISE }
const LABEL=["","缩头躲避","收步俯身","紧急卧倒","低身避让","隐蔽暂避","撑地起身"]
const NEAR=2.05
const PASS=.65
var pending=[]
var later=[]
var counts=[0,0,0,0,0,0,0]
var close_passes=0
var landings=0

# Only events added by this step. A render frame may drain several steps
# together or clear the entire event list before the next one.
func collect(s,first:int):
	for i in range(first,s.events.size()):
		var e=s.events[i]
		if e.size()<12 or e[0] not in ["shot","vehicle_shot"] or not e[11] is Vector4:continue
		var hit:Vector4=e[11]
		if e[0]=="shot" and e.size()>12 and e[12] is Landing.Flight:
			s.Lookout.hear_round(s,e)
		if hit.w==Landing.ACTOR:continue
		var b=Vector2(hit.x,hit.z)
		var a:Vector2=e[1]
		if a.distance_squared_to(b)<.25:continue
		# Use the same game clock as the streak. A remote landing can take
		# one extra simulation step. Queue positions, never a target ID.
		var cue=[a,b,e[3],hit.w==Landing.WALL,hit.y]
		if a.distance_squared_to(b)>2500.:later.append(cue)
		else:pending.append(cue)

func begin(s):
	for cue in pending:
		notice(s,cue[0],cue[1],cue[2],cue[3],cue[4])
	pending=later
	later=[]

func notice(s,a:Vector2,b:Vector2,team:int,wall:bool,height:float=INF):
	var v=b-a
	var length2=v.length_squared()
	if length2<.25:return
	var face=b-v.normalized()*.045 if wall else b
	for u in s.units:
		if u.team==team or u.aboard or u.alive<=0 or u.waiting:continue
		var reach=u.extent+NEAR
		if Geometry2D.get_closest_point_to_segment(u.pos,a,b).distance_squared_to(u.pos)>reach*reach:continue
		for i in range(u.front,u.people.size()):
			var m=u.people[i]
			if not available(u,m) or m.farewell_until>s.tick or m.stagger_until>s.tick:continue
			var t=clampf((m.at-a).dot(v)/length2,.0,1.)
			var closest=a+v*t
			var pass2=m.at.distance_squared_to(closest)
			if pass2>NEAR*NEAR:continue
			var gap2=m.at.distance_squared_to(b)
			var beside=gap2<=NEAR*NEAR
			var passing=t>.025 and t<1. and pass2<PASS*PASS
			if not beside and not passing:continue
			var source=face if beside else closest
			if not s.sight.clear(source,m.at):continue
			var amount=1.-.8*gap2/(NEAR*NEAR) if beside else .0
			if passing:
				amount=maxf(amount,.34+.36*(1.-pass2/(PASS*PASS)))
			if beside:landings+=1
			else:close_passes+=1
			m.pressure.incoming(s,u,m,a,amount)
			if wall and beside and m.pressure.on_parapet(s,m,a,b,height):
				m.pressure.rattle(s,m,a)
			# Several cues in one step supply one impulse, not a sequence
			# of restarts. Keep the direction of the strongest cue.
			if amount>m.near_peak:
				m.near_peak=amount
				m.near_from=a
				m.notice_origin=a
				m.notice_until=s.tick+14
				if u.auto and u.kind==s.Roster.INF:u.alert=maxi(u.alert,m.notice_until)
				m.near_point=source
				if u.auto and u.kind==s.Roster.INF and amount>.35:
					m.movement.impact=source
					m.movement.impact_tick=s.tick
			m.near_load=minf(1.6,m.near_load+amount*.63)

static func available(u,m) -> bool:
	return not m.vault and not m.lost and m.hp>0. and m.wounded<=0. and m.down<.01 and not m.on_bed and m.hand==0 and m.job==0 and not m.helping and not m.yielding and m.work_pose<.1 and not u.aboard and not u.waiting and u.entrench<=0.

static func cancel(behavior,m):
	if m.evade==SEEK or m.evade==HIDE:behavior.release(m)
	m.evade=CLEAR
	m.escape=null
	m.evade_until=-1
	m.near_peak=.0
	m.near_load=.0
	m.flinch=.0
	m.evade_stop=Vector2.INF

func start(m,kind:int,t:int,span:int):
	m.evade=kind
	m.evade_at=t
	m.evade_until=t+span
	counts[kind]+=1

# A nearby trace is a local stimulus, not an instruction to the entire
# unit. A light cue only affects the upper body. While down, further cues
# postpone the next look without replaying the initial flinch.
static func under_cover(s,u,m)->bool:
	if not u.auto or m.seat<0 or m.avoiding() or m.preference!=s.Pose.FREE:return false
	# Passing fire should deepen a protected sidestep, not turn it
	# into a second emergency dash. A shot from behind still interrupts.
	if not m.settled:
		if not m.parapet.tucked(s,m,m.near_from):return false
	else:
		if not (s.behavior.low_cover(m.seat) or s.behavior.corner.exits.has(m.seat)):return false
		if not s.behavior.faces(m,m.near_from):return false
	var t=s.tick
	var hidden=t<m.hide_until
	var pressure=m.pressure.pinned or m.pressure.swept(s,m) or m.near_peak>.84*m.nerve or m.near_load>.82*m.nerve
	if pressure or hidden:
		var gap=6+(m.identity*7+int(m.nerve*19.))%5+roundi(3.*m.near_load/m.nerve)
		m.hide_until=maxi(m.hide_until,t+gap)
		m.seat_until=maxi(m.seat_until,m.hide_until+12)
	if not hidden and (pressure or t>=m.evade_next):
		m.evade_side=-1. if Vector2.from_angle(m.heading).cross(m.near_point-m.at)>0. else 1.
		m.flinch=maxf(m.flinch,.46 if pressure else .14+.16*m.near_peak)
		m.evade_next=t+11+m.identity%5
	return true

# Compare the actual distance to the emergency gap with a spaced post.
# Under heavy pressure, or within a few strides, keep the short dash.
static func seek(s,u,m)->bool:
	var b=s.behavior
	if b.choose(s,u,m,m.at,false,m.near_from,false,b.DODGE):return true
	var gap=b.Offer.new()
	var slot=b.find_cover(s,u,m,m.at,false,m.near_from,false,b.NORMAL,gap)
	if slot<0:return false
	var run=m.at.distance_to(gap.point)
	if run>5. and m.pressure.value<s.Suppression.ALERT and not m.pressure.pinned and u.spread.deployed(s,u) and not (u.mission and u.mission.direct):
		var wide=b.Offer.new()
		if b.find_cover(s,u,m,m.at,false,m.near_from,false,b.DODGE,wide,gap)>=0:
			return b.reserve(s,u,m,wide,m.near_from,b.DODGE)
	if not b.reserve(s,u,m,gap,m.near_from,b.NORMAL):return false
	m.parapet.temporary=true
	return true

func respond(s,u,m,i:int):
	var t=s.tick
	var variation=(u.id*13+i*7+int(m.stamina*25.))%5
	var moving=m.walking.x>.3 or m.stride>.18 or m.relay_role==Relay.TRAVEL
	var strong=m.pressure.pinned or m.near_peak>.83*m.nerve or m.near_load>.89*m.nerve
	# Under light fire, finish the last strides to a screened position
	# with a head tuck. Heavy fire keeps the original short safety range.
	var approach=5.5 if moving and not strong and s.Default.attacking(u) else 3.
	var committed=m.seat>=0 and m.at.distance_squared_to(s.behavior.spots[m.seat])<approach*approach
	# A glancing round from the expected direction should not keep
	# erasing the reservation mid-run. Still tuck the head, and let
	# sustained pressure or a new angle interrupt the crossing.
	if not committed and moving and not strong and m.seat>=0 and not m.settled and s.Default.attacking(u):
		if m.pressure.value<s.Suppression.ALERT and m.detour.is_empty() and s.behavior.faces(m,m.near_from):
			committed=m.movement.long_dash or m.at.distance_squared_to(s.behavior.spots[m.seat])<=s.behavior.COVER_REACH**2
	var screened=(m.settled or committed) and (m.notice_until<=t or s.behavior.faces(m,m.near_from))
	var sheltered=screened or m.motion.y>.43 or u.dug or u.stance==s.Pose.GROUND
	var light=sheltered or (not moving and not strong) or u.retreat>0. or u.order in ["撤回","重整"]
	m.evade_side=-1. if Vector2.from_angle(m.heading).cross(m.near_point-m.at)>0. else 1.
	m.flinch=maxf(m.flinch,.55+.45*m.near_peak)
	m.evade_next=t+16+variation*2
	if light:
		m.evade_next=t+11+variation*2
		# A held position can absorb a short upper-body reaction without
		# giving up the slot or starting another action from scratch.
		start(m,TUCK,t,4+variation%2)
		return
	m.strain=minf(1.,m.strain+.23*m.near_peak/m.nerve)
	Relay.clear_member(m)
	m.on_route=false
	m.tracking_step=false
	m.beat_until=-1
	m.move_style=0
	m.shift_goal=Vector2.INF
	m.coast_ticks=0
	m.detour.clear()
	s.contact_system.release(m,t+3)
	m.evade_stop=Relay.stop_point(s,m)
	if m.seat>=0:s.behavior.release(m)
	var scatter=moving and u.alive>1 and s.Default.attacking(u)
	if (strong or scatter) and u.auto and u.stance==s.Pose.FREE:
		if seek(s,u,m):
			var distance=m.at.distance_to(s.behavior.spots[m.seat])
			start(m,SEEK,t,maxi(24,ceili(distance*4.)+4)+variation)
			return
	# An incoming round across the route can be beaten by the last few
	# steps to the next interval. Keep a direct hit at the feet, a pinned
	# man, and a lone runner on the ordinary ground reaction.
	if u.auto and moving and m.near_peak<.98 and m.near_load<1.19 and not m.pressure.pinned:
		var p=u.spread.break_route(s,u,m,true)
		if p!=m.at:
			u.spread.rush(s,u,m,p,0)
			start(m,TUCK,t,4+variation%2)
			return
	if strong and u.stance==s.Pose.FREE:
		start(m,DROP,t,13+variation)
		m.evade_next=t+36+variation*2
	else:
		start(m,DUCK,t,4+variation%3)

# This pass precedes the relay decision, so a member taking cover cannot
# simultaneously be counted as the replacement for a waiting teammate.
func prepare(s,u):
	var t=s.tick
	var paused=0
	for i in u.people.size():
		var m=u.people[i]
		m.old_flinch=m.flinch
		if s.grenades.live.is_empty() and not m.escape and m.evade==CLEAR and m.near_peak<=0. and m.near_load<=0. and m.flinch<=0. and not m.pressure.pinned:continue
		if not available(u,m) or m.farewell_until>t or m.stagger_until>t:
			cancel(s.behavior,m)
			continue
		m.flinch=move_toward(m.flinch,.0,.26)
		if (m.escape or not s.grenades.live.is_empty()) and Reaction.update(s,u,m):
			paused+=1
			continue
		if m.pressure.pinned:
			# Keep the existing animation and shelter. A pause in incoming
			# fire allows the feet to move to safety before resuming fire.
			if m.settled and m.seat>=0:
				m.hide_until=maxi(m.hide_until,t+1)
				m.seat_until=maxi(m.seat_until,t+10)
			if m.evade in [DROP,HIDE] and t-m.pressure.last<=8:
				m.evade_until=maxi(m.evade_until,t+2)
		if m.evade==SEEK:
			if m.seat<0 or t>=m.evade_until or m.at.distance_squared_to(u.pos)>s.behavior.reach_limit(s,u,m):
				s.behavior.release(m)
				m.evade=CLEAR
				m.evade_next=t+8
			elif m.at.distance_squared_to(s.behavior.spots[m.seat])<m.arrival_sq(.16):
				m.settled=true
				s.behavior.count_arrived+=1
				if m.parapet.temporary:m.parapet.note_neighbour(s,u,m)
				start(m,HIDE,t,6+(u.id+i)%5)
				m.evade_next=m.evade_until+8
		if m.evade!=CLEAR and t>=m.evade_until:
			if m.evade==DROP:
				# Match the time to lift off the ground. The ordinary
				# idle pose must not ask for a second drop mid-recovery.
				var span=ceili(1./(.183*m.stamina))
				m.dip_after=t+span+10
				if m.hit_tick<m.evade_at:m.dip_until=0
				start(m,RISE,t,span)
			else:
				if m.evade==HIDE and not u.path.is_empty():
					var source=s.behavior.cover_focus(s,u,m)
					if s.Default.engaged(s,u) and s.behavior.faces(m,source):
						m.seat_until=maxi(m.seat_until,t+16)
					else:
						s.behavior.release(m)
						m.recheck=t+9
				m.evade=CLEAR
		if m.near_peak>0. and not under_cover(s,u,m):
			var escalate=m.evade in [DUCK,TUCK] and m.near_load>1.18*m.nerve and m.seat<0 and not u.dug and m.motion.y<.28 and t-m.evade_at>=2 and u.stance==s.Pose.FREE and u.retreat<=0.
			var exposed=m.pressure.pinned and m.seat<0 and m.motion.y<.28 and not u.dug
			if (m.evade==CLEAR and (t>=m.evade_next or exposed)) or escalate:respond(s,u,m,i)
			elif m.evade==CLEAR and m.near_peak>.68 and m.flinch<.03 and m.motion.y<.24:
				# During recovery allow a short neck/shoulder tuck, but
				# never reset an actor's full fall or extend the recovery.
				m.flinch=.57
				m.evade_side=-1. if Vector2.from_angle(m.heading).cross(m.near_point-m.at)>0. else 1.
		m.near_peak=.0
		m.near_load=maxf(.0,m.near_load-.062)
		if m.avoiding():paused+=1
	return paused

static func destination(s,m) -> Vector2:
	m.on_route=false
	m.tracking_step=false
	m.strain=maxf(0.,m.strain-.025)
	if m.escape:return m.escape.destination(s,m)
	if m.evade==SEEK and s.tick-m.evade_at>=2 and m.seat>=0:return s.behavior.spots[m.seat]
	if m.evade==HIDE or m.evade==RISE or s.tick-m.evade_at>1:return m.at
	return m.evade_stop
