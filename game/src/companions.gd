extends RefCounted
## Visual reactions share the fixed simulation clock. They never assign a job,
## move an actor, pull simulation RNG or keep a reference to another trooper.
const STILL_LIMIT=48
const STILL_TICKS=450

class Resting:
	var id:int
	var team:int
	var kind:int
	var origin:int
	var people:Array
	var until:int
	func _init(u,m,i,t):
		id=u.id
		team=u.team
		kind=u.kind
		origin=i
		people=[m]
		until=t+STILL_TICKS

static func event(s,u,m,final_loss=false):
	if final_loss:
		m.lost_at=s.tick
		# Retain a finished pose separately from the roster, including when
		# the original group leaves play. Active people get buffer priority.
		if s.resting.size()>=STILL_LIMIT:s.resting.pop_front()
		s.resting.append(Resting.new(u,m,u.people.find(m),s.tick))
	var first=null
	var second=null
	var nearest=24.
	var farther=24.
	for other in u.people:
		if other==m or other.lost or other.wounded>0. or other.down>.08 or other.hand==2:continue
		if not final_loss and other.look_at_tick>s.tick-16:continue
		var d=m.at.distance_squared_to(other.at)
		if d>farther or d<.035 or not s.sight.clear(other.at,m.at):continue
		if d<nearest:
			second=first
			farther=nearest
			first=other
			nearest=d
		else:
			second=other
			farther=d
	if first:notice(s,first,m,final_loss,0)
	if second and farther<13. and not final_loss:notice(s,second,m,false,1)
	if final_loss and m.job>0:
		for j in s.relief.jobs:
			if j.patient!=m:continue
			for buddy in j.crew:
				if not buddy.lost and buddy.wounded<=0. and buddy.at.distance_squared_to(m.at)<3.:
					notice(s,buddy,m,true,0)
					if buddy.hand==1 and buddy.touch_tick>=s.tick-1:
						s.events.append(["cloth",buddy.at,.73])
						buddy.farewell_until=s.tick+12+int(buddy.nerve*13.)%4

static func notice(s,other,subject,last,rank):
	other.look_at_tick=s.tick+1+rank*3+(int(other.nerve*24.)%3)
	other.look_at_point=subject.at
	other.parting=last
	# Keep the initial turn direction if the event is directly behind.
	var initial=angle_difference(other.heading,(subject.at-other.at).angle())
	other.glance_side=1. if initial>=.0 else -1.
	other.glance_size=1. if rank==0 else .63
	if rank==0 and not last and other.check_after<=s.tick and other.job==0 and other.speed>.72:
		other.check_until=other.look_at_tick+4
		other.check_after=s.tick+39

static func together(s,medic,patient):
	if medic.touch_tick<s.tick-1 or medic.touch_id!=medic.job:
		medic.touch_start=s.tick
		s.events.append(["cloth",medic.at,.94])
	medic.touch_tick=s.tick
	medic.touch_id=medic.job
	medic.pair_pos=patient.at
	patient.contact_tick=s.tick
	patient.pair_pos=medic.at

static func label(m,t):
	if m.lost:return "静止" if m.down>.99 else "失去平衡"
	if m.down>.01 and m.wounded<=0.:return "撑地起身"
	if m.wounded>0.:
		if m.down<.98:return "失去平衡"
		if m.dragged:return "拖行转移"
		if m.on_bed:return "担架转运"
		return "接受照护" if m.attended else "等待救助"
	if m.farewell_until>t:return "低头停留"
	if m.hand==3:return "拖行伤员"
	if m.hand==1 and m.touch_tick>=t-1:return "俯身照护" if m.work_pose>.6 else "屈膝靠近"
	if m.hand==1:return "赶往同伴"
	if m.look_at_tick<=t and t<m.look_at_tick+(16 if m.parting else 10):return "回望同伴"
	return ""

