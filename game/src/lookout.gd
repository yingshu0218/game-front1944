extends RefCounted
## A visual response to events available at this soldier's position.
## Keep a direction, never a reference to the shooter or someone else's target.
## A glance does not rotate the weapon, extend sight or interrupt a job.
enum { QUIET, FOOTSTEPS, SECTOR, PASSAGE, RECOVER }
var phase=QUIET
var old=Vector4.ZERO
var pose=Vector4.ZERO
var next_check=-1
var watch_to=-1
var watch_angle=.0
var check_side=1.
var scheduled=-1
var incoming=.0
var away=.0
var last_start=-100
var last_cue=-100
var low_until=-1
var tuck_level=.0
var side=.0
var checks=0
var shocks=0

# Match the level of the occupied weapon and allow for the head being
# in front of the hip in prone. Do not query or rotate a live camera.
static func ear(s,m)->Vector3:
	var h=m.action.depth(m)
	var p=m.at+Vector2(lerpf(.13,.74,m.motion.y),m.peek*.29).rotated(m.heading)
	var height=clampf(1.75-.48*h-.11*m.motion.z,.35,1.79)
	return Vector3(p.x,s.site.ground(m.at)+height+m.arc.y,p.y)

static func ready_actor(m)->bool:
	return not m.lost and m.wounded<=.0 and m.down<.01 and not m.on_bed and not m.dragged and not m.vault and not m.hand and not m.job and not m.helping and not m.cast and not m.escape and m.work_pose<.12

# Use the actual swept segments, even if the round hits somebody later.
# Ordinary suppression is handled independently by near_miss.gd.
static func hear_round(s,e):
	var flight=e[12]
	var origin=Vector2(flight.muzzle.x,flight.muzzle.z)
	var end=Vector2(flight.end.x,flight.end.z)
	var leg=end-origin
	var length=leg.length_squared()
	if length<1.:return
	for u in s.units:
		if u.team==e[3] or u.kind!=s.Roster.INF or u.aboard or u.waiting or u.alive<=0:continue
		if Geometry2D.get_closest_point_to_segment(u.pos,origin,end).distance_squared_to(u.pos)>(u.extent+3.5)**2:continue
		for i in range(u.front,u.people.size()):
			var m=u.people[i]
			if e[5] and m.identity==e[10]:continue
			var foot=origin+leg*clampf((m.at-origin).dot(leg)/length,.0,1.)
			if foot.distance_squared_to(m.at)>2.64**2 or not ready_actor(m):continue
			var at=ear(s,m)
			var part=flight.closest_time(at)
			var point=flight.at(part)
			var miss=point.distance_squared_to(at)
			var by_wall=flight.surface==s.Contact.Landing.WALL and point.distance_squared_to(flight.end)<.36
			var radius=1.55 if by_wall else 1.16
			if miss>=radius*radius or flight.muzzle.distance_squared_to(point)<.64:continue
			var cue=Vector2(point.x,point.z)
			if by_wall:cue-=leg.normalized()*.06
			if not s.sight.clear(cue,m.at):continue
			var offset=Vector2.from_angle(m.heading).cross(cue-m.at)
			if absf(offset)<.025:offset=1. if m.identity%2 else -1.
			var strength=1.-smoothstep(.19,radius,sqrt(miss))
			var flight_ticks=(part*flight.duration-flight.lead)/s.STEP
			# One to two ticks for the reflex after the pass. Spread identical
			# cues by the listener's identity without consuming combat RNG.
			var delay=1+(m.identity+int(m.nerve*13.))%2
			m.lookout.warn(s.tick+ceili(maxf(.0,flight_ticks))+delay,strength,-signf(offset))

func warn(t:int,weight:float,direction:float):
	if weight<.09:return
	# A second report cannot push the first response into the future.
	if scheduled>=0 and t>scheduled:return
	if scheduled<0 or t<scheduled or weight>incoming:
		scheduled=t
		incoming=weight
		away=direction

func listen(t:int):
	if scheduled<0 or t<scheduled:return
	scheduled=-1
	var fresh=t-last_cue>8
	last_cue=t
	if fresh:
		last_start=t
		shocks+=1
		side=away
		tuck_level=maxf(tuck_level,incoming)
	else:
		# A stream of rounds sustains the hunch instead of replaying the
		# snap on every shot or reversing the shoulders from side to side.
		tuck_level=maxf(tuck_level,.58*incoming)
	low_until=maxi(low_until,t+2+roundi(incoming*2.))
	incoming=.0
	phase=PASSAGE
	watch_to=-1
	next_check=low_until+2

