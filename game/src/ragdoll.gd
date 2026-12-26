extends RefCounted
## A map-space articulated body. Each link is a distance constraint, each
## joint and the middle of each long segment can make independent contact.
## The solver is owned by the match, independent of render LOD and frame rate.
var site=preload("res://src/fieldworks.gd")
const Feet=preload("res://src/footing.gd")
const Injury=preload("res://src/injury.gd")
const Scenery=preload("res://src/grenades.gd")
# Indices also used by ragdoll.gdshaderinc. Paired joints are left, right.
enum { PELVIS, CHEST, SHOULDER, RIGHT_SHOULDER, HEAD, HIP, RIGHT_HIP,
	ELBOW, RIGHT_ELBOW, HAND, RIGHT_HAND, KNEE, RIGHT_KNEE, ANKLE, RIGHT_ANKLE,
	TOE, RIGHT_TOE, PACK, STOCK, BARREL, COUNT }
const DT=.02
const ITERATIONS=4
const LIMIT=115
const RADIUS=[.177,.198,.133,.133,.164,.125,.125,.092,.092,.076,.076,
	.103,.103,.094,.094,.074,.074,.159,.069,.045]
const MASS=[6.,8.,3.,3.,4.,3.,3.,1.5,1.5,.9,.9,3.,3.,1.8,1.8,.86,.86,3.,2.,1.4]
const SEGMENTS=[[PELVIS,CHEST,.183],[SHOULDER,RIGHT_SHOULDER,.147],
	[HIP,KNEE,.104],[RIGHT_HIP,RIGHT_KNEE,.104],[KNEE,ANKLE,.083],[RIGHT_KNEE,RIGHT_ANKLE,.083],
	[SHOULDER,ELBOW,.081],[RIGHT_SHOULDER,RIGHT_ELBOW,.081],[ELBOW,HAND,.066],[RIGHT_ELBOW,RIGHT_HAND,.066],
	[STOCK,BARREL,.056]]
var x=PackedVector3Array()
var prev=PackedVector3Array()
var links=PackedVector4Array()
var samples:Array[PackedVector3Array]=[]
var boxes:Array[Collider]=[]
var near:Array[Collider]=[]
var width:float
var height:float
var origin:Vector2
var drift:Vector2
var flight:float
var actor_yaw:float
var elapsed=.0
var residual=.0
var steps=0
var quiet=0
var sleeping=false
var hit_floor=false
var landing_pending=false
var landing_point=Vector3.ZERO
var contact_time=-1.
var obstacle_contacts=0
var obstacle_mask=0
var ground_contacts=0
var struck=CHEST
var facing=Vector3.RIGHT
var forward=Vector3.RIGHT
var side_axis=Vector3.BACK
var pickup_tick=-1
var gun=true
var spin=.0
var roll=.0
var roll_samples=PackedFloat32Array()
var gun_contact=false
var first_touch=-1
var posture=Vector4.ZERO
var incoming=Vector3.ZERO
var speed=Vector3.ZERO
var support=0
var braced=0
var low_ground=false

