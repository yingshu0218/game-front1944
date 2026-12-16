extends RefCounted
## Each side has one shuttle and one mobile aid station. Neither earns capture points.
## The two navigation grids share map coordinates but the fleet needs more clearance.
const Armor=preload("res://src/armor.gd")
const Rolling=preload("res://src/rolling.gd")
const Driver=preload("res://src/driver.gd")
const BRAKING=7
const TYPES=Armor.NAMES
const PER_SIDE=6
var armor=Armor.new()
var mobile=[]
const STOP=0
const APPROACH=1
const BOARD=2
const DRIVE=3
const UNLOAD=4
const SERVICE=5
const PARK=6
const TREAT_RADIUS=13.0
const STEP=.1
class Vehicle:
	var dual=null
	var drive=preload("res://src/rolling.gd").new()
	func visible_at(alpha):
		return old_body.lerp(body,alpha)
	func visible_speed(alpha):
		return absf(lerpf(drive.previous_velocity,drive.velocity,alpha))
	var range_now:=-1.
	var hp:=0.
	var cool:=0.
	var top:=0.
	var last_top:=0.
	var aim:=0.
	var flare:=0.
	var flash:=0.
	var hold_until:=0
	var lane:=-1
	var contact:=false
	var active:=true
	var disabled:=false
	var eta:=0.
	var wreck_time:=0.
	var escort
	var team:=0
	var kind:=0
	var pos:=Vector2.ZERO
	var prev:=Vector2.ZERO
	var body:=Vector2.ZERO
	var old_body:=Vector2.ZERO
	var lateral:=Vector2.ZERO
	var following:=0.
	var dest:=Vector2.ZERO
	var drop:=Vector2.ZERO
	var angle:=0.
	var old_angle:=0.
	var speed:=0.
	var travel:=0.
	var wheels:=0.
	var path:=PackedVector2Array()
	var phase:=0
	var pickup_tick:=-1
	var wait:=0.
	var check:=0
	var unit
	var was_auto:=false
	var auto:=true
	var state:="待命"
	var base:=Vector2.ZERO
	func loaded():
		return unit!=null and unit.aboard
	func display():
		return Armor.title(team,kind)

var cars=[]
var trips=[0,0]
var carried=[0,0]
var treated=[0,0]
var roads=AStarGrid2D.new()
var near_walls={}
var near_trees={}

func is_road(p):
	var main=absf(p.y-1.6*sin(p.x*.045))
	var branch=absf(absf(p.y+sin(p.x*.058))-62.)
	var cross=absf(p.x-.292*p.y-1.6*sin(p.y*.09))
	var a=absf(p.x+95+sin(p.y*.092)*1.8)
	var b=absf(p.x-88+sin(p.y*.085)*1.8)
	return main<=3.35 or branch<=2.4 or cross<=2.55 or a<2.1 or b<2.1

