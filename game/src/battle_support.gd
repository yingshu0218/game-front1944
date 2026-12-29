extends RefCounted
## Attached crew weapons use the same roster, contact checks, wound system
## and shot sweep as the line troops. All distances are in game metres.
const HMG=1
const MORTAR=2
const GUN=3
const WRECK=4
const MORTAR_REACH=148.
const MORTAR_FOOT=Vector3(.53,.092,0.)
const MORTAR_LIP=Vector3(1.24,1.44,0.)
const MORTAR_AXIS=MORTAR_LIP-MORTAR_FOOT
const Positions=preload("res://src/support_positions.gd")
const Command=preload("res://src/tank_command.gd")
const RADIUS=[0.,0.,8.4,Command.SPLASH,7.2]
const POWER=[0.,0.,2.06,2.68,1.71]
const TITLES=[["M1919A4 重机枪班","M2 迫击炮班","M4 谢尔曼"],["MG 42 重机枪班","GrW 34 迫击炮班","四号坦克"]]
const Steel=preload("res://src/tank.gd")
const Road=preload("res://src/roadside.gd")
const Gear=preload("res://src/gear.gd")
const Landing=preload("res://src/shot_landing.gd")
var posts=[]
var armor=[]
var bays={}
var rounds=[]
var broken={}
var weak={}
var stores={}
var cookoffs=[]
var fire_count=[0,0,0,0]
var impacts=[0,0,0,0,0]
var affected=0
const Air=preload("res://src/smoke_field.gd")
var wind=Air.DEFAULT_WIND

class Crew:
	var unit
	var at:Vector2
	var kind:int
	var heading:float
	var prev:float
	var team:int
	var reserve:int
	var next:int
	var last=-200
	var report=Vector2.INF
	var received=-200
	var due=-200
	var pending=Vector2.INF
	var gunner=0
	var title:String

class Armor:
	var kind=3
	var team:int
	var title:String
	var at:Vector2
	var before:Vector2
	var angle:float
	var head:float
	var last_angle:float
	var last_head:float
	var pitch=.0
	var old_pitch=.0
	var mount=.0
	var old_mount=.0
	var mg_pitch=.0
	var old_mg_pitch=.0
	var orders=Command.new()
	var masked=0
	var old_speed=.0
	var speed=.0
	var travel=.0
	var old_travel=.0
	var spin=.0
	var old_spin=.0
	var hp=1.
	var last=-200
	var secondary=-200
	var reload_at=0
	var burst=0
	var next=0
	var reserve=22
	var mg=420
	var hit=-200
	var goal:Vector2
	var destroyed=-1

class Round:
	var team:int
	var kind:int
	var start:Vector3
	var finish:Vector3
	var pos:Vector3
	var born:int
	var duration:int
	var rise:float
	func point(t:float)->Vector3:
		return start.lerp(finish,t)+Vector3.UP*(rise*4.*t*(1.-t))

static func p3(s,p:Vector2,height:float)->Vector3:
	return Vector3(p.x,s.site.ground(p)+height,p.y)

# Search for a complete footprint. Rounding the crewmen independently to
# free cells can put an entire crew on the same spot beside a building.
func fits(s,p:Vector2,heading:float,layout:Array)->bool:
	for shift in layout:
		var a=p+shift.rotated(heading)
		if not s.valid(a) or not s.walls.room_for_feet(a,.34):return false
		if absf(s.site.ground(a)-s.site.ground(p))>.12:return false
		for u in s.units:
			if u.pos.distance_squared_to(a)>225.:continue
			for m in u.people:
				if m.at.distance_squared_to(a)<1.14:return false
	return true

func position(s,p:Vector2,heading:float,layout:Array)->Vector2:
	for radius in 18:
		for j in maxi(1,radius*8):
			var a=p+Vector2.from_angle(TAU*j/maxi(1,radius*8))*radius
			if fits(s,a,heading,layout):return a
	return s.nearest(p)