class Collider:
	var bounds:AABB
	var box:AABB
	var house
	func _init(item):
		box=item[0]
		house=item[2]
		bounds=house.world*box if house!=null else box

	# A sphere against an oriented box. If already inside, choose the
	# closest exit face. At corners the normal is radial, not axis snapped.
	func push(center:Vector3,r:float)->Vector3:
		var p:Vector3=house.inverse*center if house!=null else center
		var lo=box.position
		var hi=box.end
		var d=p-p.clamp(lo,hi)
		var sq=d.length_squared()
		if sq>=r*r:return Vector3.ZERO
		if sq>.0000001:
			d*=r/sqrt(sq)-1.
		else:
			var a=p-lo
			var b=hi-p
			var axis=a.min(b).min_axis_index()
			d=Vector3.ZERO
			d[axis]=-a[axis]-r if a[axis]<b[axis] else b[axis]+r
		return house.world.basis*d if house!=null else d

	# When the tips straddle a sill, endpoint and midpoint spheres can
	# all be outside and still leave a shaft through the stone. Clip the
	# segment in the box's local frame, then separate on one common face.
	func segment(body,a:int,b:int,r:float,initial:bool):
		var p:Vector3=body.x[a]
		var q:Vector3=body.x[b]
		if bounds.grow(r).intersects_segment(p,q)==null:return
		if house!=null:
			p=house.inverse*p
			q=house.inverse*q
		var solid=box.grow(r)
		if solid.intersects_segment(p,q)==null:return
		var low=p.max(q)-solid.position
		var high=solid.end-p.min(q)
		var axis=low.min(high).min_axis_index()
		var n=Vector3.ZERO
		n[axis]=1. if high[axis]<low[axis] else -1.
		var plane=solid.end[axis] if n[axis]>.0 else solid.position[axis]
		var da=(plane-p[axis])*n[axis]
		var db=(plane-q[axis])*n[axis]
		if house!=null:n=house.world.basis*n
		if da>.00001:body.contact(a,n*da,initial,true)
		if db>.00001:body.contact(b,n*db,initial,true)

func cache_geometry(s):
	# Use the same indexed parapets, individual cap stones, trees and
	# turned houses as the projectile solver. Keep no reference to the match.
	var lo=Vector2i(((origin-Vector2.ONE*9.)/Scenery.CELL).floor())
	var hi=Vector2i(((origin+Vector2.ONE*9.)/Scenery.CELL).floor())
	var seen={}
	for i in range(lo.x,hi.x+1):
		for j in range(lo.y,hi.y+1):
			for item in s.grenades.tiles.get(Vector2i(i,j),[]):
				if item[1]==Scenery.LEAVES or seen.has(item[0]):continue
				seen[item[0]]=true
				var box=Collider.new(item)
				if box.bounds.grow(9.).has_point(x[PELVIS]):boxes.append(box)
	low_ground=s.land.has("relief") or (origin.x>=-90. and origin.x<28. and absf(origin.y)<54.)
	find_near()

func find_near():
	near.clear()
	for box in boxes:
		if box.bounds.grow(2.85).has_point(x[PELVIS]):near.append(box)

static func hinge(a:Vector3,b:Vector3,pole:Vector3,upper:float,lower:float)->Vector3:
	var d=a.distance_to(b)
	var axis=a.direction_to(b)
	var push=pole.slide(axis).normalized()
	var mid=(upper*upper-lower*lower+d*d)/maxf(.001,2.*d)
	return a+axis*mid+push*sqrt(maxf(.0001,upper*upper-mid*mid))

# Match the stance, planted foot and swing phase used by locomotion.gdshaderinc.
static func ankle(m,side:float,phase:float,walk:float,style:float)->Vector3:
	var idle=Vector3(-.085*side,.108,.138*side)
	if walk<=.0:return idle
	var r=fposmod(phase/TAU+(.5 if side<0. else .0),1.)
	var run=m.walking.y
	var span=Feet.compact_span(m,Feet.stride_span(run,m.motion.z))
	var gait=Feet.track(r,run,span,style)
	var aim=Feet.gather(m)
	var lateral=m.walking.z
	var across=absf(lateral)*aim
	var narrow=Feet.flight(run)*maxf(.0,m.load_pose.w)*(1.-aim)
	var toe_yaw=(.096-.052*narrow)*side+.22*lateral
	var tilt=gait.z*(1.-.47*across-1.42*maxf(.0,-m.load_pose.w)*aim)
	var rocker=Feet.sole_roll(tilt,r,Feet.contact_fraction(run))
	var spot=Vector2(m.load_pose.w,lateral).limit_length()*gait.x+Vector2.from_angle(toe_yaw)*rocker.x
	spot+=Vector2(-.069*across,Feet.lane(m.motion.z,narrow)+.074*across)*side
	var up=rocker.y+gait.y*(1.-.29*aim-.22*across)
	return idle.lerp(Vector3(spot.x,up,spot.y),walk)

