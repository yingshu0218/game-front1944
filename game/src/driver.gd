extends RefCounted
## Route follower. Produces speed and steering requests, never edits a transform.
const Rolling=preload("res://src/rolling.gd")

static func course(v):
	var m=v.drive
	while v.path.size()>1:
		var b=v.path[0]
		var leg=b-m.passed
		var distance=v.pos.distance_to(b)
		var close=clampf(1.65+.24*v.speed,1.65,3.54)
		if distance>close and (leg.dot(v.pos-b)<0. or distance>8.):break
		m.passed=b
		v.path.remove_at(0)
	var head=v.path[0]
	var point=Geometry2D.get_closest_point_to_segment(v.pos,m.passed,head) if m.passed!=head else head
	var arm=Rolling.ARM[v.kind]
	var peek=3.45+arm*.74+.48*v.speed
	var speed_limit=100.
	var remaining=0.
	var aim=v.dest
	var got=false
	var num=v.path.size()
	var leg=(head-m.passed).normalized()
	var limit=m.brake_force(v.kind)*.79
	for i in num:
		var q=v.path[i]
		var axis=q-point
		var dist=axis.length()
		if not got and remaining+dist>peek:
			aim=point+axis.normalized()*(peek-remaining)
			got=true
		remaining+=dist
		if i+1<num:
			var next=(v.path[i+1]-q).normalized()
			if dist>.0:leg=axis/dist
			var corner=clampf(1.-leg.dot(next),0.,2.)
			if corner>.04:
				var allowed=clampf(3.82/sqrt(corner),1.,10.5)
				var room=maxf(0.,remaining-3.75)
				speed_limit=minf(speed_limit,sqrt(allowed*allowed+2.*limit*room))
			leg=next
		point=q
		if remaining>38. and got:break
	var left=maxf(remaining,v.pos.distance_to(v.dest))
	# Anticipate both braking distance and one sample of control latency.
	speed_limit=minf(speed_limit,minf(sqrt(2.*limit*maxf(0.,left-.27-.20*v.speed)),maxf(.58,left*1.48)))
	if left<.64:speed_limit=0.
	if left>1. and speed_limit<.51:speed_limit=.51
	if aim.distance_squared_to(v.pos)<1. and num>1:aim=v.path[1]
	return Vector4(aim.x,aim.y,speed_limit,left)

static func traffic(fleet,v,along,aim,cap):
	var m=v.drive
	var normal=Vector2(-along.y,along.x)
	var shift=.0
	var nearest=INF
	var axle=aim-v.pos
	var limit=cap
	for other in fleet.mobile:
		if other==v:continue
		var q=other.pos-v.pos
		if q.length_squared()>1225.:continue
		var forward=q.dot(along)
		if forward< -5.3:continue
		var apart=q.dot(normal)
		if absf(apart)>6.55:continue
		var their=Vector2.from_angle(other.angle)*(-1. if other.drive.velocity<0 else 1.)
		var dot=along.dot(their)
		var rolling=other.speed>.27 or (not other.path.is_empty() and other.drive.stuck<1.)
		var parked_ahead=(dot>.73 and forward>.0 and other.dest.distance_to(other.pos)<12. and (v.dest-other.dest).dot(along)>4. and absf(along.cross(v.dest-other.dest))<4.)
		if parked_ahead:rolling=false
		if not rolling and forward>4. and (v.dest-v.pos).dot(along)<forward-4.1:continue
		if dot>.73 and rolling and forward>0. and absf(apart)<3.74:
			var safe=maxf(0.,forward-7.81-.35*v.speed)
			limit=minf(limit,sqrt(safe*6.35+pow(other.speed*maxf(.0,dot),2.)))
			continue
		if forward>0 and absf(dot)<.71 and rolling:
			var cross_a=along.cross(their)
			var to_cross=q.cross(their)/cross_a
			var from_cross=q.cross(along)/cross_a
			if from_cross>0. and to_cross>0. and from_cross<14.:
				var eta=to_cross/maxf(1.5,v.speed)
				var incoming=from_cross/maxf(1.5,other.speed)
				if absf(eta-incoming)<2. and (eta>incoming+.15 or (absf(eta-incoming)<=.15 and v.team*6+v.kind>other.team*6+other.kind)):
					limit=minf(limit,sqrt(6.7*maxf(0.,to_cross-6.1)))
				continue
		var oncoming=dot<-.71 and rolling
		if forward>minf(35.,(23.+v.speed*2.35) if oncoming else (15.7+v.speed*.98)) or forward>nearest:continue
		var coming_back=apart-axle.dot(normal)*clampf(forward/maxf(1.,axle.length()),0.,1.)
		if minf(absf(apart),absf(coming_back))>5.9 and absf(m.side_shift)<.5:continue
		var hand=1. if apart<.58 else -1.
		if oncoming and absf(apart)<1.1:hand=1.
		if absf(m.side_shift)>.4 and forward<9.:hand=signf(m.side_shift)
		var extra=2.78 if oncoming else 4.68
		if absf(apart)>3.4 and absf(m.side_shift)<.16:continue
		shift=hand*clampf(extra+hand*coming_back*(.0 if oncoming else .37),.0,5.4)
		nearest=forward
		if forward>6. and absf(apart)<3.22:
			limit=minf(limit,maxf(2.6 if oncoming else 1.65,(forward-6.)*.63))
		if forward>4. and v.pos.distance_to(v.dest)<6. and v.dest.distance_to(other.pos)>7.55:shift=0.
	m.side_shift=move_toward(m.side_shift,shift,.78 if absf(shift)>.0 else .54)
	var shifted=aim+normal*m.side_shift
	return Vector3(shifted.x,shifted.y,limit)