func look(s,u,m):
	var t=s.tick
	var key=hash(Vector2i(m.identity,checks+1))&0x7fffffff
	var forward=Vector2.from_angle(m.heading)
	var bearing=m.mind.bearing(m,t)
	var target=.0
	# Look across the file as a visible runner passes. Only check the
	# current squad at the end of a hold, never all actors every frame.
	var best=7.5**2
	if not bearing.is_finite() or m.sense.observed<t-8:
		for mate in u.people:
			if mate==m or mate.lost or mate.wounded>.0 or mate.down>.1 or mate.on_bed:continue
			var delta=mate.at-m.at
			var gap=delta.length_squared()
			if gap>best or gap<.64 or mate.at.distance_squared_to(mate.prev)<.028:continue
			if absf(forward.cross(delta))<.32 or not s.Mind.can_look(s,m,m.at,mate.at):continue
			if not s.sight.observed(m.at,mate.at):continue
			best=gap
			target=clampf(forward.angle_to(delta),-.96,.96)
	if absf(target)>.15:
		phase=FOOTSTEPS
		watch_angle=m.heading+target
		watch_to=t+5+key%4
	else:
		# No unseen enemy is consulted here. Search a small sector around
		# the last local report, or either edge of the current watch.
		phase=SECTOR
		var axis=clampf(forward.angle_to(bearing-m.at),-.72,.72) if bearing.is_finite() else .0
		var span=.24+.39*float((key>>4)&255)/255.
		check_side=(-1. if key%2 else 1.) if checks==0 else -check_side
		var aim=axis if absf(axis)>.24 and checks%2==0 else axis*.47+check_side*span
		watch_angle=m.heading+clampf(aim,-.82,.82)
		watch_to=t+8+key%8
	checks+=1
	next_check=watch_to+8+(key>>10)%17

func step(s,u,m):
	var t=s.tick
	old=pose
	if not ready_actor(m) or u.aboard or u.waiting or m.hit_tick>=t-2:
		phase=QUIET
		watch_to=-1
		scheduled=-1
		incoming=.0
		tuck_level=.0
		last_cue=-100
		low_until=-1
		pose=Vector4.ZERO
		return
	listen(t)
	if t>low_until:tuck_level=move_toward(tuck_level,.0,.14)
	var locked=m.mark>=0 or m.watching>=0 or t-m.fired<=4 or m.lift>.4 or m.refill_left>0 or m.bolt>=0
	var occupied=m.pressure.pinned or m.avoiding() or m.edge or m.brace>.04 or m.hide_until>t or m.gesture>.08 or m.cover_for>=0
	var still=m.at.distance_squared_to(m.prev)<.0025 and m.stride<.19 and m.spread_until<=t
	var attentive=not locked and not occupied and still and t-m.look_at_tick>18 and m.parapet.reaction.length_squared()<.01
	var desired=.0
	if tuck_level>.01:
		phase=PASSAGE
	elif phase==PASSAGE:
		phase=RECOVER
		watch_to=t+5+m.identity%5
		next_check=watch_to+3
		# Lift the eyes first and check the side the round passed on.
		watch_angle=m.heading-side*.44
	if not attentive:
		if phase!=PASSAGE:phase=QUIET
		watch_to=-1
		next_check=maxi(next_check,t+3+m.identity%5)
	elif phase!=PASSAGE:
		if next_check<0:next_check=t+3+(m.identity*13)%17
		if t>=next_check and (u.contact or u.alert>t or m.mind.aware(m,t) or m.settled or m.motion.y>.55):
			look(s,u,m)
		if t<watch_to:desired=clampf(angle_difference(m.heading,watch_angle),-.98,.98)
		else:phase=QUIET
	# Aiming, injury and the ordinary dodge always have priority. Even
	# when prone the eyes can move, while the pack turns very little.
	var snap=tuck_level*(.23 if locked else 1.)*(1.-.73*maxf(m.flinch,m.brace))
	var turn=move_toward(old.x,desired,.34 if attentive else .52)
	var follow=old.x if attentive and tuck_level<.1 else .0
	var shoulders=move_toward(old.y,follow,.19 if attentive else .36)
	var tuck=move_toward(old.z,snap,.79 if snap>old.z else .21)
	pose=Vector4(turn,shoulders,tuck,side*tuck)

func write(buf:PackedByteArray,w:int,a:float):
	var v=old.lerp(pose,a)
	buf[w]=127+roundi(v.x*127.)
	buf[w+1]=127+roundi(v.y*127.)
	buf[w+2]=roundi(v.z*255.)
	buf[w+3]=127+roundi(v.w*127.)
