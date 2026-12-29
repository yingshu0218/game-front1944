extends RefCounted
## A watch belongs to the occupant, not to the obstacle or the squad.
## Times are simulation ticks. No random draws or global enemy search.
var pause_until=-1
var next_move=-1
var checking=false
var sliding=false
var side=.0
var checks=0
var moves=0
var neighbour=-1
var close_since=-1
var next_check=0
var temporary=false

# First clear the eyes. A suppressed or uncertain lookout need not
# show his entire chest just to check whether the lane is still occupied.
const GLIMPSE=.635
var probing:=false
var scan_at:=-1
var check_until:=-1
var caution:=false
var alternate_until:=-1
var scan_yaw:=.0
var sidestep:=false
var last_shift:=-100
var reaction:=Vector4.ZERO
var previous:=Vector4.ZERO

func end_check():
	probing=false
	scan_at=-1
	check_until=-1
	caution=false

func urgent(s,m)->bool:
	return m.aim_at.is_finite() or m.sense.observed==s.tick or m.rival>=0 or m.cover_for>=0 or m.sense.buddy>=0 or s.tick<m.shoulder_until

# Check one nearby rifle on the same face at the start of a lull.
# Never chain waits, borrow its target or delay a bound or a relief.
func stagger(s,u,m)->bool:
	if alternate_until>=0:return s.tick<alternate_until
	if not caution or m.relay_role!=s.Relay.FREE or m.mind.nearby_help:return false
	for other in u.people:
		if other==m or not other.parapet.probing or not other.settled or other.seat<0:continue
		if other.pressure.pinned or other.refill_left or not s.Coordination.standing(other):continue
		if m.at.distance_squared_to(other.at)>5.5**2:continue
		if s.behavior.normals[m.seat].dot(s.behavior.normals[other.seat])<.8:continue
		if not s.sight.observed(m.at,other.at):continue
		alternate_until=s.tick+3+m.identity%3
		return true
	return false

func begin_check(s,u,m)->bool:
	if urgent(s,m) or m.rise>=GLIMPSE or m.relay_role==s.Relay.SUPPORT:return true
	caution=m.pressure.value>=s.Suppression.ALERT or s.tick-m.pressure.last<=34 or s.tick-m.movement.loss_tick<=24
	if stagger(s,u,m):return false
	probing=true
	return true

func exposure(s,u,m)->float:
	if m.expose_at==0:
		end_check()
		return .0
	if not probing:return 1.
	# A single valid report is a reason to look. Only an actual
	# observation or covering duty commits the weapon.
	if urgent(s,m) or m.relay_role==s.Relay.SUPPORT:
		end_check()
		m.next_scan=mini(m.next_scan,s.tick+1)
		return 1.
	if m.rise<GLIMPSE:return GLIMPSE
	if scan_at<0:
		scan_at=s.tick
		check_until=s.tick+2+(m.identity+checks)%3+int(caution)
	if s.tick<check_until:return GLIMPSE
	var withdraw=caution and not m.mind.nearby_help and not m.mind.covered_by_peer
	end_check()
	if withdraw:
		checks+=1
		checking=true
		pause_until=s.tick+9+(m.identity+checks)%6
		m.expose_at=0
		return .0
	return 1.