static func request(fleet,s,v,top):
	var m=v.drive
	m.target_speed=0.
	m.target_turn=0.
	if v.path.is_empty():return
	var k=v.kind
	var tracks=k>=4
	var plan=course(v)
	var aim=Vector2(plan.x,plan.y)
	var axis=Vector2.from_angle(v.angle)
	var gap=v.pos.distance_to(v.dest)
	var dist=plan.w
	var cap=minf(top,plan.z)
	var delta=aim-v.pos
	if gap<1.10 and v.path.size()<=2 or (gap<1.9 and m.stall_time>1.6):
		if v.speed<.12 and absf(m.yaw_rate)<.11:
			v.path.clear()
			m.side_shift=0.
		return
	if v.speed<.26 and absf(m.yaw_rate)<.21:m.stuck+=.1
	else:m.stuck=0.
	if gap<m.best_distance-.66:
		m.best_distance=gap
		m.stall_time=.0
	else:m.stall_time+=.1
	if m.reverse_for>0.:
		if not tracks and v.speed<.12 and absf(m.steer-m.reverse_side*Rolling.ANGLE[k])>.07 and m.escape_cooldown>.0:
			m.target_turn=m.reverse_side
			return
		m.reverse_for-=.1
		m.target_speed=2.64*m.escape_gear
		m.target_turn=m.reverse_side
		if m.reverse_for<=0. or (m.last_block>.6 and m.escape_cooldown<=.0):
			fleet.recover_route(s,v)
			m.stuck=0.
			m.reverse_for=0.
			m.stall_time=0.
		return
	var angle=axis.angle_to(delta)
	if m.stuck>1.3 or m.stall_time>6. and v.speed<1.6:
		if gap<(5.4 if v.kind<2 else 4.85) and v.speed<.15:
			v.path.clear()
			return
		m.escape_count+=1
		m.stuck=.0
		m.stall_time=.0
		fleet.recover_route(s,v)
		if m.last_block>.0 or m.escape_count%3!=1:
			fan(fleet,s,v,angle)
		return
	# A wheel vehicle must roll to change heading. Back into close parking
	# spots and use a reverse arc for a longer U-turn.
	var backing=not tracks and (absf(angle)>2.10 or (m.velocity<-.05 and absf(angle)>1.63))
	if backing and gap>11. and m.velocity<.1 and m.escape_cooldown<=.0:
		m.escape_count+=1
		fan(fleet,s,v,angle,true)
		return
	var lane=traffic(fleet,v,-axis if backing else axis,aim,cap)
	delta=Vector2(lane.x,lane.y)-v.pos
	cap=lane.z
	angle=axis.angle_to(delta)
	var angle_abs=absf(angle)
	if tracks:
		var turn_limit=minf(Rolling.RATE[k],2.92*m.grip/maxf(.25,v.speed))
		var goal=clampf(angle*(1.79+.18*v.speed),-turn_limit,turn_limit)
		m.target_turn=goal/turn_limit
		m.target_speed=cap*(1.-smoothstep(.26,1.34,angle_abs))
		if angle_abs>.38:m.target_speed=minf(m.target_speed,2.88/maxf(.15,absf(goal)))
		return
	var arm=Rolling.ARM[k]
	var offset=axis.cross(delta)
	var x=axis.dot(delta)
	var denom=delta.length_squared()+2.*arm*x
	var curve=2.*offset/maxf(.31*delta.length_squared(),denom)
	if backing:
		var bend=axis.angle_to(-delta)
		curve=-2.*sin(bend)/maxf(2.4,delta.length())
		cap=minf(cap,3.32)
	elif x<0.:
		curve=signf(angle)*.35
	var steer=atan(curve*Rolling.BASE[k])
	m.target_turn=clampf(steer/Rolling.ANGLE[k],-1.,1.)
	var bend_speed=sqrt(3.56*m.grip/maxf(.002,absf(curve)))
	cap=minf(cap,bend_speed)
	if angle_abs>.79 and not backing:cap=minf(cap,3.67)
	if not backing and angle_abs>1.56 and gap<6.0:cap=minf(cap,1.82)
	m.target_speed=cap*(-1. if backing else 1.)

