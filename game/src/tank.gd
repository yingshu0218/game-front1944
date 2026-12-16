extends RefCounted
## Two independent tracks in the board-game timeline. Values use only the
## village map, the existing vitality scores and a 10 Hz simulation clock.
const KIND=4
const TITLE=["M4 谢尔曼","四号坦克"]
const SHORT=["谢尔曼","四号坦克"]
const MAIN_SPAN=132.
const SECOND_SPAN=84.
const RESET=3.55
const TIP=[3.63,4.18]
var rounds=0
var pulses=0
var impacts=0
var last_main=-200
var last_secondary=-200
var head=.0
var prev_head=.0
var primary=-1
var secondary=-1
var next_scan=0
var next_group=0
var left=0
var pending=[]
var secondary_range=-1.

func start(angle):
	head=angle
	prev_head=angle

func mounted(v,at):
	return at+Vector2(.22,0.).rotated(v.angle)+Vector2(-.38,-.37).rotated(v.top)

func update(s,v,army):
	var field=s.contact_system
	var t=s.tick
	prev_head=head
	var aim=field.point(s,v.team,primary)
	var aim2=field.point(s,v.team,secondary)
	var checking=t>=next_scan
	if checking:
		next_scan=t+4
		var candidate=field.find_car(s,v.team,v.body,MAIN_SPAN)
		if candidate!=-1:primary=candidate
		elif not aim.is_finite() or not field.legal(s,v.body,aim,MAIN_SPAN):
			primary=field.find_infantry(s,v.team,v.body,MAIN_SPAN,t/4+v.team)
		aim=field.point(s,v.team,primary)
		if not aim2.is_finite() or not field.legal(s,v.body,aim2,SECOND_SPAN):
			secondary=field.find_infantry(s,v.team,v.body,SECOND_SPAN,t/3+v.team*11)
			aim2=field.point(s,v.team,secondary)
	var valid=aim.is_finite() and field.legal(s,v.body,aim,MAIN_SPAN)
	var valid2=aim2.is_finite() and field.legal(s,v.body,aim2,SECOND_SPAN)
	v.contact=valid or valid2
	v.range_now=v.body.distance_to(aim) if valid else -1.
	secondary_range=v.body.distance_to(aim2) if valid2 else -1.
	if v.contact:v.state="交战中"
	v.aim=(aim-v.body).angle() if valid else v.angle
	if not valid:primary=-1
	elif v.cool<.01 and absf(angle_difference(v.top,v.aim))<.055:
		# A scene cue and a deferred board effect. A camera cut, a skipped
		# frame or muting the game cannot change whether the effect resolves.
		var flight=2+roundi(3.*v.range_now/MAIN_SPAN)
		v.cool=RESET+s.rng.randf_range(-.24,.24)
		v.flare=.34
		army.contests[v.team]+=1
		field.car_rounds[v.team]+=1
		rounds+=1
		last_main=t
		var nose=v.body+Vector2(.22,0.).rotated(v.angle)+Vector2.from_angle(v.top)*TIP[v.team]
		s.events.append(["vehicle_shot",v.body,aim,v.team,KIND,primary<0,t,"main",nose,2.61,flight])
		pending.append([t+flight,aim,primary,v.body,field.falloff(v.range_now,MAIN_SPAN)])
	var turn=(aim2-mounted(v,v.body)).angle() if valid2 else v.top
	head=rotate_toward(head,turn,.32)
	if not valid2:
		secondary=-1
		left=0
		return
	if t<next_group or absf(angle_difference(head,turn))>.102:return
	if left==0:left=s.rng.randi_range(5,8)
	left-=1
	next_group=t+(1 if left>0 else s.rng.randi_range(10,17))
	var quality=field.falloff(secondary_range,SECOND_SPAN)
	var landing=field.Landing.sample(s,v.body,aim2,.26*quality,s.rng.randf(),-100-v.team,field.target_height(secondary))
	var hit=landing.w==field.Landing.ACTOR
	var nose2=mounted(v,v.body)+Vector2.from_angle(head)*.92
	s.events.append(["vehicle_shot",v.body,aim2,v.team,KIND,hit,t,"mount",nose2,3.396,0,landing])
	last_secondary=t
	pulses+=1
	field.car_rounds[v.team]+=1
	if hit:
		var u=field.by_id[secondary/field.BLOCK]
		var m=u.people[secondary%field.BLOCK]
		u.contact=true
		s.apply_pressure(u,m,s.rng.randf_range(.33,.56)*quality,false,.58)

func resolve(s,v):
	if pending.is_empty() or pending[0][0]>s.tick:return
	var action=pending.pop_front()
	var place=action[1]
	var tag=action[2]
	var field=s.contact_system
	var blocked=s.sight.clip(action[3],place)
	if blocked.distance_squared_to(place)>.001:
		s.events.append(["tank_bloom",blocked,false,v.team,s.tick])
		return
	var touched=false
	if tag<0:
		var other=s.fleet.car(1-v.team,-tag)
		if other.active and other.hp>0 and other.body.distance_squared_to(place)<16.:
			other.hp=maxf(0.,other.hp-s.rng.randf_range(24.,33.)*(.54+.46*action[4]))
			other.flash=.48
			touched=true
	# A small, bounded story beat around the marked tile, never through scenery.
	var neighbors=[]
	for u in s.units:
		if u.team==v.team or u.aboard or u.alive<=0 or u.pos.distance_to(place)>u.extent+3.7:continue
		for i in range(u.front,u.people.size()):
			var m=u.people[i]
			if m.wounded>0 or m.lost:continue
			var d=place.distance_to(m.at)
			if d<3.65 and s.sight.clear(place,m.at) and s.sight.clear(action[3],m.at):
				neighbors.append([d,u,m])
	neighbors.sort_custom(func(a,b):return a[0]<b[0])
	for j in mini(4,neighbors.size()):
		var pair=neighbors[j]
		var score=lerpf(1.48,.085,smoothstep(.35,3.65,pair[0]))
		s.apply_pressure(pair[1],pair[2],score*(.82+.18*action[4]),false,.82,true)
	if touched or not neighbors.is_empty():impacts+=1
	s.events.append(["tank_bloom",place,touched,v.team,s.tick])