func init(s,land):
	roads.region=s.grid.region
	roads.cell_size=s.grid.cell_size
	roads.offset=s.grid.offset
	roads.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	roads.default_compute_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	roads.default_estimate_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	roads.update()
	for i in 145:
		for j in 109:
			var c=Vector2i(i,j)
			var p=s.world(c)
			if absi(int(p.x))>140 or absi(int(p.y))>104:
				roads.set_point_solid(c)
			elif not is_road(p):
				roads.set_point_weight_scale(c,1.83 if not s.cover_tiles.has(c) else 3.36)
	for r in s.blockers:
		block(s,r.grow(2.53))
		var lo=s.cell(r.position-Vector2(5.,5.))
		var hi=s.cell(r.end+Vector2(5.,5.))
		for a in range(lo.x,hi.x+1):
			for b in range(lo.y,hi.y+1):
				var tile=Vector2i(a,b)
				if not near_walls.has(tile):near_walls[tile]=[]
				near_walls[tile].append(r)
	for t in land.trees:
		var p=Vector2(t[0],t[1])
		var tile=s.cell(p)
		for a in range(tile.x-3,tile.x+4):
			for b in range(tile.y-3,tile.y+4):
				var point=Vector2i(a,b)
				if not near_trees.has(point):near_trees[point]=[]
				near_trees[point].append(p)
		block(s,Rect2(p-Vector2(1.5,1.5),Vector2(3,3)))
	for box in [Vector2(7,-5),Vector2(31,68),Vector2(-39,-62),Vector2(-23,6),Vector2(26,74),Vector2(-98,16),Vector2(-12,-19),Vector2(-120,-8),Vector2(123,9),Vector2(33,75)]:
		block(s,Rect2(box-Vector2(2.4,2.1),Vector2(7.5,4.2)))
	for p in [Vector2(-46,51),Vector2(-52,57),Vector2(-58,45),Vector2(66,-62),Vector2(76,-72),Vector2(74,-61),Vector2(93,43),Vector2(-82,-57),Vector2(-14,50),Vector2(88,-31)]:
		block(s,Rect2(p-Vector2(3.2,3.2),Vector2(6.4,6.4)))
	for team in 2:
		for k in PER_SIDE:
			var v=Vehicle.new()
			v.team=team
			v.kind=k
			v.angle=PI*team
			v.old_angle=v.angle
			v.base=parking(s,Vector2((-1 if team==0 else 1)*(99 if s.mode==s.BASE else 79)-k*9*(1-2*team),k*7*(1-2*team)))
			if k>=2:
				var spread=[Vector2(62,-39),Vector2(74,25),Vector2(92,-8),Vector2(102,1)][k-2]
				if s.mode==s.BASE:
					spread.x+=16. if k<4 else 8.
					if k==4:spread=Vector2(104,-9)
					if k==5:spread=Vector2(110,1)
				if s.mode==s.LAB:spread.x-=14.
				if team==0:spread.x*=-1.
				v.base=vehicle_stop(s,v,spread)
				armor.roster.append(v)
				armor.activate(s,v,v.base)
			v.pos=v.base
			v.prev=v.pos
			v.body=v.pos
			v.old_body=v.pos
			v.dest=v.pos
			cars.append(v)
	mobile=cars.duplicate()

func block(s,r):
	var a=s.cell(r.position)
	var b=s.cell(r.end)
	for x in range(a.x,b.x+1):
		for z in range(a.y,b.y+1):
			var c=Vector2i(x,z)
			if r.has_point(s.world(c)):roads.set_point_solid(c)

func parking(s,p):
	var c=s.cell(p)
	if not roads.is_point_solid(c):return s.world(c)
	var nearest=Vector2.INF
	var dist=INF
	for k in range(1,16):
		for x in range(-k,k+1):
			for y in range(-k,k+1):
				if maxi(absi(x),absi(y))!=k:continue
				var j=c+Vector2i(x,y)
				if not roads.is_in_boundsv(j) or roads.is_point_solid(j):continue
				var q=s.world(j)
				var d=q.distance_squared_to(p)
				if d<dist:
					dist=d
					nearest=q
		if nearest.is_finite() and dist<4.*k*k:return nearest
	return nearest if nearest.is_finite() else Vector2.ZERO

func free_space(v,q):
	for other in cars:
		if other.active and other!=v and (other.dest.distance_squared_to(q)<59. or other.pos.distance_squared_to(q)<58.2 and other.path.is_empty()):return false
	return true

func vehicle_stop(s,v,p):
	var q=parking(s,p)
	if free_space(v,q):return q
	var best=INF
	var point=q
	for i in range(-6,7):
		for j in range(-6,7):
			var c=s.cell(q)+Vector2i(i,j)
			if not roads.is_in_boundsv(c) or roads.is_point_solid(c):continue
			var loc=s.world(c)
			if not free_space(v,loc):continue
			var value=loc.distance_to(p)+.025*loc.distance_to(v.pos)+(.6 if not is_road(loc) else 0.)
			if value<best:
				best=value
				point=loc
	return point

