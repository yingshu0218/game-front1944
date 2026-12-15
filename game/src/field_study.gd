extends RefCounted
## Small isolated scenes for the motion viewer. The setup and the incident
## time are scripted here only. The live sim handles gait, care and recovery.
const Body=preload("res://src/reaction_motion.gd")
const FORMS=[3,4,2,5,6,0,7,1,2]
const PARTS=["踉跄","侧倒","跪落","仰倒","伏地","蜷身","撑地","后坐","救护"]
const CUES=[14,13,14,13,19,14,15,26,14]
const SPAN=[41,40,43,40,47,42,42,54,96]
const ANGLE=[.255,-.43,-.43,-.16,.48,-.25,.76,-.32,.25]
const TITLES=["跑动中失衡","停步时侧转","单膝跪落","卸力仰倒","伏地收臂","屈腿侧卧","前扑撑地","跛行与后坐","同伴照护与起身"]
var actor
var group
var section=0
var friend=null
var waiting=false

func setup(s,n):
	section=n
	s.units.clear()
	s.serial=0
	s.events.clear()
	s.dispatch.clear()
	s.editing=false
	for v in s.fleet.cars:
		v.active=false
		v.auto=false
		v.disabled=false
		v.path.clear()
	s.fleet.mobile.clear()
	var team=n%2
	var dir=Vector2(1.-2.*team,0.)
	var point=Vector2(-64.,-6.)
	s.spawn(1-team,2,Vector2(116.,-74.),1).auto=false
	group=s.spawn(team,0,point,1)
	group.auto=false
	group.aid_after=150
	actor=group.people[0]
	for k in group.people.size():
		var person=group.people[k]
		person.slot=Vector2(-4.1-k%3*2.1,-3.5-(k/3)*2.16)
		if k==0:person.slot=Vector2.ZERO
		if k==1 and n==8:person.slot=Vector2(-1.55,-1.33)
		person.at=s.nearest(point+person.slot)
		person.prev=person.at
		person.start_at=0
	if n==8:
		friend=group.people[1]
		group.aid_after=0
		# The pre-existing aid buff is used once a companion reaches the patient.
	else:friend=null
	group.stance=s.Pose.TALL
	if n in [2,5,8]:group.stance=s.Pose.LOW
	if n==4:group.stance=s.Pose.GROUND
	if n in [0,6,7]:s.move([group],point+dir*16.)
	s.refresh_numbers()
	s.events.clear()

func advance(s):
	var t=s.tick
	if section==7 and t==4:
		s.apply_pressure(group,actor,.57,false,.15)
	if t==CUES[section]:
		actor.hit_tick=t
		actor.hp=.0
		actor.preview_form=FORMS[section]
		var final_loss=section in [1,3,5,7]
		if final_loss:
			actor.lost=true
			actor.fall=t+13
			s.fallen[group.team]+=1
		else:actor.wounded=16.
		s.Reactions.event(s,group,actor,final_loss)
		s.refresh_numbers()
	if section==8:
		if actor.attended and group.aid<=0.:group.aid=4.2
		if actor.rise_tick>=0 and t==actor.rise_tick+3:group.stance=s.Pose.TALL
		if actor.rise_tick>=0 and t==actor.rise_tick+10:s.move([group],group.pos+Vector2(9.,0.))
	s.step()
