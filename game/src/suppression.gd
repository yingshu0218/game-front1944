extends RefCounted
## Sustained local pressure belongs to the individual, including when
## changing groups. The short near-miss animation has its own timer.
const ALERT=35.
const PIN=75.
const RELEASE=45.
const MAX_IMPULSE=44.
var value:=.0
var pinned:=false
var last:=-100
var gained:=.0

func clear():
	value=.0
	pinned=false
	last=-100
	gained=.0

func add(t:int,amount:float):
	if amount<=.0:return
	if t!=last:gained=.0
	last=t
	# Multiple nearby impacts may arrive in the same simulation step.
	# A single volley cannot pin a completely calm soldier in one frame.
	var impulse=minf(amount,MAX_IMPULSE-gained)
	gained+=impulse
	value=minf(100.,value+impulse)
	if value>=PIN:pinned=true

func incoming(s,u,m,origin:Vector2,strength:float):
	var screened=u.dug or (m.settled and s.behavior.faces(m,origin))
	var factor=.68 if screened else lerpf(1.,.82,m.motion.y)
	if screened and m.hide_until>s.tick and m.rise<.3:factor=.4
	add(s.tick,22.*strength*factor/m.nerve)

func recover(s,u,m):
	if value<=.0:return
	if m.lost or m.wounded>0. or m.hp<=.0:
		clear()
		return
	if s.tick-last<=2:return
	# The original direction matters even after the short notice expires.
	var screened=u.dug or (m.settled and m.notice_origin.is_finite() and s.behavior.faces(m,m.notice_origin))
	var rate=40. if screened else lerpf(20.,32.,m.motion.y)
	# Resolve differences stay small, so even a shaken soldier can recover.
	rate*=lerpf(1.,m.nerve,.45)
	value=maxf(.0,value-rate*s.STEP)
	if value<=RELEASE:pinned=false

func caption()->String:
	if pinned:return "被压制"
	return "受压" if value>=ALERT else "稳定"

func reading()->int:
	# Show 75 only after the lock engaged, 45 only once it has cleared.
	return ceili(value) if pinned else floori(value)

static func active(m)->bool:
	return not m.lost and m.wounded<=.0 and m.hp>.0

class Summary:
	var average:=.0
	var count:=0
	var pinned:=0
	var alert:=0

# Recompute on demand so a paused split or merge also updates the HUD.
static func group(u)->Summary:
	var report=Summary.new()
	for m in u.people:
		if not active(m):continue
		report.count+=1
		report.average+=m.pressure.value
		if m.pressure.pinned:report.pinned+=1
		elif m.pressure.value>=ALERT:report.alert+=1
	report.average/=maxi(1,report.count)
	return report
