extends RefCounted
## A short sandbox drill, using the real march solver, posture and animation.
## Only the initial formation and timed orders are specified here.
const START=Vector2(-66.,-6.)
const LENGTH=148
const BEATS=[0,32,49,78,105]
const PARTS=["起步与跑动","收步与示意","跪下与卧倒","交替匍匐","撑起与再出发"]
var group
var actor
var section=0

func setup(s):
	s.units.clear()
	for car in s.fleet.cars:
		if car.kind>=2:s.fleet.armor.take_out(s,car,true)
		else:car.auto=false
	s.editing=false
	s.spawn(1,2,Vector2(103.,-40.),1).auto=false
	group=s.spawn(0,0,START,1)
	group.auto=false
	group.stance=s.Pose.TALL
	var stagger=[[-4.7,-3.1],[-3.4,-5.7],[.15,-7.3],[2.65,-4.75],[-1.95,-3.5],[-5.7,-.35],[-2.9,.13],[.2,.24],[.0,-3.28],[3.5,-1.7],[-6.9,-4.1],[-5.8,2.7]]
	for i in group.people.size():
		var m=group.people[i]
		m.slot=Vector2(stagger[i][0],stagger[i][1])
		m.at=group.pos+m.slot
		m.prev=m.at
	group.lead=7
	actor=group.people[group.lead]
	group.people[0].duty=actor.duty
	actor.duty="班长"
	s.refresh_numbers()
	s.dispatch.clear()
	section=0

func advance(s):
	match s.tick:
		5:s.move([group],START+Vector2(28.,0.))
		34:s.command([group],"hold")
		49:group.stance=s.Pose.LOW
		61:group.stance=s.Pose.GROUND
		76:s.move([group],START+Vector2(28.,0.))
		102:s.command([group],"hold")
		106:group.stance=s.Pose.LOW
		116:group.stance=s.Pose.TALL
		128:s.move([group],START+Vector2(30.,0.))
	s.step()
	for k in BEATS.size():
		if s.tick>=BEATS[k]:section=k
