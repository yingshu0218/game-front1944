extends RefCounted
## A non-combat driving session runs the actual match fleet on the original
## terrain. Controls and the demonstration issue the same driver requests.
const Model=preload("res://src/simulation.gd")
const Drive=preload("res://src/rolling.gd")
const START=Vector2(-80.,-.4)
var car
var loaded=false
var automatic=true
var step_no=0
var stage=0
var elapsed=0.
var came_to_stop=false
var distance=-1.
var start_kmh=.0
var initial_time=.0
var bearing=-.61
var throttle=0.
var wheel=.0
var braking=false

func setup(s,k,demo,team=0):
	s.editing=false
	s.units.clear()
	s.tick=0
	s.age=0.
	s.events.clear()
	s.dispatch.clear()
	s.refresh_numbers()
	for other in s.fleet.cars:
		other.active=false
		other.disabled=false
		other.auto=false
		other.path.clear()
		other.eta=0.
	car=s.fleet.car(team,k)
	car.active=true
	car.drive=Drive.new()
	car.drive.manual=true
	car.drive.test_load=.92 if k==0 and loaded else 0.
	car.pos=START
	car.prev=START
	car.body=START
	car.old_body=START
	car.dest=START
	car.angle=.0
	car.old_angle=.0
	car.top=.0
	car.last_top=.0
	car.speed=.0
	car.travel=.0
	car.wheels=.0
	s.fleet.mobile=[car]
	automatic=demo
	step_no=0
	stage=0
	elapsed=.0
	initial_time=.0
	came_to_stop=false
	distance=-1.
	start_kmh=.0
	throttle=0.
	wheel=.0
	braking=false

func label():
	if car.drive.last_block>0.:return "受阻，请倒车或复位"
	if not automatic:return "手动驾驶"
	return ["准备起步","直线加速","减速停车","停车回稳","转向演示","试车完成"][stage]

func set_request(gas,steering,pedal):
	throttle=gas
	wheel=steering
	braking=pedal
	var m=car.drive
	m.handbrake=braking
	m.target_speed=.0 if pedal else 11.4*Model.Fleet.Armor.PACE[car.kind]*gas
	m.target_turn=steering
	if car.kind>=4 and m.velocity<-.1:m.target_turn*=-1.

func demo():
	var m=car.drive
	var top=11.4*Model.Fleet.Armor.PACE[car.kind]
	var goal=minf(8.,top*.93)
	if stage==0 and step_no>=7:next_stage()
	if stage==1 and car.speed>=goal-.001 and elapsed>=4.5:next_stage()
	if stage==2 and car.speed<.001:next_stage()
	if stage==3 and elapsed>=2.3:next_stage()
	if stage==4 and (car.angle< -1.32 or elapsed>=5.):next_stage()
	match stage:
		0,2,3,5:set_request(0.,0.,true)
		1:set_request(goal/top,0.,false)
		4:set_request(0. if car.kind>=4 else 3.65/top,-1.,false)

func next_stage():
	stage+=1
	elapsed=.0

func advance(s,gas=.0,steer=.0,pedal=false):
	if absf(gas)+absf(steer)>.01 or pedal:automatic=false
	if automatic:demo()
	else:set_request(gas,steer,pedal)
	var m=car.drive
	var speed_before=car.speed
	var previous_brake=m.brake
	s.tick+=1
	s.age=s.tick*.1
	s.fleet.step(s)
	if car.kind>=2:
		car.last_top=car.old_angle
		car.top=car.angle
	if m.brake and not previous_brake and speed_before>.25 and (not automatic or stage==2):
		distance=.0
		start_kmh=speed_before*3.6
		initial_time=s.age-.1
		came_to_stop=false
	if distance>=.0 and not came_to_stop:
		distance=m.stopped_m
		if car.speed<.001:came_to_stop=true
		elif not m.brake:distance=-1.
	step_no+=1
	elapsed+=.1
