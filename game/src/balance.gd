extends RefCounted
## Boots that support a standing turn stay in map space. The other boot lifts,
## turns and sets down before the support leg can move. Timings are a count of
## simulation samples, independent of which actor is currently on camera.
const SCALE=1.14
const OFF=Vector4(0.,0.,0.,-1.)
const NEUTRAL_R=Vector2(-.085,.138)
const NEUTRAL_L=Vector2(.085,-.138)

static func neutral(m,right:bool,yaw:float):
	var local=NEUTRAL_R if right else NEUTRAL_L
	if m.brake_side!=.0:
		var side=1. if right else -1.
		local=Vector2(.239 if side==m.brake_side else -.19,.171*side)
	var point=m.at+local.rotated(yaw)*SCALE
	return Vector4(point.x,point.y,yaw+(.096 if right else -.096),0.)

static func from_contact(m,plant:Vector4,right:bool):
	var r=m.previous_step/TAU+(.0 if right else .5)-plant.w
	if plant.w>=0. and r>=-.03 and r<.62 and Vector2(plant.x,plant.y).distance_squared_to(m.at)<.225:
		return Vector4(plant.x,plant.y,plant.z,0.)
	return neutral(m,right,m.old_heading)

static func drift(current:Vector4,target:Vector4):
	var change=absf(angle_difference(current.z,target.z))
	return Vector2(current.x-target.x,current.y-target.y).length()+.065*change

static func sample(m,pace:float,turn:float,active:bool):
	m.was_settle=m.settle
	m.old_r=m.rest_r
	m.old_l=m.rest_l
	if not active or pace>.34:
		m.settle=move_toward(m.settle,0.,.61 if active else .8)
		if m.settle==0.:
			m.rest_r=OFF
			m.rest_l=OFF
			m.pivot=0
		return
	if m.rest_r.w<0.:
		m.rest_r=from_contact(m,m.right_plant,true)
		m.rest_l=from_contact(m,m.left_plant,false)
		# Catch the last forward stride. The trailing foot is free to
		# gather, but the support boot may not shuffle back under load.
		if m.brake_side>0.:m.rest_r=neutral(m,true,m.heading)
		if m.brake_side<0.:m.rest_l=neutral(m,false,m.heading)
		m.old_r=m.rest_r
		m.old_l=m.rest_l
		m.pivot=0
		m.planted=1 if m.rest_l==neutral(m,false,m.old_heading) else -1
	m.settle=move_toward(m.settle,1.,.51)
	var facing=m.heading+clampf(turn*.8,-.25,.25)
	if m.pivot==0:
		var r=drift(m.rest_r,neutral(m,true,facing))
		var l=drift(m.rest_l,neutral(m,false,facing))
		if maxf(r,l)<.094:return
		m.planted=-int(m.brake_side) if m.brake_side!=.0 else (1 if r>l+.075 else (-1 if l>r+.075 else -m.planted))
		m.pivot=1
		m.release=m.rest_r if m.planted==1 else m.rest_l
	var toe=neutral(m,m.planted==1,facing)
	var amount=1. if m.pivot==3 else (.74 if m.pivot==2 else .26)
	var moved=m.release.lerp(toe,amount)
	moved.z=lerp_angle(m.release.z,toe.z,amount)
	moved.w=(.71 if m.pivot==1 else .92 if m.pivot==2 else 0.)*clampf(drift(m.release,toe)*3.1,.38,1.)
	if m.planted==1:m.rest_r=moved
	else:m.rest_l=moved
	m.pivot=(m.pivot+1)%4

static func local_pad(old:Vector4,now:Vector4,at:Vector2,yaw:float,width:float,t:float):
	if now.w<0.:now=old
	var offset=Vector2(lerpf(old.x,now.x,t),lerpf(old.y,now.y,t))
	var point=(offset-at).rotated(-yaw)/width
	var yaw0=lerp_angle(old.z,now.z,t)
	return Vector4(clampf(point.x,-.74,.74),clampf(point.y,-.74,.74),clampf(angle_difference(yaw,yaw0),-1.,1.),1.)

static func expression(s,u,m,i:int,on_task:bool,ground:bool):
	m.was_accents=m.accents
	var look=0.
	var nod=0.
	var leader=false
	var attention=0.
	if not on_task and not ground and m.mark==-1 and m.watching==-1 and m.motion.y<.14 and m.work_pose<.12 and m.brace<.1:
		if i!=u.speaker and u.speaker>=0 and u.signal_until>0 and s.tick<u.signal_until+8:
			var partner=u.people[u.speaker]
			var delta:Vector2=partner.at-m.at
			var age=s.tick-u.signal_until+16-(i*7+u.id)%5
			if not partner.lost and partner.wounded==0 and delta.length_squared()<83. and age>3:
				attention=smoothstep(3.,7.,age)*(1.-smoothstep(15.,22.,age))
				look=clampf(angle_difference(m.heading,delta.angle()),-1.04,1.04)*attention
				nod=smoothstep(7.,10.,age)*(1.-smoothstep(10.,14.,age))
				leader=true
		if not leader:
			# Brief checking gaze toward a person passing on the opposite side.
			look=-m.lean*.42+clampf(angle_difference(m.heading,m.face)*.48,-.48,.48)
			attention=m.passing*.72
	var compression=clampf(m.passing*1.14,0.,1.) if not on_task and not ground and m.mark==-1 and m.watching==-1 else 0.
	m.accents=Vector4(lerpf(m.accents.x,look,.62),nod,compression,attention)