func seed_pose(m,phase:float,style:float):
	var sit=smoothstep(.08,.92,posture.x)
	var prone=smoothstep(.09,.9,posture.y)
	var walk=m.walking.x*(1.-sit)*(1.-prone)
	var low=posture.z*(1.-sit)
	var aim=m.lift
	var bank=m.lean*.25+m.peek*.19
	var vy=.905-.395*sit-.126*low*(1.-.58*walk)-.026*walk
	var vx=-.043*sit-.044*low
	var run=m.walking.y
	var angle=phase-PI*Feet.contact_fraction(run)
	var air=Feet.flight(run)*walk
	var dash=air*(1.-aim)
	var landing=smoothstep(.08,.97,cos(2.*angle+.49))
	vy-=air*(.004+.015*run+(.027+.013*run)*cos(2.*angle+.32)+.013*landing)
	vx+=dash*(.012-.012*sin(2.*angle+.29))
	var h=m.action.high
	vy=lerpf(lerpf(vy,.735,h.y),.405,h.z)
	vx=lerpf(lerpf(vx,.107,h.y),-.133,h.z)
	vy=lerpf(vy,.18,prone)
	var bow=-.058-.191*walk-.189*sit-.283*low*(1.-.58*walk)-.096*aim
	bow-=dash*(.046*(1.-low)+.027*cos(2.*angle-.28)+(.053+.062*style)*run)
	bow=lerpf(bow,-1.322,prone)
	bank+=m.action.low.z*1.07
	var frame=Basis(Vector3.BACK,bow)*Basis(Vector3.RIGHT,bank)*Basis(Vector3.UP,-.18*aim)
	var up=frame.y
	var across=frame.z
	x[PELVIS]=Vector3(vx,vy,.058*m.peek)
	x[CHEST]=x[PELVIS]+up*.341
	x[PACK]=x[CHEST]-frame.x*.197
	x[HEAD]=x[PELVIS]+up*.739+frame.x*.033
	var stock=x[PELVIS]+up*.502+across*.147+frame.x*.042
	# The muzzle has to stay above the firing rest at hand-off.
	if m.action.low.x>.0:
		var lift=(m.action.level+.087)/height-stock.y
		x[PELVIS].y+=lift*m.action.low.x
		for k in [CHEST,HEAD,PACK]:x[k].y+=lift*m.action.low.x
		stock.y+=lift*m.action.low.x
	stock+=Vector3(.058,-.223,.0)*(1.-aim)*(1.-prone)*(1.-m.action.low.x)
	var swing=sin(phase)*walk*(1.-aim)
	var bore=Vector3(1.,-.29*(1.-aim)*(1.-prone)*(1.-m.action.low.x)+.093*swing,-.054+.22*swing+.095*m.peek).normalized()
	x[STOCK]=stock
	x[BARREL]=stock+bore*.995
	for i in 2:
		var side=2.*i-1.
		x[HIP+i]=x[PELVIS]+across*(.111*side)
		x[SHOULDER+i]=x[PELVIS]+up*.516+across*(side*.232)
		var foot=ankle(m,side,phase,walk,style)
		var tucked=(1. if i==0 else .0)
		if m.action.low.y>.5:tucked=1.-tucked
		tucked=lerpf(tucked,1.,h.w)
		if h.z>.5:tucked=.0
		foot=foot.lerp(Vector3(lerpf(.35,-.448,tucked),lerpf(.108,.201,tucked),.19*side),sit)
		foot=foot.lerp(Vector3(-.78,.123,.23*side),prone)
		x[ANKLE+i]=foot
		x[KNEE+i]=hinge(x[HIP+i],foot,Vector3(1.,-.59*sit,.14*side),.431,.379)
		x[KNEE+i]=x[KNEE+i].lerp(Vector3(.0,.107,.18*side),tucked*sit)
		x[KNEE+i]=x[KNEE+i].lerp(Vector3(-.402,.117,.211*side),prone)
		x[TOE+i]=foot+Vector3(lerpf(.161,-.157,maxf(sit*tucked,prone)),-.032,.023*side)
		var hand=stock+bore*(.219 if i else .563)
		if not gun:hand=x[SHOULDER+i]+Vector3(.12*side,-.53,.0)
		var delta=hand-x[SHOULDER+i]
		x[HAND+i]=x[SHOULDER+i]+delta.limit_length(.628)
		x[ELBOW+i]=hinge(x[SHOULDER+i],x[HAND+i],Vector3(-.63,-1.,.41*side),.316,.329)
		if prone>.0:
			var arm=x[SHOULDER+i].lerp(x[HAND+i],.51)
			arm.y=.103
			arm.z=.28*side
			x[ELBOW+i]=x[ELBOW+i].lerp(arm,prone)

