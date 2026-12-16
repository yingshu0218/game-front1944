extends RefCounted
## Cosmetic reaction only. Classify the existing stylized contact in the
## actor's local space. Never change game outcomes or advance the match RNG.
enum { TORSO, ARM, LEG, SHOULDER }
const ACTIONS=["蜷身护腹","抱住手臂","屈腿挣扎","侧身护肩"]
const ZONES=["腹部","臂","腿","肩"]

static func record(m,point:Vector4,focus:Vector2,base:float):
	var offset=Vector2(point.x,point.z)-focus
	m.wound_side=1 if Vector2.from_angle(m.heading).cross(offset)>=.0 else -1
	var dy=point.y-base
	if dy<-.065:m.wound_zone=LEG
	elif dy>.073:m.wound_zone=SHOULDER
	elif offset.length_squared()>.024:m.wound_zone=ARM
	else:m.wound_zone=TORSO

static func label(m)->String:
	var side="" if m.wound_zone==TORSO else ("左" if m.wound_side<0 else "右")
	return side+ZONES[m.wound_zone]+"负伤  ·  "+("接受照护" if m.attended or m.treated else ACTIONS[m.wound_zone])

# Slow contractions alternate with rest. The secondary motion lags the
# initial effort. Both levels of detail read this same interpolated sample.
static func write_pose(buf:PackedByteArray,w:int,m,t:float):
	buf[w+82]=255 if m.wound_side>0 else 0
	buf[w+83]=0
	buf[w+84]=0
	buf[w+85]=0
	buf[w+86]=0
	buf[w+87]=0
	# Companions already fades this envelope for rising, lifting and loss.
	if buf[w+55]==0:return
	var age=maxf(.0,t-m.hit_tick)
	var phase=age*(.205+.012*(m.identity%6))+.75*sin(age*.109+m.identity)
	var effort=smoothstep(-.18,.98,-cos(phase))
	var delayed=smoothstep(-.24,.98,-cos(phase-.86))
	var strength=buf[w+55]/255.*smoothstep(3.,9.,age)
	var care=1.-smoothstep(.0,6.,t-m.contact_tick)
	if m.attended or m.treated:care=maxf(care,.68)
	strength*=1.-.66*care
	buf[w+83]=roundi(255.*strength*(.22+.78*delayed))
	buf[w+84+m.wound_zone]=roundi(255.*strength*(.39+.61*effort))