# Three extra texels per actor. The channels describe a short reaction,
# individual breathing and the actual position of a partner. The clips
# evaluate at render time so quarter-speed playback remains continuous.
static func write_pose(buf:PackedByteArray,w:int,m,p:Vector2,angle:float,t:float,down:float,identity:int,width:float):
	var has_fallen=m.wounded>0. or m.lost or down>.0
	var impact=t-m.hit_tick
	var age=t-m.look_at_tick
	var flinch=0.
	var glance=0.
	var recoil=0.
	var pause0=0.
	if impact>=0. and impact<9.:
		flinch=smoothstep(.0,1.08,impact)*(1.-smoothstep(1.43,6.65,impact))*(1.-down)
		if m.wounded<=0. and not m.lost:flinch*=.42+.58*(1.-m.hp)
	if not has_fallen and m.hand!=2 and age>=0. and age<22.:
		var turn=angle_difference(angle,(m.look_at_point-p).angle())
		if absf(turn)>2.62:turn=absf(turn)*m.glance_side
		var span=1.42 if m.parting else 1.
		var a=age/span
		var peak=m.glance_size*smoothstep(.0,3.8,a)*(1.-smoothstep(7.7,13.8,a))
		var busy=clampf((t-m.fired)*.47,.0,1.)
		glance=clampf(turn/1.53,-1.,1.)*peak*(.23+.77*busy)
		recoil=peak*(.64 if m.parting else 1.)
		if m.parting:pause0=smoothstep(.3,4.,age)*(1.-smoothstep(10.,19.8,age))
	buf[w+44]=roundi(flinch*255.)
	buf[w+45]=127+roundi(glance*127.)
	buf[w+46]=roundi(recoil*255.)
	buf[w+47]=roundi(pause0*255.)
	var breath=0.
	var guard0=0.
	var touch=0.
	var reach=0.
	var bearing=0.
	var response=0.
	var alive=0.
	var rising=m.rise_tick>=0 and t>=m.rise_tick-1. and m.wounded<=0. and not m.lost and down>.0
	if down>.01 and (m.wounded>0. or rising or (m.lost and m.lost_at>m.hit_tick+12)):
		var remain=1.-smoothstep(-.4,6.,t-m.lost_at) if m.lost else (smoothstep(.56,1.,down) if rising else 1.)
		var weight=smoothstep(.61,.96,down) if rising else smoothstep(.80,1.,down)
		var settled=weight*remain*(1.-m.height)
		var strain=t*(.28+.014*(identity%7))+identity*.82
		alive=settled
		breath=settled*smoothstep(-.77,1.,sin(strain+.37*sin(strain*.413)))*smoothstep(.0,6.,m.wounded)
		guard0=settled*smoothstep(3.,11.,impact)*(.69+.19*cos(strain*.39)+.12*sin(strain*1.17))
		if t-m.contact_tick<5.:
			var look=angle_difference(angle,(m.pair_pos-p).angle())
			response=clampf(look/1.24,-1.,1.)*(1.-smoothstep(.0,5.,t-m.contact_tick))*settled
	if m.touch_tick>=0 and t-m.touch_tick<7. and not has_fallen:
		var dv=(m.pair_pos-p).rotated(-angle)/width
		reach=clampf(dv.x/1.58,.0,1.)
		bearing=clampf(dv.y,-1.,1.)
		touch=smoothstep(-1.,4.7,t-m.touch_start)*(1.-smoothstep(.0,6.3,t-m.touch_tick))*smoothstep(.0,.69,m.work_pose)
	buf[w+48]=roundi(255.*breath)
	buf[w+49]=roundi(255.*guard0)
	buf[w+50]=roundi(255.*touch)
	buf[w+51]=255 if rising else 0
	buf[w+52]=roundi(255.*reach)
	buf[w+53]=127+roundi(127.*bearing)
	buf[w+54]=127+roundi(127.*response)
	buf[w+55]=roundi(255.*alive)