# Independent spring lengths for the eyes, shoulders and stock. Bracing
# lasts past the first startle. A second round sustains the crouch instead
# of replaying a whole recoil. Sample once per simulation step after combat.
func sample(s,u,m):
	previous=reaction
	var tuck=.0
	var look=.0
	var turn=.0
	var bank=.0
	var free=not (m.lost or m.wounded>0. or m.down>.0 or m.vault or m.hand or m.job or m.cast or m.helping or m.yielding or m.escape or m.refill_left or u.aboard or u.waiting)
	if free and m.motion.y<.35:
		var gun_free=1.-smoothstep(.54,.91,m.lift)
		var age=s.tick-m.pressure.last
		if m.barrier and m.settled and not sliding:
			if m.hide_until>s.tick or m.pressure.pinned:
				tuck=1. if m.pressure.pinned or m.pressure.swept(s,m) else .74
			elif age<9:tuck=.36*(1.-smoothstep(2.,9.,age))
			if m.expose_at>0 and not m.aim_at.is_finite() and m.hide_until<=s.tick:
				look=1. if probing else .0
				turn=scan_yaw
				if probing and absf(turn)<.055:
					var focus=m.mind.bearing(m,s.tick)
					if focus.is_finite():turn=angle_difference(m.heading,m.at.angle_to_point(focus))
					else:turn=.25 if (m.identity+checks)%2 else -.25
				turn=clampf(turn,-.54,.54)
		elif m.stride>.18 and age<9 and m.evade in [s.Reflex.SEEK,s.Reflex.TUCK,s.Reflex.CLEAR]:
			tuck=(.38+.39*clampf(m.pressure.value/s.Suppression.ALERT,.0,1.))*(1.-smoothstep(2.,9.,age))
		tuck*=gun_free
		look*=gun_free
		turn*=gun_free
		if tuck>.0:bank=m.evade_side*tuck
	reaction.x=move_toward(reaction.x,tuck,.51 if tuck>reaction.x else .18)
	reaction.y=move_toward(reaction.y,look,.40 if probing else .28)
	reaction.z=move_toward(reaction.z,turn,.17)
	reaction.w=move_toward(reaction.w,bank,.26)

func write(pixels:PackedByteArray,w:int,alpha:float):
	var weight=previous.lerp(reaction,alpha)
	pixels[w+132]=roundi(255.*weight.x)
	pixels[w+133]=roundi(255.*weight.y)
	pixels[w+134]=127+roundi(127.*weight.z)
	pixels[w+135]=127+roundi(127.*weight.w)

func leave():
	end_check()
	alternate_until=-1
	sidestep=false
	scan_yaw=.0
	temporary=false
	neighbour=-1
	close_since=-1
	pause_until=-1
	checking=false
	sliding=false
	side=.0

static func committed(s,m)->bool:
	return m.aim_at.is_finite() or m.mark>=0 or m.watching>=0 or s.tick<m.shoulder_until or s.tick-m.fired<=15 or m.cover_for>=0 or m.cast!=null or m.relay_role in [s.Relay.SUPPORT,s.Relay.WAIT]

# A shared contact prompts a look, not permanent exposure. Let the
# normal sight scan finish first. A personal close contact interrupts
# the lull, but never overrides suppression, a refill or a direct order.
func observe(s,m)->bool:
	var t=s.tick
	if committed(s,m) or (m.rival_pos.is_finite() and m.at.distance_squared_to(m.rival_pos)<s.Contact.CLOSE**2):
		pause_until=-1
		checking=false
		return true
	if t<pause_until:return false
	if m.expose_at<=0:return true
	var span=20+(m.identity*7+checks*5)%13
	if m.pressure.value>=s.Suppression.ALERT:span-=6
	if t-m.expose_at<span:return true
	checks+=1
	checking=true
	pause_until=t+8+(m.identity*3+checks*7)%9
	return false

# At a trunk, lean out on the side nearest the reported direction.
# A small drift of the aim must never reverse the lean in mid-burst.
func shoulder(s,u,m)->float:
	var target=s.behavior.cover_focus(s,u,m)
	var angle=.0
	if target.is_finite():angle=(-s.behavior.normals[m.seat]).cross(m.at.direction_to(target))
	if side==.0 or (m.rise<.12 and absf(angle)>.17):
		side=signf(angle) if absf(angle)>.08 else (1. if m.identity%2==0 else -1.)
	return side

static func lane(s,p:Vector2,focus:Vector2,id:int)->bool:
	return s.sight.clear(p,focus) and s.Assault.Command.channel(s,p,focus,id)

# Reopen space after an emergency. Wait for the same pair to stay put
# and for a lull. A claimed destination immediately retires the old post.
func note_neighbour(s,u,m):
	var peer=s.spacing.close_post(u.team,m.identity,m.at)
	if peer!=neighbour:
		neighbour=peer
		close_since=s.tick

