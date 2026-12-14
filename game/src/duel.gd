extends RefCounted
## Camera controls for a short match. Movement, shots, health and sound use
## the normal match code. No scripted hits or forced victor.
const MAX_TIME=450
var cars=[]
var side=0
var broad=false
var automatic=false
var turn=.0
var distance=7.1
var speed=0
var waiting=false
var last_cut=0
var ended_at=-1
var result=-1
var focus_y=.0

func setup(s,team,y=.0):
	focus_y=y
	s.units.clear()
	s.editing=false
	s.serial=0
	s.events.clear()
	s.dispatch.clear()
	s.fleet.mobile.clear()
	for car in s.fleet.cars:
		if car.kind>=2:s.fleet.armor.take_out(s,car,true)
		else:car.active=false
		car.auto=false
		car.path.clear()
		car.disabled=false
		car.eta=0.
	for i in 2:
		var sign0=2*i-1
		var v=s.fleet.car(i,4)
		s.fleet.armor.activate(s,v,Vector2(58.*sign0,y))
		cars.append(v)
		v.auto=false
		s.fleet.order(s,v,"move",Vector2(39.*sign0,y))
		var squad=s.spawn(i,0,Vector2(44.*sign0,y+7.*sign0),1)
		s.move([squad],Vector2(32.*sign0,y+6.*sign0))
	s.fleet.mobile=cars.duplicate()
	s.refresh_numbers()
	s.events.clear()
	side=team

func advance(s):
	if result>=0:return
	s.step()
	if ended_at<0 and (not cars[0].active or not cars[1].active or s.tick>=MAX_TIME or s.winner>=0):
		ended_at=s.tick
	if ended_at>=0 and (s.tick-ended_at>=15 or s.winner>=0):
		var diff=cars[0].hp-cars[1].hp
		result=2 if absf(diff)<.1 else int(diff<.0)

func cut(team):
	side=team
	broad=false
	turn=.0
	distance=7.1
