extends RefCounted
## Planar chassis model. The same integrator drives the player and the AI.
## Distances in map metres. These are tuning profiles for the six game meshes.
const BASE=[3.73,3.73,3.20,2.95,0.,0.]
const ARM=[1.63,1.63,1.66,.93,0.,0.]
const SPAN=[1.103,1.103,1.045,1.117,1.331,1.57]
const MASS=[4.1,3.65,5.1,7.8,19.5,32.2]
const PUSH=[12.3,11.9,17.4,19.5,41.,53.]
const BRAKE=[18.8,17.9,24.3,32.2,70.,101.]
const ANGLE=[.62,.63,.61,.654,.0,.0]
const RATE=[1.49,1.52,1.65,1.32,.88,.61]
const DT=.02
var velocity:=0.
var previous_velocity:=0.
var acceleration:=0.
var steer:=0.
var old_steer:=0.
var yaw_rate:=0.
var rims:=Vector2.ZERO
var old_rims:=Vector2.ZERO
var spin:=0.
var old_spin:=0.
var bounce:=Vector3.ZERO
var old_bounce:=Vector3.ZERO
var damper:=Vector3.ZERO
var grip:=1.
var load_t:=0.
var gear:=1
var brake:=false
var rpm:=.0
var touched:=false
var road:=true
var manual:=false
var target_speed:=0.
var target_turn:=0.
var test_load:=.0
var handbrake:=false
var reverse_for:=0.
var reverse_side:=0.
var stuck:=0.
var side_shift:=0.
var passed:=Vector2.ZERO
var best_distance:=INF
var stall_time:=0.
var escape_count:=0
var last_block:=0.
var pickup:=Vector2.ZERO
var escape_gear:=-1.
var escape_cooldown:=0.
var start_brake:=Vector2.ZERO
var stopping:=false
var stopped_m:=0.
var total:=0.

func new_goal(p):
	passed=p
	best_distance=INF
	stall_time=0.
	escape_count=0
	reverse_for=0.
	stuck=0.
	side_shift=0.
	escape_cooldown=.0

func brake_force(k):
	return BRAKE[k]/(MASS[k]+load_t)*grip

func prepare(fleet,v):
	previous_velocity=velocity
	old_steer=steer
	old_spin=spin
	old_rims=rims
	old_bounce=bounce
	v.wheels=v.travel
	v.old_body=v.body
	v.prev=v.pos
	v.old_angle=v.angle
	road=fleet.is_road(v.pos)
	grip=move_toward(grip,1. if road else (.88 if v.kind>=3 else .735),.078)
	load_t=.092*v.unit.alive if v.loaded() else test_load
	touched=false
	escape_cooldown=maxf(0.,escape_cooldown-.1)
	last_block=maxf(0.,last_block-.1)