func crowded(s,u,m)->bool:
	if s.tick<next_check:return false
	next_check=s.tick+(3 if temporary else 5)
	note_neighbour(s,u,m)
	if neighbour<0 or s.tick-close_since<(8 if temporary else 15) or s.tick<u.shift_after:return false
	if m.decision.gun or m.cover_for>=0 or m.cast!=null or m.refilling or s.Relay.in_burst(s,m) or s.tick-m.fired<10:return false
	return true

func handoff(s,u,m):
	u.shift_after=s.tick+15
	if m.relay_role==s.Relay.SUPPORT:
		m.relay_point=s.behavior.spots[m.seat]
		m.relay_stop=0
		u.spread.next_support=s.tick+12

# Check the whole slide, including the shooter's original line of
# sight. A free endpoint can be beyond the end of the actual screen.
static func safe_slide(s,u,m,focus:Vector2,id:int,p:Vector2,radius:float,gap:float)->bool:
	if u.mission and u.mission.contains(m.at)!=u.mission.contains(p):return false
	if s.spacing.room(u.team,m.identity,p,false,radius)<gap:return false
	if not s.behavior.screens(id,p,focus) or not lane(s,p,focus,id) or not s.sight.clear(m.at,p):return false
	if m.movement.risk(s.tick,m.at,p)>1.:return false
	var steps=ceili(m.at.distance_to(p)/.38)
	for j in range(1,steps+1):
		var q=m.at.lerp(p,float(j)/steps)
		if not s.valid(q) or not s.walls.room_for_feet(q,radius) or not s.behavior.screens(id,q,focus):return false
		if s.spacing.room(u.team,m.identity,q,false,radius)<.64:return false
	return true

# A cluster of strikes can give this particular bay away. The soldier
# remembers the incoming bearing, never an enemy handle. Wait for a lull
# and stay down until another protected interval is actually booked.
func shift_bearing(s,u,m)->Vector2:
	var hits=m.pressure
	if hits.struck_seat!=m.seat or hits.run<2 or m.fired>=hits.struck:return Vector2.INF
	if s.tick-hits.struck>36 or s.tick-hits.struck<10 or s.tick-hits.last<5:return Vector2.INF
	if m.barrier!=1 or m.rise>.26 or m.decision.gun or committed(s,m) or s.tick<u.shift_after:return Vector2.INF
	if m.sense.buddy>=0 or m.refill_left or m.vault or m.turn.post>=0 or not m.settled:return Vector2.INF
	if u.mission and (u.mission.catch_up or u.link.breach):return Vector2.INF
	var focus=m.mind.bearing(m,s.tick)
	if focus.is_finite():
		if m.at.distance_squared_to(focus)<s.Contact.CLOSE**2 or m.at.direction_to(focus).dot(hits.bearing)<.78:return Vector2.INF
	else:
		# Approximate only the direction of incoming fire.
		focus=m.at+Vector2.from_angle(snappedf(hits.bearing.angle(),TAU/24.))*32.
	return focus