func route(s,v,p):
	var q=vehicle_stop(s,v,p)
	var start=s.cell(parking(s,v.pos))
	var trail=roads.get_point_path(start,s.cell(q))
	if trail.is_empty():return false
	v.dest=q
	v.drive.new_goal(v.pos)
	v.path.clear()
	# Drop redundant collinear points, but retain the inside of every turn.
	for j in trail.size():
		if j==0 and v.pos.distance_squared_to(trail[j])<2.1:continue
		if j>0 and j+1<trail.size() and trail[j]-trail[j-1]==trail[j+1]-trail[j]:continue
		v.path.append(trail[j])
	return true

func recover_route(s,v):
	# A parked vehicle may close a route. Replan on the shared grid, then
	# restore its walkability before processing another driver's request.
	var cells=[]
	var start=s.cell(parking(s,v.pos))
	var end=s.cell(v.dest)
	for other in mobile:
		if other==v or other.pos.distance_squared_to(v.pos)>625.:continue
		for i in range(-3,4):
			for j in range(-3,4):
				var c=s.cell(other.pos)+Vector2i(i,j)
				if c==start or c==end or not roads.is_in_boundsv(c) or roads.is_point_solid(c):continue
				var d=s.world(c)-other.pos
				if d.length_squared()<23.5 and s.world(c).distance_squared_to(v.pos)>4.1:
					roads.set_point_solid(c)
					cells.append(c)
	var path=roads.get_point_path(start,end)
	for c in cells:roads.set_point_solid(c,false)
	if path.size()>start.distance_to(end)*1.59+6. or path.size()<2:
		path=roads.get_point_path(start,end)
	if path.size()<2:return
	v.drive.passed=v.pos
	v.drive.side_shift=0.
	v.path.clear()
	for i in range(1,path.size()):
		if i+1<path.size() and path[i]-path[i-1]==path[i+1]-path[i]:continue
		v.path.append(path[i])

func car(t,k):
	return cars[PER_SIDE*t+k]

func boarded_count(u):
	if not u.waiting:return 0
	var bus=car(u.team,0)
	if bus.phase!=BOARD:return 0
	return clampi(int((1.31-bus.wait)*u.people.size()/1.3),0,u.people.size())

func prepare(s,t):
	var v=car(t,0)
	if v.loaded():return "运输车正载客，抵达后即可再次派车"
	if v.unit and not v.was_auto:return "运输车已派出，可先取消上一趟"
	return ""

func book(s,u,goal,automatic=false):
	var v=car(u.team,0)
	if u.alive<=0 or u.aboard or s.editing:return "当前班组无法乘车"
	if u.hurt>0:return "班组有伤员，救护完成后再派车"
	if u.medwork>0:return "班组正在照护伤员，请稍后叫车"
	if u.pos.distance_to(goal)<12:return "路程很短，请选择更远的下车点"
	if v.unit!=null:
		if automatic or v.loaded() or not v.was_auto:return "运输车正在接送另一班"
		cancel(s,v)
	if not route(s,v,u.pos):return "车辆暂时无法抵达，请更换接车位置"
	if not automatic:s.clear_objective(u)
	v.unit=u
	v.drop=s.nearest(goal)
	v.was_auto=automatic
	v.auto=automatic
	v.phase=APPROACH
	v.pickup_tick=s.tick
	v.state="前往接人"
	s.behavior.reset_unit(u,s.tick)
	s.contact_system.stop(u,s.tick)
	u.waiting=true
	u.auto=automatic
	u.path.clear()
	u.dest=u.pos
	u.entrench=0.
	u.dug=false
	u.state="等待上车"
	u.order=u.state
	return ""