func link(a:int,b:int,length:float=-1.,stiffness:float=1.):
	if length<.0:length=x[a].distance_to(x[b])
	links.append(Vector4(a,b,length,stiffness))

func skeleton():
	# Non-coplanar ribs and pack keep the torso from folding inside out.
	link(PELVIS,CHEST)
	link(HIP,RIGHT_HIP)
	link(SHOULDER,RIGHT_SHOULDER)
	link(PACK,CHEST)
	link(PACK,PELVIS)
	for i in 2:
		link(PELVIS,HIP+i)
		link(CHEST,HIP+i)
		link(PELVIS,SHOULDER+i)
		link(CHEST,SHOULDER+i)
		link(HIP+i,SHOULDER+i)
		link(HIP+i,SHOULDER+1-i)
		link(PACK,SHOULDER+i)
		link(PACK,HIP+i)
		link(HEAD,SHOULDER+i,-1.,.60)
		link(HIP+i,KNEE+i,.431*height)
		link(KNEE+i,ANKLE+i,.38*height)
		link(TOE+i,ANKLE+i,.167*width)
		link(TOE+i,KNEE+i,.417*height,.33)
		link(SHOULDER+i,ELBOW+i,.311*height)
		link(ELBOW+i,HAND+i,.319*height)
	link(HEAD,CHEST,-1.,.75)
	link(HEAD,PACK,-1.,.15)
	if gun:link(STOCK,BARREL)