func deploy(s):
	var layout=[Vector2.ZERO,Vector2(-.67,1.45),Vector2(-2.,-.92),Vector2(1.46,0.),Vector2(.57,.8),Vector2(1.31,-.52)]
	for team in 2:
		var row=s.land.support[team]
		var line=Positions.new(s,team)
		for k in [HMG,MORTAR]:
			var c=Crew.new()
			c.team=team
			c.kind=k
			c.heading=line.axis.angle()
			c.prev=c.heading
			c.at=line.find(s,self,k,row[k-1],layout)
			if not c.at.is_finite():c.at=position(s,row[k-1],c.heading,layout)
			c.reserve=(5 if team==0 else 8) if k==HMG else (16 if team==0 else 13)
			c.next=10+team*7
			c.title=TITLES[team][k-1]
			var u=s.spawn(team,s.Roster.ENG,c.at,k-1,3)
			c.unit=u
			u.station=k
			u.auto=false
			u.state="架设中"
			for i in u.people.size():
				var m=u.people[i]
				m.duty=(["机枪手","副射手","弹药手"] if k==HMG else ["炮手","装填手","观察员"])[i]
				var kit=s.Roster.LIGHT if team==0 else s.Roster.LONG
				if i==0 and k==HMG:kit=s.Roster.US_SUPPORT if team==0 else s.Roster.SUPPORT
				Gear.equip(m,kit)
				m.slot=layout[i].rotated(c.heading)
				m.at=c.at+m.slot
				m.prev=m.at
				m.heading=c.heading
				m.old_heading=c.heading
				m.crouch=1.
				if i==0 and k==HMG:
					m.lift=1.
					m.old_lift=1.
				m.motion=Vector4(1.,0,0,0)
				m.previous_pose=m.motion
			s.initial[team]+=3
			posts.append(c)
		if row.size()>2:
			var v=Armor.new()
			v.team=team
			v.at=line.find(s,self,GUN,row[2],layout,v)
			if v.at.is_finite():
				v.orders.wing=line.flank(v.at)
				v.goal=v.at+line.axis*row[2].distance_to(row[3])
			else:
				v.at=row[2]
				v.goal=row[3]
			v.before=v.at
			v.angle=v.at.angle_to_point(v.goal)
			v.head=v.angle
			v.last_angle=v.angle
			v.last_head=v.head
			v.mount=v.head
			v.old_mount=v.head
			v.title=TITLES[team][2]
			armor.append(v)
	for site in s.roadside:
		if site.z==0:continue
		var pt=Vector2(site.x,site.y)
		if site.z==2:stores[pt]=true
		weak[pt]=[Rect2(pt-Road.SIZE*.5,Road.SIZE),.47,false]
	for i in s.site.SECTIONS.size():
		var r=s.site.SECTIONS[i]
		if i in s.land.get("bunkers",[]):
			# Centers computed from Rect2 can differ by a few ulps from
			# the authored section. Index by wall, independent of its slots.
			for wall in s.walls.by_slot.values():
				if wall.at.is_equal_approx(Vector2(r.x,r.y)):bays[wall]=true
			continue
		weak[Vector2(r.x,r.y)]=[s.Works.wall(r),.88,true]

func own(team:int)->Array:
	var order=[]
	for p in posts+armor:
		if p.team==team:order.append(p)
	return order

func lose_cover(s,p:Vector2):
	if not weak.has(p):return
	var r:Rect2=weak[p][0]
	var bag=weak[p][2]
	broken[p]=bag
	weak.erase(p)
	s.grenades.breach(p)
	var b=s.behavior
	for id in s.walls.by_slot.keys():
		var wall=s.walls.by_slot[id]
		if wall.at.distance_squared_to(p)>.001:continue
		b.destroyed[id]=true
		s.walls.by_slot.erase(id)
		for bin in b.bins.values():bin.erase(id)
		for u in s.units:
			for m in u.people:
				if m.seat==id:
					b.release(m)
					m.cover=false
					m.recheck=s.tick+1
				if m.bypass and m.bypass.wall==wall:m.bypass=null
	for list in s.walls.nearby.values():
		for j in range(list.size()-1,-1,-1):
			if list[j].at.distance_squared_to(p)<.001:list.remove_at(j)
	var pad=r.grow(.26 if bag else .25)
	for i in range(s.cell(pad.position).x,s.cell(pad.end).x+1):
		for j in range(s.cell(pad.position).y,s.cell(pad.end).y+1):
			var key=Vector2i(i,j)
			var point=s.world(key)
			if not pad.has_point(point):continue
			if s.sight.hulls.any(func(box):return box.has_point(Vector3(point.x,0,point.y))):continue
			s.grid.set_point_solid(key,false)
			s.cover_tiles.erase(key)
	s.sight.revision+=1
	if stores.has(p):cookoffs.append([s.tick+6,p])
	s.events.append(["breach",p,s.site.ground(p),bag])