func detach(s,v,place):
	var u=v.unit
	if u==null:return
	if u.aboard:
		u.aboard=false
		u.pos=s.nearest(v.pos)
		u.last=u.pos
		for i in u.people.size():
			var m=u.people[i]
			var exit_offset=Vector2((i-(u.people.size()-1)*.5)*.49,2.22 if i%2 else -2.22).rotated(v.angle)
			m.at=s.nearest(u.pos+exit_offset)
			m.prev=m.at
			m.detour.clear()
			m.face=v.angle
		if place:
			trips[v.team]+=1
			carried[v.team]+=u.alive
			if v.team==s.side and v.pos.distance_to(v.drop)<10.:s.dispatch.append(["运输车送达第 %02d 班  ·  %d 人"%[u.id+1,u.alive],s.age])
	u.waiting=false
	u.auto=v.was_auto
	u.decision=s.tick+38
	u.next_ride=s.tick+400
	u.goal=-1
	u.dest=u.pos
	u.state="驻守"
	u.order="驻守"
	u.path.clear()
	v.unit=null
	if place and u.pos.distance_to(v.drop)>1.5:s.route(u,v.drop,"前往")

func cancel(s,v,finish=false):
	detach(s,v,finish)
	v.dest=v.pos
	v.path.clear()
	v.phase=STOP
	v.state="待命"
	v.wait=0.
	v.drive.new_goal(v.pos)
	v.check=s.tick+15

func order(s,v,action,p=Vector2.ZERO):
	if not v.active:return "车辆不在场"
	v.escort=null
	v.lane=-1
	if action=="auto":
		v.auto=true
		v.check=s.tick
		if v.unit==null:cancel(s,v)
		return ""
	if s.editing:
		v.pos=vehicle_stop(s,v,p)
		v.drive=Rolling.new()
		v.travel=0.
		v.wheels=0.
		v.path.clear()
		v.speed=0.
		v.prev=v.pos
		v.body=v.pos
		v.old_body=v.pos
		v.lateral=Vector2.ZERO
		v.dest=v.pos
		return "部署完成"
	if action=="hold":
		v.auto=false
		if v.loaded():
			v.phase=BRAKING
			v.path.clear()
			v.dest=v.pos
			v.was_auto=false
		else:cancel(s,v)
		v.state="制动中" if v.speed>.05 else "待命"
		return "停车后下车" if v.loaded() else ("正在减速停车" if v.speed>.05 else "原地待命")
	var dest=(v.base if v.kind>=2 else s.HOMES[v.team]+Vector2(0,7*v.kind)) if action=="back" else p
	if v.unit and not v.loaded():cancel(s,v)
	if not route(s,v,dest):return "道路受阻，请选择其他位置"
	v.auto=false
	v.phase=DRIVE if v.loaded() else PARK
	v.drop=s.nearest(dest)
	v.state="运送中" if v.loaded() else "行驶中"
	return "已更新下车点" if v.loaded() else "车辆正在执行命令"

func triage(s,v):
	v.check=s.tick+16
	var best=-INF
	var help_at=Vector2.ZERO
	var many=0
	for u in s.units:
		if u.team!=v.team or u.hurt<=0:continue
		for m in u.people:
			if m.wounded<=0. or m.lost or m.assigned_medic:continue
			var distance=v.pos.distance_to(m.at)
			var weight=u.hurt*2.+(4. if u.alive==0 else 0.)-distance*.047
			if distance<TREAT_RADIUS:weight+=5.
			if u.kind==2 and u.alive>0:weight-=2.2
			if weight>best:
				best=weight
				help_at=m.at
			many+=1
	if many>0:
		if v.body.distance_to(help_at)<TREAT_RADIUS-1.:
			v.path.clear()
			v.dest=v.pos
			v.state="就地救护"
		else:
			if v.dest.distance_to(help_at)>6. or v.path.is_empty():route(s,v,help_at)
			v.state="赶往伤员"
		v.phase=SERVICE
	elif v.phase!=SERVICE or v.path.is_empty():
		# Stand close to the busiest group when there are no outstanding calls.
		var lane=1
		var strength=-1
		for j in [1,0,2]:
			var n=s.heads[v.team][j]
			if n>strength:
				lane=j
				strength=n
		var loc=s.POSTS[lane]+Vector2(-19 if v.team==0 else 19,5 if v.team==0 else -5)
		if v.pos.distance_to(loc)>10 and (v.dest.distance_to(loc)>9 or v.path.is_empty()):
			route(s,v,loc)
		v.phase=SERVICE
		v.state="救护待命" if v.path.is_empty() else "前往值守"