func start(s,m,pose:Vector4,offset:Vector3):
	var id=(m.identity/s.Roster.BLOCK*29+m.number*17+11)%97
	width=1.14+float(id%11-5)*.009
	height=1.14+float(id%9-4)*.009
	actor_yaw=m.heading
	origin=m.at
	site=s.site
	flight=m.hit_delay*s.STEP
	drift=Vector2(offset.x,offset.z)
	posture=pose
	gun=m.kit<s.Roster.BAG
	var base=Vector3(origin.x,site.ground(origin)+m.arc.y,origin.y)+offset
	var yaw=Basis(Vector3.UP,-actor_yaw)
	facing=yaw.x
	forward=yaw.x
	side_axis=yaw.z
	x.resize(COUNT)
	var velocity:Vector2=(m.at-m.prev)/s.STEP
	if velocity.length()>7. or m.last_pace<.1:velocity=Vector2.ZERO
	speed=Vector3(velocity.x,.0,velocity.y)
	incoming=yaw*Vector3(m.hit_direction.x,.0,m.hit_direction.y)
	var phase=m.step_cycle
	var rate=clampf(m.step_cycle-m.previous_step,.0,3.2)/s.STEP
	phase+=rate*flight
	var style=fposmod(id*.618034+.321,1.)
	seed_pose(m,phase,style)
	for i in COUNT:x[i]=base+yaw*(x[i]*Vector3(width,height,width))
	skeleton()
	cache_geometry(s)
	var side=1 if m.wound_side>0 else 0
	struck=[CHEST,ELBOW+side,KNEE+side,SHOULDER+side][m.wound_zone]
	prev=x.duplicate()
	var sign0=1. if side else -1.
	var kick=incoming*(1.69*m.hit_weight)
	var low=pose.y>.35
	var rolling=Feet.flight(m.walking.y)*m.walking.x*(1.-pose.x)*(1.-pose.y)
	if m.vault:
		speed.y=clampf((m.arc.y-m.was_arc.y)/s.STEP,-3.2,3.2)
	elif rolling>.0:
		# Preserve the vertical velocity of the pelvis at impact. A runner
		# settling on the lead boot is already moving down before the fall.
		var angle=phase-PI*Feet.contact_fraction(m.walking.y)
		var bounce=2.*rate*height*(.027+.013*m.walking.y)*sin(2.*angle+.32)
		speed.y=clampf(bounce,-1.2,1.2)*rolling
	var fold=facing*(.28+minf(.8,speed.length()*.18)) if not low else Vector3.ZERO
	var stagger=incoming*.52+fold+side_axis*sign0*.35
	# Resolve the feasible pose before assigning velocities. Otherwise
	# straightening a forearm or lifting a boot out of the ground would
	# inject a spurious impulse on the first free step.
	for j in 7:
		articulate()
		collide(true)
	# A boot rolling onto the toe has a high ankle even though the sole
	# still carries the runner. Transfer velocity from actual clearance.
	var step_span=Feet.compact_span(m,Feet.stride_span(m.walking.y,m.motion.z))
	for i in COUNT:
		var v=speed+Vector3.DOWN*.31
		if i in [CHEST,HEAD,PACK,SHOULDER,RIGHT_SHOULDER]:v+=stagger
		if i in [PELVIS,HIP,RIGHT_HIP]:v-=facing*.39*(1.-pose.y)
		if i in [KNEE,RIGHT_KNEE]:v+=facing*(1.45*(1.-pose.y))+Vector3.DOWN*.64
		if i in [ANKLE,RIGHT_ANKLE,TOE,RIGHT_TOE]:
			var raised=clampf((x[i].y-base.y-.13)*6.,.0,1.)
			var which=-1. if i in [ANKLE,TOE] else 1.
			var r=fposmod(phase/TAU+(.5 if which<.0 else .0),1.)
			var clear=Feet.track(r,m.walking.y,step_span,style).y
			raised=lerpf(raised,smoothstep(.0,.125,clear),rolling)
			var foot=ankle(m,which,phase,m.walking.x,style)
			var next=ankle(m,which,phase+rate*DT,m.walking.x,style)
			var swing=(yaw*(next-foot)*(width/DT)).limit_length(3.)
			v=(speed+swing)*(.08+.92*raised)+Vector3.DOWN*.21
		if i in [ELBOW,RIGHT_ELBOW,HAND,RIGHT_HAND]:v+=Vector3.DOWN*.46
		if i==struck:
			v+=kick+Vector3.DOWN*(1.56 if m.wound_zone==Injury.LEG else .86)+side_axis*.55*sign0
		prev[i]=x[i]-v*DT
	if gun:release_weapon(s,m,phase,rate,sign0)
	save_pose()
	support=0

# The butt leaves the shoulder and the fore-end leaves the supporting
# hand with different velocities. Calculate both around a common grip.
# The two endpoints remain linked by the existing weapon constraint.
func release_weapon(s,m,phase:float,rate:float,side:float):
	var bore=x[STOCK].direction_to(x[BARREL])
	var carried=1.-clampf(m.lift,.0,1.)
	var swing=clampf(cos(phase)*rate*.075*m.walking.x,-1.,1.)
	var turn=clampf(angle_difference(m.old_heading,m.heading)/s.STEP,-2.1,2.1)
	var lift=clampf((m.lift-m.old_lift)/s.STEP,-2.,2.)
	var heavy=m.kit==s.Roster.US_SUPPORT or m.kit==s.Roster.SUPPORT
	var agility=.62 if heavy else (.83 if m.kit==s.Roster.AUTO else 1.)
	var arm=m.wound_zone in [Injury.ARM,Injury.SHOULDER]
	var lateral=incoming.dot(side_axis)*m.hit_weight
	# Phase and the hand that lets go first vary with the hit, not with
	# render frame rate, and consume none of the combat random sequence.
	var grip=float((hash(Vector3i(m.identity,m.hit_tick,m.wound_zone))>>10)&1023)/511.5-1.
	var twist=side*(1.16 if arm else .54)+1.98*grip+.68*lateral+.85*swing
	var yaw_rate=turn+twist*agility
	var tip_rate=(.46*lift-.89*side+.74*swing-1.18*carried)*agility
	var delta=side_axis*yaw_rate+Vector3.UP*tip_rate
	delta-=bore*delta.dot(bore)
	var release=speed+side_axis*(.52*twist+.23*turn)+incoming*(.15*m.hit_weight)
	release+=Vector3.UP*(.28*lift-.44+.38*swing)+facing*(.28*carried)
	prev[STOCK]=x[STOCK]-(release-.43*delta)*DT
	prev[BARREL]=x[BARREL]-(release+.57*delta)*DT
	spin=clampf(2.17*twist+.61*swing,-6.,6.)*agility
	roll=.13*m.peek+.085*swing