func damage_cover(s,center:Vector3,kind:int):
	var pt=Vector2(center.x,center.z)
	for p in weak.keys():
		var item=weak[p]
		var box:Rect2=item[0]
		var close=pt.clamp(box.position,box.end)
		var height=s.elevation(p)
		var end=Vector3(close.x,clampf(center.y,height,height+.8),close.y)
		var d=center.distance_to(end)
		if d>6. or not s.sight.clear(pt,close):continue
		item[1]-=(1.-smoothstep(.2,6.,d))*(1.28 if kind==GUN else .88)
		if item[1]<.001:lose_cover(s,p)

func detonate(s,at:Vector3,kind:int,team:int,hit=-1):
	var impact=Vector2(at.x,at.z)
	var g=s.Grenades.Flight.new()
	g.team=team
	g.position=at
	g.position.y=maxf(s.site.ground(impact)+.13,g.position.y)
	var count=s.grenades.blast_area(s,g,RADIUS[kind],POWER[kind])
	impacts[kind]+=1
	affected+=count
	var material=Air.Surface.FUEL if kind==WRECK and team>=0 else Air.surface(s,g.position,hit)
	s.events.append(["tank_bloom",impact,kind==GUN,team,count,kind,s.tick,g.position.y,material])
	s.air.burst(s,g.position,kind,material)
	damage_cover(s,g.position,kind)
	for v in armor:
		if v.hp<=0.:continue
		var d=p3(s,v.at,1.1).distance_to(at)
		if d>6. or not s.sight.clear(impact,v.at):continue
		v.hp=maxf(.0,v.hp-(.57 if kind==GUN else .138)*(1.-smoothstep(1.5,6.,d)))
		v.hit=s.tick
		if v.hp<=0.:
			v.destroyed=s.tick
			v.speed=.0
			detonate(s,p3(s,v.at,1.),WRECK,v.team)

static func mortar_tip(s,c)->Vector3:
	return p3(s,c.at,.0)+Basis(Vector3.UP,-c.heading)*(MORTAR_LIP+MORTAR_AXIS.normalized()*.004)

func launch(s,team:int,kind:int,a:Vector3,b:Vector3):
	var r=Round.new()
	r.kind=kind
	r.team=team
	r.start=a
	r.pos=a
	r.finish=b
	r.born=s.tick
	var gap=a.distance_to(b)
	r.duration=roundi(clampf(22.+gap*.103,25.,42.)) if kind==MORTAR else maxi(2,roundi(gap*.034))
	# The tangent of the parabola at the muzzle follows the tube.
	var run=Vector2(b.x-a.x,b.z-a.z).length()
	r.rise=(run*MORTAR_AXIS.y/MORTAR_AXIS.x+a.y-b.y)*.25 if kind==MORTAR else .11
	rounds.append(r)
	fire_count[kind]+=1
	var axis=(b-a+Vector3.UP*(4.*r.rise)).normalized()
	s.air.discharge(s,a,b,team,kind==GUN,axis)
	s.events.append(["vehicle_shot",flat(a),flat(b),team,4,false,s.tick,"main" if kind==GUN else "mortar",flat(a),a.y,r.duration,axis])

func advance(s):
	while cookoffs and s.tick>=cookoffs[0][0]:
		var charge=cookoffs.pop_front()
		detonate(s,p3(s,charge[1],.59),WRECK,-1)
	s.air.advance(s,wind)
	for i in range(rounds.size()-1,-1,-1):
		var r=rounds[i]
		var b=r.point(clampf(float(s.tick-r.born)/r.duration,.0,1.))
		var hit=s.grenades.obstruction(r.pos,b)
		if hit!=null:b=hit[0]
		var struck=false
		for v in armor:
			var center=p3(s,v.at,1.28)
			var impact=AABB(center-Vector3(2.,1.14,1.48),Vector3(4.,2.28,2.96)).intersects_segment(r.pos,b)
			if impact!=null:
				b=impact
				struck=true
		r.pos=b
		if struck or hit!=null or s.tick>=r.born+r.duration:
			rounds.remove_at(i)
			detonate(s,b,r.kind,r.team,hit[2] if hit!=null and not struck else -1)