func dispatch(s,v):
	v.check=s.tick+24
	var best=0.
	var passenger
	for u in s.units:
		if u.team!=v.team or u.alive<3 or u.medwork>0 or u.hurt>0 or u.aboard or u.waiting or not u.auto:continue
		if u.mission or u.next_ride>s.tick or u.path.is_empty() or u.goal<0 or u.retreat>0. or u.contact:continue
		var distance=u.pos.distance_to(u.dest)
		var pickup=v.pos.distance_to(u.pos)
		if distance<45 or pickup>distance*.81:continue
		var value=distance-pickup*1.45+u.alive+ (25. if absf(u.pos.y-v.pos.y)<10. else 0.)
		if value>best:
			best=value
			passenger=u
	if passenger:
		book(s,passenger,passenger.dest,true)
	elif v.pos.distance_to(v.base)>20 and v.path.is_empty() and v.speed<.05:
		route(s,v,v.base)
		v.state="返回待命"
		v.phase=PARK

func clear_body(s,v,center,heading,forecast=.0):
	if not s.valid(center) or absf(center.x)>140.9 or absf(center.y)>104.9:return false
	var axis=Vector2.from_angle(heading)
	var side=Vector2(-axis.y,axis.x)
	var margin=1.28 if v.kind<=3 else 1.53
	var cell=s.cell(center)
	if near_trees.has(cell):
		for tree in near_trees[cell]:
			var d=tree-center
			if absf(axis.dot(d))<3.12 and absf(side.dot(d))<margin+.1:return false
	if near_walls.has(cell):
		# Four separating axes against the actual rectangles, not the
		# inflated two-metre infantry navigation cells.
		for rect in near_walls[cell]:
			var half=rect.size*.5
			var d=rect.get_center()-center
			var length=3.12 if v.kind<5 else 3.46
			if absf(d.x)>half.x+absf(axis.x)*length+absf(axis.y)*margin:continue
			if absf(d.y)>half.y+absf(axis.y)*length+absf(axis.x)*margin:continue
			if absf(d.dot(axis))>length+axis.abs().dot(half):continue
			if absf(d.dot(side))>margin+side.abs().dot(half):continue
			return false
	for other in mobile:
		if other==v or center.distance_squared_to(other.pos)>400.:continue
		var point=other.body
		if forecast>.0:point+=Vector2.from_angle(other.angle)*other.drive.velocity*minf(forecast,.7)
		if overlap(center,heading,point,other.angle)!=Vector2.ZERO:return false
	return true

func separate(a,b):
	return overlap(a.body,a.angle,b.body,b.angle)

func overlap(ap,aa,bp,ba):
	var d=bp-ap
	if d.length_squared()>64:return Vector2.ZERO
	var x=Vector2.from_angle(aa)
	var y=Vector2.from_angle(ba)
	var depth=INF
	var solution=Vector2.ZERO
	for axis in [x,x.orthogonal(),y,y.orthogonal()]:
		var radius=3.48*(absf(x.dot(axis))+absf(y.dot(axis)))+1.58*(absf(x.cross(axis))+absf(y.cross(axis)))
		var along=d.dot(axis)
		var penetration=radius-absf(along)
		if penetration<=.001:return Vector2.ZERO
		if penetration<depth:
			depth=penetration
			solution=axis*(depth+.014)*(1. if along>=0 else -1.)
	return solution