func save_pose():
	samples.append(x.duplicate())
	roll_samples.append(roll)

func weapon_roll(alpha:float)->float:
	var t=clampf(alpha,.0,1.)*(roll_samples.size()-1)
	var k=int(t)
	return lerpf(roll_samples[k],roll_samples[mini(k+1,roll_samples.size()-1)],t-k)


func constrain(a:int,b:int,span:float,stiffness:float):
	var d=x[b]-x[a]
	var distance=d.length()
	if distance<.00001:return
	var correction=d*((distance-span)/distance*stiffness/(MASS[a]+MASS[b]))
	x[a]+=correction*MASS[b]
	x[b]-=correction*MASS[a]

func separate(a:int,b:int,dist:float):
	if x[a].distance_squared_to(x[b])<dist*dist:constrain(a,b,dist,.81)

func limit_bend(root:int,pivot:int,end:int,pole:Vector3,reach:float):
	# Reject inverted elbows and knees. Leave a free cone around the
	# anatomical bend axis so a planted hand can move around a corner.
	var bone=x[end]-x[root]
	var extent=bone.length()
	if extent<.0001:return
	if extent>reach:constrain(root,end,reach,.9)
	var lateral=pole.slide(bone/extent)
	if lateral.length_squared()<.02:return
	var axis=lateral.normalized()
	var bend=(x[pivot]-x[root]).dot(axis)
	if bend<.0:
		var correction=axis*(-bend*.51)
		x[pivot]+=correction
		x[end]-=correction*.42
		x[root]-=correction*.11

# Bound the thigh in the moving pelvis frame. Bone lengths alone admit
# a second solution with both boots above the shoulders after a roll.
# Move the hip and trunk too, so a planted knee can arrest a falling torso.
func leg_limits(i:int,up:Vector3,outer:Vector3):
	var hip=HIP+i
	var knee=KNEE+i
	var ankle_id=ANKLE+i
	var socket=x[PELVIS]+outer*(.111*width)
	var seat=socket-x[hip]
	x[hip]+=seat*.74
	x[PELVIS]-=seat*.16
	var thigh=(x[knee]-x[hip]).normalized()
	var spread=clampf(thigh.dot(outer),-.22,.76)
	var pitch=clampf(atan2(thigh.dot(forward),-thigh.dot(up)),-.56,1.89)
	var plane=forward*sin(pitch)-up*cos(pitch)
	var target=plane*sqrt(1.-spread*spread)+outer*spread
	var delta=(target-thigh)*(.431*height)
	if delta.length_squared()>.000001:
		x[knee]+=delta*.55
		x[hip]-=delta*.16
		x[PELVIS]-=delta*.12
		x[ankle_id]+=delta*.17
		x[TOE+i]+=delta*.14
		var torque=(thigh-up*thigh.dot(up))*maxf(.0,thigh.dot(up)-.31)*(.061*height)
		x[SHOULDER]-=torque
		x[RIGHT_SHOULDER]-=torque
		x[CHEST]-=torque*.7
	# In the sagittal plane a straight shin continues the thigh. Flexion
	# moves the heel backwards, with a little freedom for a turned-out foot.
	var back=-forward*cos(pitch)-up*sin(pitch)
	var axis=outer*sqrt(1.-spread*spread)-plane*spread
	var shin=(x[ankle_id]-x[knee]).normalized()
	var swing=shin.dot(axis)
	var flex=shin.dot(back)
	var extension=shin.dot(target)
	if flex<-.045 or absf(swing)>.42 or extension<-.84:
		var bend=clampf(atan2(flex,extension) if flex>=.0 or extension>.0 else PI,-.045,2.56)
		var wide=clampf(swing,-.42,.42)
		var lower=(target*cos(bend)+back*sin(bend))*sqrt(1.-wide*wide)+axis*wide
		var correction=(lower-shin)*(.38*height)
		x[knee]-=correction*.17
		x[ankle_id]+=correction*.54
		x[TOE+i]+=correction*.43