# A spot report is delayed, quantised and expires without tracking.
func observe(s,c):
	if c.pending.is_finite():
		if s.tick<c.due:return
		c.report=c.pending
		c.received=s.tick
		c.pending=Vector2.INF
	if (s.tick+c.unit.id)%9!=0:return
	for u in s.groups[c.team]:
		if u.kind!=s.Roster.INF or u.alive==0:continue
		for m in u.people:
			if not s.Coordination.standing(m) or m.mark<0 or s.tick-m.fired>8:continue
			if not m.fired_at.is_finite() or not s.sight.observed(m.at,m.fired_at):continue
			var report=m.fired_at.snapped(Vector2(4.,4.))
			if c.at.distance_to(report)>MORTAR_REACH:continue
			c.pending=report
			c.due=s.tick+12
			return

func friends_near(s,team:int,point:Vector2,radius:float,include_casualties=false)->bool:
	for u in s.units:
		if u.team!=team:continue
		for m in u.people:
			if m.lost or (not include_casualties and not s.Coordination.standing(m)):continue
			if m.at.distance_squared_to(point)<radius*radius:return true
	return false

# A nearby gun can release a bound only onto a sector the rifleman
# already knows. Return no target, range or enemy position to the caller.
func covers(s,team:int,at:Vector2,focus:Vector2)->bool:
	if not focus.is_finite():return false
	for c in posts:
		if c.kind!=HMG or c.team!=team or c.last<0 or s.tick-c.last>7:continue
		if at.distance_squared_to(c.at)>56.**2:continue
		var m=c.unit.people[c.gunner]
		if not s.Coordination.standing(m) or m.refill_left or m.pressure.pinned or m.fired!=c.last:continue
		if m.fired_at.distance_squared_to(focus)>14.**2 or not s.sight.observed(c.at,m.fired_at):continue
		if s.Assault.Command.clear_lane(s,c.unit,m,flat(m.fired_from),m.fired_from.y,m.fired_at,1.16,c.at):return true
	return false

func gun_lane(s,c,m,actor,at:Vector2)->bool:
	if not s.sight.observed(c.at,at):return false
	var h=s.contact_system.target_height(actor.identity)
	return s.Assault.Command.clear_lane(s,c.unit,m,c.at,s.site.ground(c.at)+1.22,at,h)

# Only a direct sighting can start the exchange. An old report or an
# indirect-fire radius does not grant observation through a hill.
func defended_approach(s)->bool:
	for c in posts:
		if c.team==s.Roster.US or c.kind!=HMG or c.unit.waiting:continue
		var m=c.unit.people[c.gunner]
		if not s.Coordination.standing(m) or m.pressure.pinned or not m.ammo:continue
		var lane=func(actor,p):return gun_lane(s,c,m,actor,p)
		if s.contact_system.find_infantry(s,c.team,c.at,Gear.effective_reach(m),c.unit.id,m,Vector2.ZERO,m,lane,true)>=0:return true
	for v in armor:
		if v.team==s.Roster.US or v.hp<=.0:continue
		var eye=p3(s,v.at,3.18)
		for u in s.units:
			if u.team==v.team or u.kind!=s.Roster.INF or u.aboard or u.station:continue
			for m in u.people:
				if not s.Coordination.standing(m):continue
				var p=s.behavior.Corner.origin(s,m)
				var gap=v.at.distance_to(p)
				if not (v.reserve>0 and gap>16. and gap<=Steel.MAIN_SPAN or v.mg>0 and gap>=1. and gap<=Steel.SECOND_SPAN):continue
				if not s.behavior.Corner.screened(s,m,v.at) and visible(s,eye,exposed(s,m,p)):return true
	return false

# Heavy weapons are carried from the rear to their surveyed positions. Use
# the same path grid and individual movement as the line squads. A retreat
# or a stopped lead element cannot pull a crew forward into the open.
func set_back(s,line:float):
	for c in posts:
		if c.team!=s.Roster.US:continue
		var u=c.unit
		var target=c.at
		c.at=s.nearest(Vector2(line-(12. if c.kind==HMG else 24.),target.y))
		u.pos=c.at
		u.last=c.at
		u.packing=true
		for m in u.people:
			m.at=s.nearest(c.at+m.slot)
			m.prev=m.at
			m.lift=.0
			m.old_lift=.0
			m.crouch=.0
		s.route(u,target,"携行支援",true)
	for v in armor:
		if v.team!=s.Roster.US:continue
		v.at=s.nearest(Vector2(line-29.,v.at.y))
		v.before=v.at