# Roll out short arcs on the clearance map. Each candidate starts from the
# actual body. A blocked road never authorizes a sideways jump.
static func free_arc(fleet,s,v,curvature,gear,limit,forecast=false):
	var p=v.pos
	var rot=v.angle
	var dist=.0
	var arm=Rolling.ARM[v.kind]
	var h=1.16 if forecast else .56
	var span=h*gear
	var turn=span*curvature
	var initial=Vector2.from_angle(rot)
	while dist<limit:
		var heading=Vector2.from_angle(rot+turn)
		var next=p+Vector2.from_angle(rot+.5*turn)*span+(heading-initial)*arm
		var time=(dist+h)/maxf(2.,v.speed) if forecast else 0.
		if not fleet.clear_body(s,v,next,rot+turn,time):return dist
		p=next
		initial=heading
		rot+=turn
		dist+=h
	return dist

static func fan(fleet,s,v,angle,uturn=false):
	var m=v.drive
	var tracks=v.kind>=4
	var best=-INF
	var preferred=-signf(angle) if absf(angle)>.21 else (1. if m.escape_count%2 else -1.)
	var wheelbase=Rolling.BASE[v.kind]
	for gear in [-1.,1.]:
		for side in [preferred,.0,-preferred,preferred*.54,-preferred*.54]:
			var curve=tan(side*Rolling.ANGLE[v.kind])/wheelbase if not tracks else side*Rolling.RATE[v.kind]*.43
			var distance=free_arc(fleet,s,v,curve,gear,6.1)
			if distance<(.84 if m.escape_count>2 else 1.21):continue
			var signed_turn=curve*gear*minf(4.5,distance)
			var score=distance-absf(wrapf(angle-signed_turn,-PI,PI))*1.65
			if m.escape_count>=3:
				# Alternate the exit arc instead of repeating a failed manoeuvre.
				var variant=(m.escape_count/2)%4
				if variant==1 or variant==3:score+=side*preferred*(3.25 if variant==1 else -3.25)
				elif variant==2:score-=absf(side)*3.
			if uturn and gear<0.:score+=1.36
			if not uturn and gear>0. and absf(angle)<1.76:score+=1.7
			if score<=best:continue
			best=score
			m.escape_gear=gear
			m.reverse_side=side if not tracks else side*gear
			m.reverse_for=clampf((distance-.42)/2.64+.12,.62,2.38)
			m.escape_cooldown=.65
	if best==-INF:
		m.escape_cooldown=1.8
		m.reverse_side=.0
		m.reverse_for=.0

static func clearance(fleet,s,v):
	var m=v.drive
	if m.reverse_for>0. or v.speed<1.8 or absf(m.target_speed)<1.6:return
	var distance=v.speed*v.speed/(2.*m.brake_force(v.kind))+.29*v.speed+1.6
	var curvature=tan(m.steer*.35+.65*m.target_turn*Rolling.ANGLE[v.kind])/Rolling.BASE[v.kind] if v.kind<4 else m.yaw_rate/m.velocity
	var cap=3.88*m.grip/(v.speed*v.speed)
	var free=free_arc(fleet,s,v,clampf(curvature,-cap,cap),signf(m.velocity),distance,true)
	if free<distance:
		var speed=sqrt(1.84*m.brake_force(v.kind)*maxf(0.,free-.2*v.speed-.62))
		m.target_speed=signf(m.target_speed)*minf(speed,absf(m.target_speed))