func articulate():
	for t in links:constrain(int(t.x),int(t.y),t.z,t.w)
	var up=((x[SHOULDER]+x[RIGHT_SHOULDER])*.5-x[PELVIS]).normalized()
	forward=up.cross(x[RIGHT_SHOULDER]-x[SHOULDER]).normalized()
	side_axis=forward.cross(up)
	for i in 2:
		var outer=side_axis*(2.*i-1.)
		leg_limits(i,up,outer)
		limit_bend(SHOULDER+i,ELBOW+i,HAND+i,-forward+.57*outer,.623*height)
		separate(HIP+i,ANKLE+i,.295)
		separate(SHOULDER+i,HAND+i,.186)
		separate(CHEST,ELBOW+i,.267)
		separate(CHEST,HAND+i,.269)
		separate(HEAD,HAND+i,.214)
		separate(PELVIS,HAND+i,.226)
		# Recover a bent elbow when the wrist is trapped against the coat.
		var elbow=ELBOW+i
		var hand=HAND+i
		if x[elbow].distance_squared_to(x[hand])<.078:
			var arm=hinge(x[SHOULDER+i],x[hand],outer-forward,.311*height,.319*height)
			x[elbow]=x[elbow].lerp(arm,.31)
	separate(KNEE,RIGHT_KNEE,.216)
	separate(ANKLE,RIGHT_ANKLE,.183)
	if gun:
		separate(HEAD,STOCK,.229)
		separate(CHEST,STOCK,.247)

func contact(i:int,correction:Vector3,initial:bool,wall:bool):
	var between=correction.normalized()
	x[i]+=correction
	if initial:
		return
	if i>=STOCK:gun_contact=true
	if wall:
		obstacle_contacts+=1
		obstacle_mask|=1<<i
	else:ground_contacts+=1
	if support==0 and between.y>.24 and i in [PELVIS,PACK,CHEST,HIP,RIGHT_HIP,SHOULDER,RIGHT_SHOULDER,HEAD]:
		support=i+1
	var v=x[i]-prev[i]
	var normal=v.dot(between)
	var tangent=v-normal*between
	# Unilateral contact. Remove the projection displacement before
	# calculating restitution. A resting contact dissipates small slips.
	normal-=correction.length()
	var friction=.55 if i>=STOCK else .71
	# Sleeves and knees skid on impact. Pinning them on the first frame
	# converts the runner's momentum into a vault over the planted limb.
	if between.y>.35 and i in [KNEE,RIGHT_KNEE,ELBOW,RIGHT_ELBOW,HAND,RIGHT_HAND]:
		braced=5
		friction=.31
	var slip=maxf(.0,1.-friction*correction.length()/maxf(.00001,tangent.length()))
	if normal<-.025:normal=-normal*.095
	elif normal<.0:normal=.0
	prev[i]=x[i]-(tangent*slip+normal*between)