# Look a short distance along this same continuous front. The whole
# trip must be screened, on foot and clear of neighbours.
func adjust(s,u,m,focus:Vector2)->bool:
	var b=s.behavior
	if not m.settled or s.tick<next_move:return false
	if not b.windows.has(m.seat) or not b.bounds.has(m.seat):return false
	if not u.auto or u.waiting or u.retreat>0. or u.dug or u.entrench>0. or (u.mission and u.mission.direct):return false
	var support=m.relay_role==s.Relay.SUPPORT and temporary
	if not support and m.relay_role!=s.Relay.FREE:return false
	if m.preference!=s.Pose.FREE or u.stance!=s.Pose.FREE or m.bypass or m.spread_until>s.tick:return false
	if b.Corner.withdrawing(s,m) or m.ammo<=0 or m.hand or m.job or m.avoiding() or m.pressure.value>=s.Suppression.ALERT:return false
	var shift=shift_bearing(s,u,m) if not support else Vector2.INF
	if shift.is_finite():focus=shift
	if not focus.is_finite():return false
	var opening=not shift.is_finite() and crowded(s,u,m)
	if support and (not opening or s.tick<u.spread.next_support or not m.movement.backed(s,u,m,focus)):return false
	var obstructed=not opening and not shift.is_finite() and not committed(s,m) and m.sense.needs_lane(s,u,m)
	if obstructed:
		focus=m.sense.obstruction
	elif not opening and not shift.is_finite() and (not checking or m.rise>.26 or s.tick>=pause_until or not u.path.is_empty() or committed(s,m)):return false
	if m.at.distance_squared_to(focus)>s.Gear.effective_reach(m)**2 or not b.screens(m.seat,m.at,focus):return false
	checking=false
	next_move=s.tick+(5 if temporary and opening else 13)
	if not opening and not obstructed and not shift.is_finite() and lane(s,m.at,focus,m.seat):return false
	var face=b.windows[m.seat].front
	var radius=m.collision_radius()
	var x=(m.at-face.center).dot(face.along)
	# A normal interval can still leave the middle rifleman boxed in.
	# Only the end man needs to move, often inside his current window.
	var widen=opening and not temporary and m.at.distance_squared_to(s.spacing.posts[u.team][neighbour])>=s.spacing.CLOSE_SQ
	var away=signf((m.at-s.spacing.posts[u.team][neighbour]).dot(face.along)) if widen else .0
	var dest=Vector2.INF
	var best=3.45
	var slot=-1
	var gap=s.spacing.GROUP_SQ if widen else b.Front.POST_GAP**2
	var refine=widen and s.tick-close_since>=30
	for id in face.slots:
		if (b.taken.has(id) and not (widen and id==m.seat)) or b.corner.reserved.has(id):continue
		var w=b.windows[id]
		if w.lo>x+best or w.hi<x-best:continue
		var span=face.span(w,radius,focus,m.seat)
		var lo=maxf(w.lo,span.x)
		var hi=minf(w.hi,span.y)
		if lo>hi or x<span.x or x>span.y:continue
		# The far edge may crowd a second neighbour or lose the
		# firing lane. Probe back into this same interval before giving up.
		var end=(hi if away>0. else lo) if widen else (lo+hi)*.5
		var samples=1+floori((hi-lo)/.12) if refine else 1
		for k in samples:
			var y=end-away*k*.12
			if widen and (y-x)*away<.24:break
			var d=absf(y-x)
			if (not widen and d<.72) or d>=best:continue
			var p=face.center+face.along*y
			if shift.is_finite():
				if d<1.18 or not s.sight.observed(p,shift):continue
				if m.movement.impact_tick>=m.pressure.struck and p.distance_squared_to(m.movement.impact)<m.at.distance_squared_to(m.movement.impact)+.6:continue
			if (obstructed or shift.is_finite()) and not s.Assault.Command.clear_lane(s,u,m,p,INF,focus):continue
			if not safe_slide(s,u,m,focus,id,p,radius,gap):continue
			slot=id
			best=d
			dest=p
			break
	if slot<0:
		if widen:return false
		# A narrow emergency position may have no room to slide. Keep
		# it until another reachable screen with a firing lane is booked.
		if not opening or s.tick-close_since<(10 if temporary else 30) or not s.Default.engaged(s,u):return false
		if s.tick-m.fired<20 and not m.movement.backed(s,u,m,focus):return false
		if not b.choose(s,u,m,m.at,false,Vector2.INF,false,b.REFUGE):return false
		handoff(s,u,m)
		next_move=s.tick+64
		return true
	b.release(m)
	b.occupy(m,slot,dest)
	b.count_claimed+=1
	m.detour.clear()
	m.shelter_focus=focus
	m.shelter_until=s.tick+28
	m.stalled=s.tick+20
	m.seat_until=s.tick+49
	m.barrier=1
	s.spacing.claim(u.team,m.identity,dest)
	s.contact_system.release(m,s.tick+1)
	sliding=true
	sidestep=shift.is_finite()
	if sidestep:last_shift=s.tick
	if sidestep or opening:handoff(s,u,m)
	next_move=s.tick+64
	moves+=1
	return true

func along_face(s,m)->bool:
	if not sliding or m.seat<0 or not s.behavior.windows.has(m.seat):return false
	var face=s.behavior.windows[m.seat].front
	var d=m.at-face.center
	return absf(d.dot(face.normal))<.24 and absf(d.dot(face.along))+m.collision_radius()<=face.half