func integrate(fleet,s,v,top:float):
	var k=v.kind
	var tracks=k>=4
	var payload=MASS[k]+load_t
	var lateral=(3.88 if not tracks else 2.92)*grip
	var tractive=PUSH[k]/payload
	var hard_limit=top*(1. if road else (.79 if k>=3 else .665))
	var desired=clampf(target_speed,-minf(hard_limit,.364*top),hard_limit)
	var turn=clampf(target_turn,-1.,1.)
	if desired*velocity<-.001:desired=0.
	var braking=absf(desired)<absf(velocity)-.055 or desired==0. and absf(velocity)>.005
	brake=braking and (not manual or handbrake or absf(target_speed)>.01)
	if brake and not stopping:
		stopping=true
		start_brake=v.pos
		stopped_m=.0
	elif not braking and absf(desired)>.2:
		stopping=false
	var old_pos:Vector2=v.pos
	var old_rot:float=v.angle
	var ds=.0
	var dpsi=.0
	var sprung=Vector3.ZERO
	var net=.0
	var side=.0
	for n in 5:
		var speed=absf(velocity)
		var prev=velocity
		var forward=signf(velocity) if speed>.001 else signf(desired)
		var power=tractive/(1.+.88*pow(speed/top,2.))
		var drag=(.127+.0039*speed*speed)+(.0 if road else (.32 if tracks else .47))
		var drive=maxf(.32,power-drag)
		var balance=clampf(absf(yaw_rate*velocity)/lateral,0.,1.)
		var friction=sqrt(maxf(.28,1.-balance*balance*.72))
		var stop=brake_force(k)*friction
		var want=clampf((absf(desired)-speed)*6.5,-stop,drive)*forward
		if manual and absf(target_speed)<.001 and not handbrake:want=-forward*minf(stop,.49+drag)
		if absf(desired)<.01 and speed<.14:want=-forward*minf(stop,1.15)
		acceleration=move_toward(acceleration,want,(20. if braking else 10.)*DT)
		velocity+=acceleration*DT
		if velocity*prev<=0. and (speed>.001 or desired==0.) or (absf(velocity)<.023 and absf(desired)<.01):
			velocity=0.
			acceleration=0.
		var mean=.5*(prev+velocity)
		var step=DT*mean
		var yaw_step=.0
		if tracks:
			# Equal and opposite track motion allows a pivot at zero road speed.
			var limit=minf(RATE[k],lateral/maxf(absf(mean),.2))
			yaw_rate=move_toward(yaw_rate,turn*limit,DT*(1.93 if k==4 else 1.32))
			yaw_rate=clampf(yaw_rate,-limit,limit)
			yaw_step=yaw_rate*DT
		else:
			var limit=minf(ANGLE[k],atan(BASE[k]*lateral/maxf(.25,mean*mean)))
			steer=move_toward(steer,clampf(turn*ANGLE[k],-limit,limit),RATE[k]*DT)
			steer=clampf(steer,-limit,limit)
			yaw_rate=mean*tan(steer)/BASE[k]
			yaw_step=DT*yaw_rate
		# Integrate the rear bogie, then recover the centre of the model.
		var half=v.angle+.5*yaw_step
		var along=Vector2.from_angle(half)
		v.pos+=along*step+Vector2(-along.y,along.x)*(2.*ARM[k]*sin(.5*yaw_step))
		v.angle=wrapf(v.angle+yaw_step,-PI,PI)
		ds+=step
		dpsi+=yaw_step
		net+=(velocity-prev)*10.
		side+=mean*yaw_rate*.2
	if absf(ds)+absf(dpsi)>.00001 and not fleet.clear_body(s,v,v.pos,v.angle):
		# A hard contact dissipates velocity. Neither body gets moved sideways.
		v.pos=old_pos
		v.angle=old_rot
		net=-clampf(previous_velocity*10.,-7.,7.)
		side=0.
		velocity=0.
		acceleration=0.
		yaw_rate=0.
		touched=true
		last_block=.75
		ds=0.
		dpsi=0.
	v.body=v.pos
	v.speed=absf(velocity)
	v.travel+=ds
	if not tracks:
		var rear=Vector2(ds+SPAN[k]*dpsi,ds-SPAN[k]*dpsi)
		for index in 2:
			rims[index]+=signf(ds)*Vector2(rear[index],BASE[k]*dpsi).length()
	spin+=dpsi
	total+=absf(ds)
	if stopping:stopped_m+=absf(ds)
	var gear_target=clampi(1+floori(v.speed/(.26*top)),1,4)
	if gear_target>=gear or v.speed<(gear-1)*.26*top-.43:gear=gear_target
	var demand=clampf(absf(acceleration)/tractive,0.,1.) if not brake else 0.
	rpm=lerpf(rpm,clampf(.17+.49*v.speed/(.25*top*gear)+.27*demand+.21*absf(yaw_rate),.0,1.),.43)
	# Body in local axes. Pitch about z, roll about x, heave about y.
	var scale=1.-.078*k
	var rough=(.23 if road else 1.)*smoothstep(.0,4.2,v.speed)
	var bump=(sin(v.travel*1.52)+.53*sin(v.travel*3.48))*.018*rough
	sprung=Vector3(side*.018*scale+.32*bump,bump-.019*load_t,net*.0107*scale+.48*bump)
	for j in 5:
		damper+=((sprung-bounce)*101.-damper*13.8)*DT
		bounce+=damper*DT

func caption():
	if touched:return "受阻"
	if brake and absf(velocity)>.06:return "制动"
	if velocity<-.06:return "倒车"
	if absf(velocity)<.06:return "原地转向" if absf(yaw_rate)>.05 else "驻停"
	return "%d 挡"%gear
