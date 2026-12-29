extends RefCounted
## Select a full body pose when a character acquires focus, not on every
## pulse. The gait, actual contact surface and current task take precedence.
enum { NONE, STAND, STRIDE, SQUAT, BOTH, KNEEL, REVERSE, PRONE, SIDE, WALK, CROSS, MANTLE, CORNER, TREE }
const LABEL=["","站姿射击","跨步射击","蹲姿射击","双膝跪射","单膝跪射","低身跪射","卧姿射击","侧卧射击","移动射击","侧移射击","依托墙顶射击","墙角侧身射击","树侧射击"]
const READY=["","站姿瞄准","跨步瞄准","蹲姿瞄准","双膝跪姿","单膝跪姿","低身跪姿","卧姿瞄准","侧卧瞄准","行进瞄准","侧移瞄准","墙顶依托","墙角探身","树侧探身"]
const OPEN=[STAND,KNEEL,SQUAT,STRIDE,REVERSE,STAND,BOTH,SQUAT,STRIDE]
const LOW=[KNEEL,BOTH,SQUAT,REVERSE,SQUAT]
const STANCE_HEIGHT=Vector4(.04,.22,.84,1.)
var mode=NONE
var chosen=NONE
var serial=0
var focus_at=-100
var fixed_at=-100
var fixed_seat=-1
var cover_sit=.58
var held=false
var high=Vector4.ZERO
var old_high=Vector4.ZERO
var stride_side=1.
var low=Vector4.ZERO
var old_low=Vector4.ZERO
var level=1.2
var old_level=1.2
var firing=false
var plant=Vector2.INF
var sight_from=Vector2.INF
var prone_from=Vector2.INF

# The eyes can lose a contact before the hands should leave the gun.
# Never store a target ID here. Only a fresh visible focus renews the hold.
func interrupted(s,u,m)->bool:
	if m.pressure.pinned:return true
	if u.waiting or u.aboard or u.retreat>0. or u.entrench>0. or u.order in ["撤回","重整"]:return true
	if m.cast or m.threw+s.Grenades.RECOVER>s.tick or m.hide_until>s.tick or m.hesitate>s.tick:return true
	return not s.Gear.can_refill(m,s.tick) or not s.behavior.Corner.can_show(m)

func short_step(s,m)->bool:
	if m.relay_role==s.Relay.TRAVEL:return s.tick<m.relay_depart
	if s.Default.seeking(m):return false
	# Follow the whole weight transfer. A single long stride between
	# two short ones must not reverse the turn halfway through the step.
	return m.at.distance_squared_to(sight_from)<.81 and m.at.distance_squared_to(m.prev)<.13

func keep_line(s,u,m)->bool:
	return s.tick<m.shoulder_until and m.sightline.is_finite() and not m.refill_left and not m.refilling and short_step(s,m) and not interrupted(s,u,m)

func remember(s,u,m,focused:bool):
	if focused and not interrupted(s,u,m):
		var planted=m.stride<.15 and m.at.distance_squared_to(m.prev)<.005
		if planted or m.tracking_step or m.lift>=.68:
			m.sightline=m.aim_at
			sight_from=m.at
			m.shoulder_until=maxi(s.tick+(13+m.identity%5 if planted else 8),m.rest+3)
			return
	if not keep_line(s,u,m):m.shoulder_until=-1

static func rest_height(top:float)->float:
	return clampf(.57-(top-1.2)*.8,.16,.76)

static func eased(a:Vector4,b:Vector4,rate:float):
	# Each weight has a separate release, but two poses cannot contribute
	# more than the entire body when a character changes their footing.
	for i in 4:a[i]=move_toward(a[i],b[i],rate)
	var sum=a.x+a.y+a.z+a.w
	return a/maxf(1.,sum)

func resolve(s,u,m,i):
	var t=s.tick
	var walking=m.at.distance_squared_to(m.prev)>.002
	var engaged=m.mark>=0 or m.watching>=0 or m.fired==t or t<m.shoulder_until
	var leaving=s.behavior.Corner.leaving(s,m)
	if m.vault or m.lost or m.wounded>0. or m.job or m.hand or m.helping or m.yielding or m.work_pose>.07 or m.down>.01 or m.avoiding() or m.brace>.12 or m.spread_until>t or leaving or not s.behavior.Corner.can_show(m):
		held=false
		return NONE
	if not engaged:
		if t-focus_at>4 or walking:held=false
		return mode if held and m.lift>.45 and (mode!=MANTLE or s.walls.support(m)>.0) else NONE
	focus_at=t
	# A new foot plant starts a new phrase. Preserve the chosen silhouette
	# while the eyes change focus or a sequence pauses briefly.
	var same_plant=m.seat==fixed_seat and (m.seat>=0 or m.at.distance_squared_to(plant)<.81)
	if chosen==NONE or (not held and not same_plant):
		serial+=1
		var key=i*7+u.id*13+serial*5+int(m.nerve*100.)
		var choices=LOW if m.preference==s.Pose.LOW or m.strain>.56 else OPEN
		# A calm shooter needs to see over the hedge for a distant shot.
		# Keep this choice through the burst, and fold down under pressure.
		if m.seat>=0 and s.behavior.source[m.seat]=="树篱边" and m.preference==s.Pose.FREE:
			var distant=m.aim_at.is_finite() and m.at.distance_squared_to(m.aim_at)>s.Gear.FIELD**2
			choices=[STAND,STRIDE] if distant and m.strain<=.56 else [SQUAT,KNEEL,SQUAT,REVERSE,BOTH]
		var selection=choices[key%choices.size()]
		if selection==chosen:selection=choices[(key+1)%choices.size()]
		chosen=selection
		fixed_at=t
		plant=m.at
	fixed_seat=m.seat
	held=true
	if m.edge==s.behavior.Corner.LOOK:return CORNER
	if m.barrier==2:
		# The tree supplies the lateral lean independently of the legs.
		# Keep the heavier prop on a planted two-knee pose throughout
		# the lean. Other actors retain their own stance at this trunk.
		if m.kit in [s.Roster.SUPPORT,s.Roster.US_SUPPORT]:return BOTH
		return chosen if chosen in [SQUAT,BOTH,KNEEL,REVERSE] else TREE
	if m.barrier==1:
		var cap=s.walls.support(m)
		if cap>.0:
			# The pose is relative to the soldier's feet. The collision
			# index stores the height of the parapet in world space.
			level=cap-s.site.ground(m.at)
			return MANTLE
		# At the end of a wall or behind a hedge there is no usable
		# top under the hands. Keep the current planted body pose.
		return chosen
	if m.sense.lane.raised(t):
		if m.motion.y>.27:return PRONE
		return BOTH if m.decision.gun else KNEEL
	if m.motion.y>.27 or (m.dip_until>t and not walking and m.preference==s.Pose.FREE):
		return SIDE if (i+serial+u.id)%3==0 else PRONE
	if walking:
		if t-fixed_at>4:held=false
		return CROSS if absf(m.walking.z)>.52 else WALK
	if m.preference==s.Pose.TALL:return STAND
	return chosen

