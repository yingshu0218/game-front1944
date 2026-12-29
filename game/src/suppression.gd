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
var struck:=-100
var struck_seat:=-1
var run:=0
var bearing:=Vector2.ZERO

func clear():
	value=.0
	pinned=false
	last=-100
	gained=.0
	struck=-100
	struck_seat=-1
	run=0
	bearing=Vector2.ZERO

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

static func protected_from(s,m,origin:Vector2)->bool:
	if not origin.is_finite():return false
	return s.behavior.faces(m,origin) if m.settled else m.parapet.tucked(s,m,origin)

func incoming(s,u,m,origin:Vector2,strength:float):
	var screened=u.dug or protected_from(s,m,origin)
	var factor=.68 if screened else lerpf(1.,.82,m.motion.y)
	if screened and m.hide_until>s.tick and m.rise<.3:factor=.4
	add(s.tick,22.*strength*factor/m.nerve)

# Incoming rounds on this soldier's own section of parapet. A remote
# impact on the same long wall, a free pass and an impact on a building
# behind it are not a sustained concentration of fire at this post.
func on_parapet(s,m,a:Vector2,b:Vector2,y:float)->bool:
	if m.seat<0 or not m.settled or not s.behavior.faces(m,a):return false
	var wall=s.walls.by_slot.get(m.seat)
	if not wall:return false
	var offset=b-wall.at
	if absf(offset.dot(wall.normal))>wall.width+.045 or absf(offset.dot(wall.along))>wall.half+.04:return false
	if absf((m.at-b).dot(wall.along))>1.32 or y>wall.base+wall.height(b)+.05:return false
	return (m.at-wall.at).dot(wall.normal)*(a-wall.at).dot(wall.normal)<.0

func rattle(s,m,a:Vector2):
	var direction=m.at.direction_to(a)
	if struck_seat!=m.seat or s.tick-struck>10 or bearing.dot(direction)<.87:
		run=0
	# The first strike is just a normal near miss. Several in the same
	# second build pressure, still subject to the single-tick impulse cap.
	run=mini(run+1,5)
	struck=s.tick
	struck_seat=m.seat
	bearing=direction
	if run>1:add(s.tick,(6.+3.*run)/m.nerve)

func swept(s,m)->bool:
	return run>=2 and m.seat>=0 and m.settled and struck_seat==m.seat and s.tick-struck<=9

func recover(s,u,m):
	if value<=.0:return
	if m.lost or m.wounded>0. or m.hp<=.0:
		clear()
		return
	if s.tick-last<=2 or swept(s,m):return
	# The original direction matters even after the short notice expires.
	var screened=u.dug or protected_from(s,m,m.notice_origin)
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