func carry(s):
	var first=-INF
	var second=-INF
	for u in s.groups[s.Roster.US]:
		if u.kind!=s.Roster.INF or u.alive==0 or u.aboard:continue
		var x=u.visible_center(1.).x
		if x>first:
			second=first
			first=x
		else:second=maxf(second,x)
	var front=second if is_finite(second) else first
	for c in posts:
		var u=c.unit
		if not u.packing or u.alive==0:continue
		var m=u.people[c.gunner]
		if not s.Coordination.standing(m):
			for other in u.people:
				if s.Coordination.standing(other):
					m=other
					break
		u.last=u.pos
		if not u.path.is_empty() and not m.pressure.pinned and m.at.distance_to(u.pos)<4.:
			if u.pos.x<front-(10. if c.kind==HMG else 18.):
				u.pos=u.pos.move_toward(u.path[0],s.STEP*3.85)
				if u.pos==u.path[0]:u.path.remove_at(0)
		c.at=u.pos
		if u.path.is_empty() and m.at.distance_to(u.pos)<2.7:
			u.packing=false
			c.next=s.tick+12
			u.state="架设中"

func operate(s,c):
	if c.unit.packing:return
	c.prev=c.heading
	var u=c.unit
	var live=[]
	for i in u.people.size():
		if s.Coordination.standing(u.people[i]):live.append(i)
	if live.is_empty():
		u.state="停火"
		return
	if c.gunner not in live:
		var former=u.people[c.gunner]
		c.gunner=live[0]
		var replacement=u.people[c.gunner]
		if c.kind==HMG:
			var left=former.ammo
			var feed=former.refill_left
			var kit=replacement.kit
			Gear.equip(replacement,former.kit)
			Gear.equip(former,kit)
			replacement.ammo=left
			replacement.refill_left=feed
		replacement.duty="接替射手"
	var m=u.people[c.gunner]
	if m.at.distance_to(c.at)>.08:
		m.heading=rotate_toward(m.heading,m.at.angle_to_point(c.at),.4)
		m.at=m.at.move_toward(c.at,.145)
		m.stride=.44
		u.state="接替射手"
		return
	if c.kind==HMG and m.refill_left>0:
		if c.reserve>0 and (live.size()>1 or s.tick%2==0):
			Gear.advance(m,s.tick,s.events)
			if m.refill_left==0:c.reserve-=1
		u.state="换弹中" if c.reserve>0 else "弹药用尽"
		m.lift=move_toward(m.lift,.72,.13)
		return
	if c.kind==MORTAR:observe(s,c)
	var pinned=m.pressure.pinned or m.stagger_until>s.tick
	var observer=u.people[live[-1]] if c.kind==MORTAR else m
	var reach=Gear.effective_reach(m) if c.kind==HMG else Gear.effective_reach(observer,MORTAR_REACH)
	var lane=Callable()
	if c.kind==HMG:
		lane=func(actor,p):return gun_lane(s,c,m,actor,p)
	var target=s.contact_system.find_infantry(s,c.team,observer.at,reach,u.id,observer,Vector2.from_angle(c.heading),observer,lane)
	var aim=Vector2.INF
	if target>=0:aim=s.behavior.Corner.origin(s,s.contact_system.actors[target])
	elif c.kind==MORTAR and s.tick-c.received<47:aim=c.report
	# Recheck spot reports at the tube, not just at the observer.
	if aim.is_finite() and (c.at.distance_to(aim)>reach or observer.at.distance_to(aim)>reach):
		aim=Vector2.INF
		target=-1
	if aim.is_finite():c.heading=rotate_toward(c.heading,c.at.angle_to_point(aim),.116)
	for i in live:
		var other=u.people[i]
		other.heading=rotate_toward(other.heading,c.heading,.21)
		other.work_pose=move_toward(other.work_pose,.9 if i==1 and i!=c.gunner and (c.kind==MORTAR or s.tick-c.last<9) else .0,.15)
		other.crouch=1.
		other.stride=.0
	m.aim_at=aim
	m.mark=target if c.kind==HMG else -1
	m.lift=move_toward(m.lift,(.74 if pinned else 1.) if c.kind==HMG else .0,.23)
	m.work_pose=move_toward(m.work_pose,.81 if c.kind==MORTAR and s.tick-c.last<13 else .0,.16)
	var ready=not pinned and s.tick>=c.next and (c.kind!=MORTAR or live.size()>=2)
	if pinned or not aim.is_finite():
		m.sequence_left=0
		u.state="压制中" if pinned else "观察中"
		return
	u.state="装填中" if not ready else "瞄准中"
	if not ready or absf(angle_difference(m.heading,c.at.angle_to_point(aim)))>.16:return
	var d=c.at.distance_to(aim)
	if c.kind==MORTAR:
		if c.reserve<=0:
			u.state="弹药用尽"
			return
		if absf(angle_difference(c.heading,c.at.angle_to_point(aim)))>.002:return
		if d<25. or friends_near(s,c.team,aim,12.):return
		var spot=aim+Vector2.from_angle(s.rng.randf()*TAU)*s.rng.randf_range(1.1,3.2+d*.024)
		if friends_near(s,c.team,spot,10.):return
		var mouth=mortar_tip(s,c)
		if s.grenades.obstruction(p3(s,c.at,.0)+Basis(Vector3.UP,-c.heading)*MORTAR_FOOT,mouth)!=null:return
		launch(s,c.team,MORTAR,mouth,p3(s,spot,.058))
		c.reserve-=1
		c.next=s.tick+(69 if live.size()==3 else 107)+s.rng.randi_range(0,14)
		c.last=s.tick
		u.state="炮击中"
		return
	if m.ready>s.tick or m.ammo<1 or m.lift<.91:return
	var tip=Landing.muzzle(s,m,c.at,d,1.)
	if Landing.masked(s,tip,aim,c.at):return
	var height=s.contact_system.target_height(target)
	if not s.Assault.Command.clear_lane(s,u,m,flat(tip),tip.y,aim,height,c.at):
		u.state="等待射界"
		return
	if m.sequence_left<=0:m.sequence_left=mini(Gear.TRAIN[m.kit],m.ammo)
	s.contact_system.fire_round(s,u,m,c.at,1.,tip,d,height,height)
	fire_count[HMG]+=1
	m.shoulder_until=s.tick+9
	c.last=s.tick
	if not m.sequence_left:c.next=s.tick+s.rng.randi_range(7,14)
	u.state="掩护射击"