func collide(initial:bool):
	var count=COUNT if gun else STOCK
	for i in count:
		var p=x[i]
		var r:float=RADIUS[i]
		var floor_y=site.ground(Vector2(p.x,p.z)) if low_ground else .0
		if p.y<floor_y+r:
			contact(i,Vector3.UP*(floor_y+r-p.y),initial,false)
		for b in near:
			if not b.bounds.grow(r).has_point(x[i]):continue
			var push=b.push(x[i],r)
			if push!=Vector3.ZERO:contact(i,push,initial,true)
	if near.is_empty():return
	# Capsule links, including the whole rifle, against the local solids.
	for pair in SEGMENTS:
		var a:int=pair[0]
		var b:int=pair[1]
		if not gun and a>=STOCK:continue
		for box in near:
			box.segment(self,a,b,pair[2],initial)

func cushion():
	# Dissipate angular motion across the chain at a load-bearing
	# contact. Keep the translation of the trunk, but damp the bounce
	# of the hips and feet as the weight transfers onto the ground.
	var drift=((x[PELVIS]-prev[PELVIS])+(x[CHEST]-prev[CHEST]))*.5
	drift.y=.0
	for i in STOCK:
		var v=x[i]-prev[i]
		if v.length_squared()<.000004:continue
		var horizontal=Vector3(v.x,.0,v.z)
		var damped=horizontal.lerp(drift,.047)*.989
		damped.y=v.y*(.75 if v.y>.0 else 1.)
		prev[i]=x[i]-damped

func substep():
	gun_contact=false
	steps+=1
	support=0
	if steps%5==1:find_near()
	var count=COUNT if gun else STOCK
	for i in count:
		var vel=((x[i]-prev[i])*.994).limit_length(.155)
		prev[i]=x[i]
		x[i]+=vel+Vector3.DOWN*(9.81*DT*DT)
	for iteration in ITERATIONS:
		articulate()
		collide(false)
	if gun:
		roll+=spin*DT
		spin*=.988
		if gun_contact:
			# A weapon touching the floor tips onto the nearer flat side.
			# The wrist roll is independent of the muzzle's deflection.
			var rest=PI*.5+PI*floorf(roll/PI)
			roll=lerpf(roll,rest,.26)
			spin*=.58
	if braced>0 or support>0:
		braced=maxi(0,braced-1)
		cushion()
	if not hit_floor and support>0:
		first_touch=support-1
		hit_floor=true
		landing_pending=true
		contact_time=steps*DT
		landing_point=x[first_touch]
	var max_sq=.0
	for i in count:max_sq=maxf(max_sq,x[i].distance_squared_to(prev[i]))
	quiet=quiet+1 if support>0 and max_sq<.000013 else 0
	if (quiet>=7 and steps>=22) or steps>=LIMIT:
		sleeping=true
		near.clear()
		boxes.clear()
		links.clear()
		prev.clear()

func advance(m,seconds:float):
	if sleeping:return
	var before=maxf(.0,elapsed-flight)
	elapsed+=seconds
	var live=maxf(.0,elapsed-flight)
	if elapsed<flight:
		m.at=origin+drift*(elapsed/flight)
		return
	residual+=live-before
	samples.clear()
	roll_samples.clear()
	save_pose()
	while residual+.000001>=DT and not sleeping:
		substep()
		residual-=DT
		save_pose()
	m.at=Vector2(x[PELVIS].x,x[PELVIS].z)

func at(i:int,alpha:float)->Vector3:
	var t=clampf(alpha,.0,1.)*(samples.size()-1)
	var k=int(t)
	if k==samples.size()-1:return samples[k][i]
	return samples[k][i].lerp(samples[k+1][i],t-k)

func weight(t:float,m)->float:
	var influence=smoothstep(.0,.128,(t-m.fall_start)*.1-flight)
	if m.rise_tick>=0:influence*=1.-smoothstep(.0,2.75,t-m.rise_tick+1.)
	if pickup_tick>=0:influence*=1.-smoothstep(.0,3.,t-pickup_tick+1.)
	return influence

func wound()->Vector2:
	return Vector2(x[struck].x,x[struck].z)

func bearing()->float:
	var d=x[CHEST]-x[PELVIS]
	return atan2(d.z,d.x) if d.x*d.x+d.z*d.z>.004 else actor_yaw
