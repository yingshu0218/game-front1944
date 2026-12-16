extends RefCounted
## Select a full body pose when a character acquires focus, not on every
## pulse. The gait, actual contact surface and current task take precedence.
enum { NONE, STAND, STRIDE, SQUAT, BOTH, KNEEL, REVERSE, PRONE, SIDE, WALK, CROSS, MANTLE, CORNER, TREE }
const LABEL=["","站姿射击","跨步射击","蹲姿射击","双膝跪射","单膝跪射","低身跪射","卧姿射击","侧卧射击","移动射击","侧移射击","依托墙顶射击","墙角侧身射击","树侧射击"]
const READY=["","站姿瞄准","跨步瞄准","蹲姿瞄准","双膝跪姿","单膝跪姿","低身跪姿","卧姿瞄准","侧卧瞄准","行进瞄准","侧移瞄准","墙顶依托","墙角探身","树侧探身"]
const OPEN=[STAND,KNEEL,SQUAT,STRIDE,REVERSE,STAND,BOTH,SQUAT,STRIDE]
const LOW=[KNEEL,BOTH,SQUAT,REVERSE,SQUAT]
var mode=NONE
var chosen=NONE
var serial=0
var focus_at=-100
var fixed_at=-100
var held=false
var high=Vector4.ZERO
var old_high=Vector4.ZERO
var low=Vector4.ZERO
var old_low=Vector4.ZERO
var level=1.2
var old_level=1.2
var firing=false

static func eased(a:Vector4,b:Vector4,rate:float):
	# Each weight has a separate release, but two poses cannot contribute
	# more than the entire body when a character changes their footing.
	for i in 4:a[i]=move_toward(a[i],b[i],rate)
	var sum=a.x+a.y+a.z+a.w
	return a/maxf(1.,sum)

func resolve(s,u,m,i):
	var t=s.tick
	var walking=m.at.distance_squared_to(m.prev)>.002
	var engaged=m.mark>=0 or m.watching>=0 or m.fired==t
	if m.vault or m.lost or m.wounded>0. or m.job or m.hand or m.helping or m.yielding or m.work_pose>.07 or m.down>.01 or m.avoiding() or m.brace>.12 or m.spread_until>t or m.relay_role in [s.Relay.TRAVEL,s.Relay.WAIT] or not s.behavior.Corner.can_show(m):
		held=false
		return NONE
	if not engaged:
		if t-focus_at>4 or walking:held=false
		return mode if held and m.lift>.45 and (mode!=MANTLE or s.walls.support(m)>.0) else NONE
	focus_at=t
	# A new foot plant starts a new phrase. Preserve the chosen silhouette
	# while the eyes change focus or a sequence pauses briefly.
	if not held:
		serial+=1
		var key=i*7+u.id*13+serial*5+int(m.nerve*100.)
		var choices=LOW if m.preference==s.Pose.LOW or m.strain>.56 else OPEN
		var selection=choices[key%choices.size()]
		if selection==chosen:selection=choices[(key+1)%choices.size()]
		chosen=selection
		fixed_at=t
		held=true
	if m.edge==s.behavior.Corner.LOOK:return CORNER
	if m.barrier==2:return TREE
	if m.barrier==1:
		var cap=s.walls.support(m)
		if cap>.0:
			level=cap
			return MANTLE
		# At the end of a wall or behind a hedge there is no usable
		# top under the hands. Keep the current planted body pose.
		return chosen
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
	var b=old_high.lerp(high,a)
	var c=old_low.lerp(low,a)
	var amount=clampf(b.x+b.y+b.z+b.w+c.x+c.y+c.w,.0,1.)*(1.-p.y)
	var height=clampf(.57-(lerpf(old_level,level,a)-1.2)*.8,.16,.76)
	p.x=clampf(p.x*(1.-amount)+(.04*b.x+.22*b.y+.84*b.z+b.w+height*c.x+.96*c.y+.12*c.w)*(1.-p.y),.0,1.)
	p.z*=1.-amount
	return p

func depth(m)->float:
	var p=pose(m,1.)
	var d=lerpf(p.x,2.58,p.y)
	d+=.33*high.z+.11*high.y+.2*low.y
	return lerpf(d,(1.72-level-.062)/.48,low.x)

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