func advance(s,v):
	v.drive.prepare(self,v)
	# If an automated pickup keeps circling an occupied waypoint, brake
	# beside the waiting group. Boarding still waits for a complete stop.
	if v.was_auto and v.phase==APPROACH and v.unit and s.tick-v.pickup_tick>96 and not v.path.is_empty():
		if v.speed<2.8 and v.pos.distance_squared_to(v.unit.pos)<27.04 and s.sight.clear(v.pos,v.unit.pos):
			v.path.clear()
			v.dest=v.pos
			v.drive.reverse_for=0.
	if v.was_auto and v.phase==APPROACH and v.unit and v.drive.escape_count>10 and v.speed<.12 and not v.path.is_empty():
		var abandoned=v.unit
		var goal=v.drop
		cancel(s,v)
		s.route(abandoned,goal,"前往")
	if v.loaded() and v.was_auto and v.phase==DRIVE:
		var remaining=v.pos.distance_to(v.drop)
		var improvement=v.drive.pickup.distance_to(v.drop)-remaining
		if v.speed<.001 and ((remaining<23. and improvement>26. and v.drive.escape_count>=2) or v.drive.escape_count>=12 and improvement>15.):
			# If the final street is jammed, stop here and finish on foot.
			v.path.clear()
			v.dest=v.pos
			v.state="提前下车"
			if v.team==s.side:s.dispatch.append(["道路受阻  ·  班组步行前往目的地",s.age])
	var top=11.4*Armor.PACE[v.kind]
	if v.drive.manual:
		v.drive.integrate(self,s,v,top)
		return
	if v.unit and (v.unit.alive<=0 or (v.unit.hurt>0 and not v.loaded())):
		cancel(s,v)
		if v.team==s.side:s.dispatch.append(["接送已中止  ·  班组需要救护",s.age])
	if v.kind>=2:armor.plan(s,v)
	elif v.auto and v.check<=s.tick and v.unit==null:
		if v.kind==1:triage(s,v)
		else:dispatch(s,v)
	Driver.request(self,s,v,top)
	Driver.clearance(self,s,v)
	v.drive.integrate(self,s,v,top)
	if v.loaded():
		v.unit.pos=v.pos
		v.unit.last=v.prev
		v.unit.dest=v.drop
	if not v.path.is_empty() or v.speed>.001 or absf(v.drive.yaw_rate)>.01:return
	match v.phase:
		BRAKING:
			cancel(s,v)
			v.auto=false
		STOP:
			if v.state=="制动中":v.state="待命"
		APPROACH:
			v.phase=BOARD
			v.wait=1.3+maxf(.0,v.pos.distance_to(v.unit.pos)-2.4)*.43
			v.state="正在上车"
			v.unit.state=v.state
		BOARD:
			v.wait-=STEP
			if v.wait<=0:
				if not route(s,v,v.drop):
					cancel(s,v)
					return
				v.phase=DRIVE
				v.state="运送中"
				s.contact_system.stop(v.unit,s.tick)
				v.drive.pickup=v.pos
				v.unit.aboard=true
				v.unit.pos=v.pos
				v.unit.contact=false
				v.unit.waiting=false
				v.unit.state="乘车中"
		DRIVE:
			v.phase=UNLOAD
			v.wait=.9
			v.state="正在下车"
		UNLOAD:
			v.wait-=STEP
			if v.wait<=0:
				if not v.was_auto:v.auto=true
				cancel(s,v,true)
		PARK:
			v.phase=STOP
			v.state="待命"
		SERVICE:
			v.state="救护值守" if v.state!="就地救护" else v.state

func step(s):
	mobile.clear()
	for v in cars:
		if not v.active:armor.replacements(s,v)
		if v.active:mobile.append(v)
	for v in mobile:advance(s,v)