func sample(s,u,m,i):
	old_high=high
	old_low=low
	old_level=level
	mode=resolve(s,u,m,i)
	if m.fall_start==s.tick:
		firing=false
		return
	# Retain the actual knee bend under the pose blend. A low shooter
	# should never stand half way up while folding back behind a wall.
	if m.seat<0 or fixed_seat!=m.seat:
		cover_sit=.58
	elif m.barrier==1 and mode!=NONE:
		match mode:
			MANTLE:cover_sit=rest_height(level)
			STAND,STRIDE,SQUAT,BOTH:cover_sit=STANCE_HEIGHT[mode-STAND]
			REVERSE:cover_sit=.96
			_:cover_sit=.74
	firing=mode!=NONE and s.tick-m.fired<3 and m.lift>.74
	var stance=Vector4.ZERO
	var weight=Vector4.ZERO
	match mode:
		STAND:stance.x=1.
		STRIDE:stance.y=1.
		SQUAT:stance.z=1.
		BOTH:stance.w=1.
		MANTLE:weight.x=1.
		REVERSE:weight.y=1.
		SIDE:weight.z=1.
		WALK,CROSS:weight.w=1.
	# A leg takes several samples to fold, while a departing foot is free
	# sooner. The rendering pass interpolates even between these samples.
	var release=mode==NONE or mode in [PRONE,SIDE,WALK,CROSS]
	high=eased(high,stance,.33 if release else .22)
	# Keep the boot which took the last step in front through the whole
	# firing stance. An aim adjustment must not swap the legs.
	if high.y>.0 and old_high.y<=.0:
		stride_side=m.brake_side
		if stride_side==.0:stride_side=m.stance_transfer.x
		if stride_side==.0:stride_side=1. if cos(m.visible_stride(1.)-.48)>=.0 else -1.
	low=eased(low,weight,.36 if release else .235)
	var total=high.x+high.y+high.z+high.w+low.x+low.y+low.z+low.w
	if total>1.:
		high/=total
		low/=total

func label():
	return LABEL[mode] if firing else READY[mode]

# Share height with the follow camera and the effect origin. The locomotion
# pose is untouched, so changing mesh detail never alters a match.
func pose(m,a:float)->Vector4:
	var p=m.previous_pose.lerp(m.motion,a)
	# Standing up from prone can take several more ticks than accelerating.
	# Once the moving boot is bearing weight let the hips rise with it.
	# Preserve the ground phase, slow kneels and authored cover stances.
	if p.x>.22 and p.y<.53:
		var run=lerpf(m.previous_walk.y,m.walking.y,a)
		var mobile=lerpf(m.previous_transfer.w,m.stance_transfer.w,a)
		var takeoff=mobile*smoothstep(.10,.90,run)*(1.-smoothstep(.06,.53,p.y))
		p.x=lerpf(p.x,.22,takeoff)
	var b=old_high.lerp(high,a)
	var c=old_low.lerp(low,a)
	var amount=clampf(b.x+b.y+b.z+b.w+c.x+c.y+c.w,.0,1.)*(1.-p.y)
	var height=rest_height(lerpf(old_level,level,a))
	p.x=clampf(p.x*(1.-amount)+(STANCE_HEIGHT.dot(b)+height*c.x+.96*c.y+.12*c.w)*(1.-p.y),.0,1.)
	p.z*=1.-amount
	return p

func depth(m,a:float=1.)->float:
	var p=pose(m,a)
	var b=old_high.lerp(high,a)
	var c=old_low.lerp(low,a)
	var d=lerpf(p.x,2.58,p.y)
	d+=.33*b.z+.11*b.y+.2*c.y
	return lerpf(d,(1.72-lerpf(old_level,level,a)-.062)/.48,c.x)

func write(pixels,w,m,a:float):
	var b=old_high.lerp(high,a)
	var c=old_low.lerp(low,a)
	for i in 4:
		pixels[w+68+i]=roundi(255.*b[i])
		pixels[w+72+i]=roundi(255.*c[i])
	var arc=m.was_arc.lerp(m.arc,a)
	pixels[w+76]=roundi(127.*lerpf(old_level,level,a))
	pixels[w+77]=roundi(255.*(arc.x if m.arc.w>.0 else .0))
	pixels[w+78]=127+roundi(70.*arc.z)
	pixels[w+79]=roundi(127.*arc.w)
