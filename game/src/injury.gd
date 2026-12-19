extends RefCounted
## Use the resolved hit and its visible arrival. Blood is a persistent
## wound state, independent of hit points and the casualty countdown.
enum { TORSO, ARM, LEG, SHOULDER }
const DRESS_TICKS=18
const ACTIONS=["蜷身护腹","抱住手臂","屈腿挣扎","侧身护肩"]
const ZONES=["腹部","臂","腿","肩"]

static func interrupt(m):
	m.bandage=0
	m.bandage_job=-1
	m.bandage_tick=-1

static func open_wound(m):
	interrupt(m)
	m.bleeding=true
	m.bandaged_at=-1

static func expire(m):
	interrupt(m)
	m.bleeding=false

# Called only from a dedicated medic's TEND phase, after the range and
# obstruction checks. A re-assignment must start a fresh dressing.
static func dress(m,job:int,tick:int):
	if not m.bleeding or m.lost or m.dragged or m.on_bed or tick<m.hit_tick+m.hit_delay:return
	if m.bandage_tick==tick:return
	if m.bandage_job!=job or m.bandage_tick!=tick-1:m.bandage=0
	m.bandage_job=job
	m.bandage_tick=tick
	m.bandage+=1
	if m.bandage>=DRESS_TICKS:
		m.bleeding=false
		m.bandaged_at=tick

static func blood_status(m)->String:
	if m.lost:return ""
	if m.bandaged_at>=0:return "已止血"
	if not m.bleeding:return ""
	if m.bandage>0:return "包扎中 %d%%"%int(100.*m.bandage/DRESS_TICKS)
	return "流血中"

# Texel 25. Use the same flight delay as the original reaction. Keep a
# dark patch on the clothing after the dressing has stopped fresh seepage.
static func write_wound(buf:PackedByteArray,w:int,m,t:float):
	var age=t-m.hit_tick-m.hit_delay
	var stain=.0
	var fresh=.0
	var dressing=.0
	if m.hit_tick>=0 and age>=.0:
		var stop=m.bandaged_at
		var supplied=minf(age,stop-m.hit_tick-m.hit_delay) if stop>=0 else age
		stain=.35+.65*(1.-exp(-supplied*.038))
		if m.bleeding:fresh=.66+.34*sin(age*.56+m.identity*.74)
		if stop>=0:dressing=smoothstep(-.7,1.1,t-stop)
	buf[w+100]=roundi(255.*stain)
	buf[w+101]=roundi(255.*fresh)
	buf[w+102]=roundi(255.*dressing)
	buf[w+103]=roundi(255.*m.hit_weight)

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

# Texel 24. The cloth/shoulder response leads the hands and knees.
# The latter retain their own rhythm after the sharp flinch in texel 11.
static func write_strike(buf:PackedByteArray,w:int,m,t:float,down:float):
	var age=t-m.hit_tick-m.hit_delay
	var lag=.0
	if age>.43 and age<7. and down<.78:
		lag=smoothstep(.43,1.87,age)*(1.-smoothstep(2.33,7.,age))
		lag*=m.hit_weight*(1.-smoothstep(.27,.78,down))
	buf[w+96]=m.wound_zone
	buf[w+97]=roundi(255.*lag)
	buf[w+98]=127+roundi(127.*m.hit_direction.x)
	buf[w+99]=127+roundi(127.*m.hit_direction.y)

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