func room(s,v,point:Vector2,angle:float)->bool:
	for x in [-2.48,.0,2.48]:
		for y in [-1.28,.0,1.28]:
			var p=point+Vector2(x,y).rotated(angle)
			if not s.valid(p) or not s.walls.room_for_feet(p,.24):return false
			if absf(s.site.ground(p)-s.site.ground(point))>1.:return false
	return true

# A vehicle has its own elevated sight. Test the actual objects (including
# bunker roofs and cliff faces), not the infantry eye line at ground level.
static func visible(s,eye:Vector3,point:Vector3)->bool:
	var a=Vector2(eye.x,eye.z)
	var b=Vector2(point.x,point.z)
	return (s.sight.smoke.is_empty() or s.sight.smoke_limit(a,b)>=1.) and s.grenades.obstruction(eye,point)==null

static func exposed(s,m,p:Vector2)->Vector3:
	var height=s.contact_system.body_height(m)+lerpf(.29,.08,m.motion.y)
	var point=p3(s,p,height)
	var rest=s.walls.support(m)
	if rest>.0:point.y=maxf(point.y,rest+.17)
	return point

static func flat(p:Vector3)->Vector2:
	return Vector2(p.x,p.z)

func drive(s,v):
	v.before=v.at
	v.last_angle=v.angle
	v.last_head=v.head
	v.old_pitch=v.pitch
	v.old_mount=v.mount
	v.old_mg_pitch=v.mg_pitch
	v.old_speed=v.speed
	v.old_travel=v.travel
	v.old_spin=v.spin
	if v.hp<=0.:return
	var orders=v.orders
	orders.decide(s,self,v)
	var aim=orders.main_point
	var spotted=aim.is_finite()
	if not spotted:aim=orders.contact
	var tracking=aim.is_finite()
	var ground=s.site.ground(v.at)
	var kick=Steel.recoil(s.tick-v.last)
	var center=Steel.turret(v,ground,kick).origin
	var yaw=flat(center).angle_to_point(flat(aim)) if tracking else v.head
	v.head=rotate_toward(v.head,yaw,.075)
	var ring=Steel.turret(v,ground,kick)
	var pivot=ring*Steel.TRUNNION
	var elevation=.0
	if tracking:
		var span=flat(pivot).distance_to(flat(aim))
		elevation=atan2(aim.y-pivot.y+.44,span)
	v.pitch=move_toward(v.pitch,clampf(elevation,-.17,.39),.042)
	var laid=absf(angle_difference(v.head,yaw))<.001 and absf(v.pitch-elevation)<.002
	if not spotted:v.masked=0
	elif laid:
		var start=ring*Steel.barrel(v.pitch,kick)*Steel.gun_tip(v.team)
		var clear=v.at.distance_to(flat(aim))<=Steel.MAIN_SPAN and visible(s,center,start) and visible(s,start,aim) and orders.clear_lane(s,self,v,start,aim)
		v.masked=0 if clear else mini(v.masked+1,6)
		if clear and v.speed<.57 and s.tick>=v.reload_at:
			var spread=.56 if orders.main_kind==Command.ARMOR else 2.63
			var scatter=Vector2.from_angle(s.rng.randf()*TAU)*s.rng.randf_range(.15,spread)
			var hit=flat(aim)+scatter
			var end=Vector3(hit.x,aim.y,hit.y)
			if not friends_near(s,v.team,hit,RADIUS[GUN],true) and orders.clear_lane(s,self,v,start,end):
				launch(s,v.team,GUN,start,end)
				v.last=s.tick
				v.reload_at=s.tick+s.rng.randi_range(53,78)
				v.reserve-=1
	# The pintle gun traverses independently. Its axis pivots around
	# the actual roof bracket, including recoil of the suspended hull.
	var id=orders.mg_id
	var infantry=orders.mg_point
	var socket=ring*(Steel.ROOF+Steel.PINTLE)
	var engage=infantry.is_finite() and v.mg>0 and v.at.distance_to(flat(infantry))<=Steel.SECOND_SPAN
	var relative=(ring.basis.inverse()*(infantry-socket)) if engage else Vector3.RIGHT
	var angle=flat(relative).angle() if engage else .0
	var pitch=atan2(relative.y,flat(relative).length())
	v.mount=rotate_toward(v.mount,v.head+angle,.225)
	v.mg_pitch=move_toward(v.mg_pitch,clampf(pitch,-.28,.61),.078)
	if not engage:
		v.burst=0
		return
	if s.tick<v.next or absf(angle_difference(v.mount,v.head+angle))>.002 or absf(v.mg_pitch-pitch)>.002:return
	var start=ring*Steel.mount_frame(v.mount-v.head,v.mg_pitch)*Steel.MG_TIP
	if not visible(s,socket,start) or not visible(s,start,infantry) or not orders.clear_lane(s,self,v,start,infantry):return
	if v.burst==0:v.burst=s.rng.randi_range(5,9)
	var point=flat(infantry)
	var p=point+Vector2.from_angle(s.rng.randf()*TAU)*s.rng.randf_range(.04,1.76)
	var end=Vector3(p.x,infantry.y,p.y)
	var hit=s.grenades.obstruction(start,end)
	if hit!=null:end=hit[0]
	if not orders.clear_lane(s,self,v,start,end):return
	# Only a newly observed actor is eligible for a hit. The end of a
	# burst on a vacated spot can still generate a normal near miss.
	var landed=id>=0 and hit==null and p.distance_to(point)<.38
	var tip=flat(start)
	s.events.append(["vehicle_shot",tip,flat(end),v.team,4,landed,s.tick,"mount",tip,start.y,1,Vector4(end.x,end.y,end.z,Landing.ACTOR if landed else (Landing.WALL if hit!=null else Landing.FLOOR))])
	if landed:
		var man=s.contact_system.actors[id]
		man.notice_origin=tip
		man.notice_until=s.tick+7
		s.apply_pressure(s.contact_system.owners[id],man,.92,false,.72,true)
	v.mg-=1
	v.burst-=1
	v.secondary=s.tick
	v.next=s.tick+(1 if v.burst else 12)
	fire_count[0]+=1


func step(s):
	for c in posts:operate(s,c)
	for v in armor:
		drive(s,v)
		s.air.vehicle(s,v)
