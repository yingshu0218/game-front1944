extends RefCounted
const Reflex=preload("res://src/near_miss.gd")
var reflex=Reflex.new()
const AreaOrder=preload("res://src/area_order.gd")
const Relay=preload("res://src/squad_relay.gd")
## Simulation time is independent of the display rate. Coordinates are map X/Z.
const Roster=preload("res://src/roster.gd")
const Pose=preload("res://src/posture.gd")
const Fleet=preload("res://src/fleet.gd")
var fleet=Fleet.new()
const Relief=preload("res://src/relief.gd")
var relief=Relief.new()
var traffic=preload("res://src/passage.gd").new()
var behavior=preload("res://src/behavior.gd").new()
const Contact=preload("res://src/contact.gd")
var contact_system=Contact.new()
var sight=preload("res://src/sight.gd").new()
var heads=[[0,0,0],[0,0,0]]
var planned=[[0,0,0],[0,0,0]]
var demand=[[0.,0.,0.],[0.,0.,0.]]
var shifts=[0,0]
const BASE = 0
const FIELD = 1
const LAB = 2
const STEP = 0.1
const LIMIT = 600.0
const HALF = Vector2(144,108)
const POSTS = [Vector2(-20,-62),Vector2.ZERO,Vector2(20,62)]
const LOCATIONS = ["苹果园","圣弥村","货运站"]
const KEYS = ["A","B","C"]
const HOMES = [Vector2(-118,0), Vector2(118,0)]
const TYPES = ["步兵班","工兵班","救护组"]
const KINDS = ["营房","仓库","救护站"]
const COST = [75,55,65]
const TROOP_COST = Roster.COST
const POSITIONS = ["左","中","右"]

const Stride=preload("res://src/stride_action.gd")
const Response=preload("res://src/reaction_motion.gd")
const Reactions=preload("res://src/companions.gd")
var resting=[]
class Trooper:
	var lost_at := -200
	var rise_tick := -1
	var look_at_point := Vector2.ZERO
	var look_at_tick := -200
	var parting := false
	var farewell_until := -1
	var glance_size := 0.
	var glance_side := 1.
	var touch_id := -1
	var touch_tick := -200
	var touch_start := -200
	var contact_tick := -200
	var pair_pos := Vector2.ZERO
	var at := Vector2.ZERO
	var prev := Vector2.ZERO
	var face := 0.0
	var slot := Vector2.ZERO
	var stamina := 1.0
	var nerve := 1.0
	var wounded := 0.0
	var hp := 1.0
	var kit := 0
	var exchanges := 0
	var successes := 0
	var duty := ""
	var hit_tick := -100
	var sequence_left := 0
	var series_step := 0
	var last_span := .0
	var stagger_until := -1
	var helping := false
	var lost := false
	var motion := Vector4.ZERO
	var previous_pose := Vector4.ZERO
	var walking := Vector3.ZERO
	var previous_walk := Vector3.ZERO
	var step_cycle := 0.
	var previous_step := 0.
	var last_pace := 0.
	var old_travel := Vector4.ZERO
	var travel_sample := Vector4.ZERO

	# A quadratic segment through adjacent displacements. The derivative at
	# either end is shared with the next segment. Subtract the same fraction
	# from position, foot phase and yaw so the supporting sole stays still.
	func path_correction(t:float)->Vector4:
		return old_travel*(.5*(1.-t)*(1.-t))+travel_sample*(.5*t*(2.-t))

	func visible_at(t:float)->Vector2:
		var lag=path_correction(t)
		return prev.lerp(at,t)-Vector2(lag.x,lag.y)

	func visible_stride(t:float)->float:
		return lerpf(previous_step,step_cycle,t)-path_correction(t).z

	func visible_heading(t:float)->float:
		return lerp_angle(old_heading,heading,t)-path_correction(t).w

	var impulse := Vector4.ZERO
	var was_impulse := Vector4.ZERO
	var follow := Vector4.ZERO
	var was_follow := Vector4.ZERO
	var load_pose := Vector4(0.,0.,0.,1.)
	var was_load := Vector4(0.,0.,0.,1.)
	var left_plant := Vector4(0.,0.,0.,-8192.)
	var right_plant := Vector4(0.,0.,0.,-8192.)
	var evade := Reflex.CLEAR
	var evade_at := -1
	var evade_until := -1
	var evade_next := 0
	var evade_stop := Vector2.INF
	var evade_side := 1.
	var near_from := Vector2.ZERO
	var near_point := Vector2.ZERO
	var near_peak := .0
	var near_load := .0
	var flinch := .0
	var old_flinch := .0
	var dip_until := 0
	var dip_after := 0
	var preference := 0
	var pending_stance := 0
	var react_at := 0
	var gesture := 0.
	var previous_gesture := 0.
	var gait := 0.0
	var old_gait := 0.0
	var heading := 0.0
	var old_heading := 0.0
	var stride := 0.
	var crouch := 0.
	var work_pose := 0.
	var down := 0.
	var old_pose := Vector4.ZERO
	var detour := PackedVector2Array()
	var retry := 0.0
	var cover := false
	var mark := -1
	# A visual focus between actions. It never pins the feet or emits events.
	var watching := -1
	var aim_at := Vector2.INF
	var next_scan := 0
	var ready := 0
	var until := 0
	var fired := -100
	var rest := 0
	var lift := 0.
	var kick := 0.
	var old_lift := 0.
	var old_kick := 0.
	var work_kind := 0
	var treated := false
	var fall := 0
	# Capture the incoming pose once. Never infer it again from the moving
	# camera or the fading locomotion state.
	var impact_pose := Vector4.ZERO
	var fall_ticks := 8
	var collapse := 0
	var preview_form := -1
	var weight_side := 1.
	var protect := 0.
	var was_protect := 0.
	var check_side := 0.
	var was_check := 0.
	var step_around_until := -1
	var step_around_point := Vector2.ZERO
	var step_around_side := 0.
	var arrival_gap := 0.
	var relay_role := Relay.FREE
	var relay_side := -1
	var relay_point := Vector2.INF
	var relay_start := Vector2.INF
	var relay_stop := 0
	var relay_depart := -1
	var on_route := false
	var tracking_step := false
	var move_style := 0
	var beat_until := -1
	var next_beat := 0
	var shift_goal := Vector2.INF
	var shift_until := -1
	var next_shift := 0
	var face_after := 0
	var coast_ticks := 0
	var check_until := -1
	var check_after := -1
	var seat := -1
	var settled := false
	var seat_until := 0
	var seek_after := -1
	var stalled := 0
	var best_gap := INF
	var recheck := 0
	var breath := 0
	var hesitate := 0
	var start_at := 0
	var strain := 0.
	var energy := 1.
	var speed := 0.
	var job := 0
	var hand := 0
	var job_spot := Vector2.ZERO
	var job_face := 0.
	var on_bed := false
	var attended := false
	var assigned_medic := false
	var job_height := 0.
	var height := 0.
	var old_height := 0.
	var brace := 0.
	var old_brace := 0.
	var yielding := false
	var bias := Vector2.ZERO
	var avoidance := Vector2.ZERO
	var free_step := 0.
	var gap := .39
	var passing := 0.
	var old_passing := 0.
	var lean := 0.
	var was_lean := 0.
	var angular_rate := 0.
	var accents := Vector4.ZERO
	var was_accents := Vector4.ZERO
	var settle := 0.
	var was_settle := 0.
	var rest_r := Vector4(0.,0.,0.,-1.)
	var rest_l := Vector4(0.,0.,0.,-1.)
	var old_r := Vector4(0.,0.,0.,-1.)
	var old_l := Vector4(0.,0.,0.,-1.)
	var release := Vector4.ZERO
	var pivot := 0
	var planted := 1

	func avoiding()->bool:
		return evade>=Reflex.DUCK

class Unit:
	var mission=null
	var relay=Relay.new()
	var id := 0
	var team := 0
	var kind := 0
	var pos := Vector2.ZERO
	var dest := Vector2.ZERO
	var path := PackedVector2Array()
	var people := []
	var order := "驻守"
	var state := "驻守"
	var auto := true
	var alive := 0
	var front := 0
	var extent := 0.
	var range_now := -1.
	var edge := .0
	var check_space := 0
	var contact_hold := false
	var arriving := false
	var cross_scene := false
	var shift_after := 0
	var beat_after := 0
	var line_dir := Vector2.ZERO
	var aiming := 0
	var last_shot := -100
	var tasks := {}
	var aid_after := 0
	var medwork := 0
	var alert := 0
	var gather := 0
	var next_wait := 0
	var drift := 0.
	var vigor := 1.
	var sheltered := 0
	var regaining := 0
	var evading := 0
	var hurrying := 0
	var resting := 0
	var hurt := 0
	var morale := 100.0
	var cooldown := 0.0
	var aid := 0.0
	var entrench := 0.0
	var dug := false
	var shelter := 0.0
	var contact := false
	var decision := 0
	var look := 0.
	var inspired := 0
	var shock := 0
	var formation := 0
	var stance := 0
	var signal_until := -1
	var lead := 0
	var speaker := -1
	var facing := 0.
	var lane := 0
	var walk := 0.0
	var goal := -1
	var waiting := false
	var aboard := false
	var next_ride := 0
	var assigned := -1
	var until := 0
	var care := false
	var retreat := 0.0
	var last := Vector2.ZERO
	func total():
		return alive+hurt

var mode := FIELD
var side := 0
var max_people := 200
var tick := 0
var age := 0.0
var units := []
var troops := [0,0]
var injuries := [0,0]
var rescued := [0,0]
var fallen := [0,0]
var score := [0.0,0.0]
var supplies := [165.0,165.0]
var cooldown := [0.,0.]
var control := [0.,0.,0.]
var owner := [-1,-1,-1]
var structures := []
var queues := [[],[]]
var events := []
var dispatch := []
var winner := -1
var editing := false
var rng := RandomNumberGenerator.new()
var grid := AStarGrid2D.new()
var cover_tiles := {}
var blockers := []
var serial := 0
var land

func _init():
	grid.region = Rect2i(0,0,145,109)
	grid.cell_size = Vector2(2,2)
	grid.offset = -HALF
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	land = JSON.parse_string(FileAccess.get_file_as_string("res://assets/land.json"))
	for b in land.buildings:
		var s = Vector2(b[2],b[3])
		var rect = Rect2(Vector2(b[0],b[1])-s*.5,s)
		blockers.append(rect)
		sight.add(rect)
		_mark(rect.grow(2.3),false)
		_mark(rect.grow(.88),true)
	for b in land.shelter:
		var s = Vector2(b[2],b[3])
		_mark(Rect2(Vector2(b[0],b[1])-s*.5,s).grow(2.0),false)
	for t in land.trees:
		cover_tiles[cell(Vector2(t[0],t[1]))] = true

	behavior.index_scene(self)

func _mark(rect,solid):
	var a = cell(rect.position)
	var b = cell(rect.end)
	for i in range(a.x,b.x+1):
		for j in range(a.y,b.y+1):
			var c = Vector2i(i,j)
			if rect.has_point(world(c)):
				if solid: grid.set_point_solid(c)
				else: cover_tiles[c] = true

func cell(p):
	return Vector2i(((p+HALF)*.5).round().clamp(Vector2.ZERO,HALF))

func world(c):
	return Vector2(c)*2-HALF

func valid(p):
	return abs(p.x)<144 and abs(p.y)<108 and not grid.is_point_solid(cell(p))

func nearest(p):
	p = p.clamp(-HALF+Vector2(2,2),HALF-Vector2(2,2))
	if valid(p): return p
	var c = cell(p)
	for i in range(1,10):
		var best = Vector2.INF
		for a in range(-i,i+1):
			for b in range(-i,i+1):
				if max(abs(a),abs(b))!=i: continue
				var q = world(c+Vector2i(a,b))
				if valid(q) and q.distance_squared_to(p)<best.distance_squared_to(p): best = q
		if best.is_finite(): return best
	return Vector2.ZERO

func start(chosen,count,player,seed_value=441):
	resting.clear()
	rng.seed = seed_value
	mode = chosen
	max_people = int(count/2)
	side = player
	editing = mode==LAB
	fleet.init(self,land)
	for team in 2:
		var layout=Roster.layout(team,max_people-(20 if mode==BASE else 0))
		for j in layout.size():
			var lane = j%3
			var idx = int(j/3)
			var spread = (idx%3-1)*13.2
			var center = 59 if mode==LAB else (91 if mode==BASE else 69)
			var p = Vector2((center+int(idx/3)*14)*(-1 if team==0 else 1), (lane-1)*59+spread)
			p += Vector2(rng.randf_range(-2.2,2.2),rng.randf_range(-1,1))
			var u = spawn(team,layout[j].x,p,lane,layout[j].y)
			u.auto = true
	for u in units:
		for member in u.people:
			steer_around_cars(member)
			member.prev=member.at
	refresh_numbers()
	dispatch.append(["已部署 • "+str(troops[0]+troops[1])+" 人",age])

func spawn(team,kind,p,lane,amount=0):
	if amount<=0:amount=Roster.size_of(team,kind)
	assert(amount>0 and amount<Roster.BLOCK and (kind!=0 or amount==Roster.size_of(team,kind)))
	var u = Unit.new()
	u.id = serial
	serial+=1
	u.team = team
	u.facing=PI*team
	u.look=u.facing
	u.lane = lane
	u.kind = kind
	u.pos = nearest(p)
	u.dest = u.pos
	u.last = u.pos
	u.decision = rng.randi_range(0,12)
	u.cooldown = rng.randf_range(.15,2.4)
	u.alive=amount
	var span=ceili(amount*.5)
	for i in amount:
		var m = Trooper.new()
		m.kit=Roster.outfit(team,kind,i)
		m.duty=Roster.role_of(team,kind,i)
		var columns=span if i<span else amount-span
		var lateral=float(i%span)-.5*(columns-1)
		m.slot = Vector2((int(i/span)-.5)*2.65,lateral*1.62)+Vector2(rng.randf_range(-.59,.59),rng.randf_range(-.41,.41))
		m.slot.x+=.6*absf(lateral)
		if team==1: m.slot.x *= -1
		m.at = nearest(u.pos+m.slot)
		m.prev = m.at
		m.face = 0. if team==0 else PI
		m.next_scan=tick+(u.id*7+i*3)%10
		m.recheck=tick+(u.id+i)%8
		m.gait = rng.randf_range(0,TAU)
		m.old_gait=m.gait
		m.step_cycle=m.gait
		m.previous_step=m.gait
		m.heading=m.face
		m.old_heading=m.face
		m.stamina = rng.randf_range(.87,1.15)
		m.nerve = rng.randf_range(.72,1.32)
		u.people.append(m)
	units.append(u)
	return u

func refresh_numbers():
	troops = [0,0]
	injuries = [0,0]
	for u in units:
		u.alive = 0
		u.hurt = 0
		u.evading = 0
		for m in u.people:
			if m.lost: continue
			if m.wounded>0: u.hurt+=1
			else:
				u.alive+=1
				if m.evade!=Reflex.CLEAR:u.evading+=1
		troops[u.team]+=u.alive
		injuries[u.team]+=u.hurt
		if u.relay.active:u.relay.finish(u,tick)

func route(u,p,order,force=false):
	var q = nearest(p)
	if not force and q.distance_squared_to(u.dest)<.7 and u.order==order: return
	var path = grid.get_point_path(cell(u.pos),cell(q))
	u.path.clear()
	if path.is_empty():
		u.state = "道路受阻"
		u.order = "道路受阻"
		return
	for i in range(1,path.size()): u.path.append(path[i])
	if path.size()>1: u.path.append(q)
	else: u.path = PackedVector2Array([q])
	u.dest = q
	u.order = order
	u.entrench = 0.
	u.dug = false
	u.walk = 0.
	u.retreat = 0.
	u.state = order
	behavior.reset_unit(u,tick,u.auto and order not in ["撤回","重整"])

func clear_objective(u):
	if u.mission==null:return
	u.mission=null
	u.goal=-1
	u.assigned=-1
	u.until=0
	u.contact_hold=false
	u.check_space=0
	u.decision=tick

func set_objective(group,p:Vector2) -> int:
	if not p.is_finite() or absf(p.x)>HALF.x or absf(p.y)>HALF.y:return 0
	var count=0
	for u in group:
		if u.team!=side or u.aboard or u.alive<=0 or not units.has(u):continue
		if u.kind==Roster.AID:continue
		var task=AreaOrder.new()
		task.setup(self,p)
		if u.mission and u.mission.center.is_equal_approx(task.center):
			count+=1
			continue
		if u.waiting:fleet.cancel(self,fleet.car(u.team,0))
		clear_objective(u)
		u.mission=task
		u.auto=true
		u.care=false
		u.arriving=false
		u.assigned=task.post
		u.goal=task.post
		u.contact_hold=false
		u.check_space=0
		u.dug=false
		u.entrench=.0
		if u.retreat<=0.:
			u.path.clear()
			u.dest=u.pos
			u.order="攻占 "+task.title
			u.state=u.order
		# Let ongoing care finish. No need to reissue the objective afterwards.
		if u.medwork==0:
			behavior.reset_unit(u,tick)
			contact_system.stop(u,tick)
		task.last_progress=tick
		task.plan(self,u)
		count+=1
	return count

func move(group,p):
	var columns = maxi(1,ceili(sqrt(group.size())))
	for i in group.size():
		var u = group[i]
		if u.aboard:continue
		clear_objective(u)
		if u.waiting:fleet.cancel(self,fleet.car(u.team,0))
		relief.cancel(self,u)
		contact_system.stop(u,tick)
		u.arriving=false
		u.relay.reset(u,tick,5)
		u.goal=-1
		var row = int(i/columns)
		var count = mini(columns,group.size()-row*columns)
		var offset = Vector2((row-floorf((group.size()-1.)/columns)*.5)*9.,(i%columns-(count-1)*.5)*10.5)
		var q = nearest(p+offset)
		if editing:
			u.pos = q
			u.dest = q
			u.path.clear()
			for m in u.people:
				m.at = nearest(q+m.slot)
				m.prev = m.at
		else:
			u.auto = false
			route(u,q,"前往")

func command(group,key):
	for u in group:
		if u.aboard:continue
		if u.waiting:
			if key=="auto":continue
			fleet.cancel(self,fleet.car(u.team,0))
		clear_objective(u)
		u.relay.reset(u,tick,4)
		for member in u.people:Reflex.cancel(behavior,member)
		if key in ["dig","back"]:
			relief.cancel(self,u)
			behavior.reset_unit(u,tick)
			contact_system.stop(u,tick)
		u.goal=-1
		u.assigned=-1
		u.auto = key=="auto"
		if key=="hold" and not editing:Pose.signal_stop(u,tick)
		if key=="auto": u.decision=tick
		elif key=="back":
			route(u,HOMES[u.team]+Vector2(0,clampf(u.pos.y*.5,-45,45)),"撤回")
			u.morale = maxf(u.morale,32.)
		else:
			u.dest = u.pos
			u.path.clear()
			u.retreat = 0.
			u.order = "驻守"
			u.state = "驻守"
			if key=="dig" and not u.dug:
				u.entrench = 3. if u.kind==1 else 7.
				u.state = "构筑中"
			else: u.entrench=0.

func coordinate():
	# Update quotas from the current three objectives. Keep a minimum team presence
	# and assign the closest available group when another point needs help.
	for t in 2:
		var free=[]
		var count=0
		planned[t]=[0,0,0]
		for u in units:
			if u.team!=t or u.alive<=0:continue
			if u.kind==Roster.AID:
				u.assigned=u.lane
				continue
			if u.mission:
				if u.mission.post>=0:
					count+=1
					planned[t][u.mission.post]+=1
				continue
			count+=1
			var n=u.goal if u.goal>=0 else u.lane
			if u.aboard or u.waiting or u.medwork>0 or not u.auto or u.retreat>0 or u.until>tick:
				if u.auto:planned[t][n]+=1
				else:
					for k in 3:
						if u.dest.distance_to(POSTS[k])<20:planned[t][k]+=1
				continue
			free.append(u)
		var total=0.
		for j in 3:
			var own=owner[j]==t
			var enemy=heads[1-t][j]
			var percent=control[j]*(1 if t==0 else -1)
			var need=1.+minf(.6,enemy*.009)+(.38 if percent<-.3 else 0.)
			if own:need=.60+minf(.95,enemy*.018)
			if own and enemy>heads[t][j]:need+=.37
			if enemy>0 and heads[t][j]==0:need+=.17
			demand[t][j]=need
			total+=need
		for j in 3:demand[t][j]*=count/total
		while not free.is_empty():
			var pick=0
			for j in range(1,3):
				if demand[t][j]-planned[t][j]>demand[t][pick]-planned[t][pick]:pick=j
			var first
			var best=INF
			for u in free:
				var c=u.pos.distance_to(POSTS[pick])
				if u.goal==pick:c-=21.
				if u.lane==pick:c-=7.
				if u.contact and u.goal!=pick:c+=33.
				if u.dug and u.goal!=pick:c+=20.
				if u.kind==2 and u.lane!=pick:c+=12.
				if c<best:
					best=c
					first=u
			free.erase(first)
			first.assigned=pick
			planned[t][pick]+=1
			if first.goal>=0 and first.goal!=pick:
				first.decision=tick+rng.randi_range(0,12)
				first.until=tick+155

func auto_plan(u):
	u.decision=tick+rng.randi_range(31,58)
	if u.retreat>0. or u.aboard or u.waiting:return
	var n=u.assigned if u.assigned>=0 else u.lane
	u.care=false
	if u.kind==2:
		var best=-INF
		var place
		for friend in units:
			if friend.team!=u.team or friend.hurt==0 or friend.aboard or friend==u:continue
			for m in friend.people:
				if m.wounded<=0. or m.lost or m.job!=0:continue
				var distance=u.pos.distance_to(m.at)
				if distance>40:continue
				var value=friend.hurt*2.+(3. if friend.alive==0 else 0.)-distance*.116
				if value>best:
					best=value
					place=m.at
		if place!=null:
			u.care=true
			if u.pos.distance_to(place)>10:
				route(u,place.lerp(u.pos,.17),"赶往救护")
			else:
				u.dest=u.pos
				u.path.clear()
				u.order="就地救护"
			return
	var settled=u.pos.distance_to(POSTS[n])<20
	if u.goal==n and (not u.path.is_empty() or settled):
		var inside=u.pos.distance_to(POSTS[n])<14.7
		if inside or owner[n]==u.team or not u.path.is_empty():
			if u.path.is_empty() and not u.dug and u.entrench<=0 and u.kind==1:u.entrench=3.
			if u.path.is_empty() and not u.dug:u.order="驻守"
			return
	if u.goal>=0 and u.goal!=n:shifts[u.team]+=1
	u.goal=n
	# Spread automatic goals across unoccupied map cells, preserving both team colours.
	var sign_x=-1. if u.team==0 else 1.
	var best=-INF
	var offset=Vector2.ZERO
	for i in 20:
		var col=i/7
		var row=i%7
		var local=Vector2(sign_x*(9.6+col*4.6), (row-3)*5.9+(col%2)*2.1)
		var to=POSTS[n]+local
		if not valid(to): continue
		var space=12.0
		for other in units:
			if other==u or other.alive<=0 or other.team!=u.team:continue
			space=minf(space,other.dest.distance_to(to))
		var weight=space-.29*local.length()+rng.randf_range(-.8,.8)
		if local.length()>14.6 and owner[n]!=u.team:weight-=6.
		if u.kind==1 and owner[n]==u.team:weight+=1.2*col
		if u.kind==2:weight+=col*1.35
		if weight>best:
			best=weight
			offset=local
	offset+=Vector2(rng.randf_range(-.35,.35),rng.randf_range(-.35,.35))
	route(u,POSTS[n]+offset,"争夺 "+KEYS[n])

func existing(team,kind,ready=true):
	for s in structures:
		if s.team==team and s.kind==kind and (not ready or s.timer<=0):return true
	return false

func site_error(team,p):
	if p.distance_to(HOMES[team])>42: return "请在己方营地 42 米内选址"
	if abs(p.x)>139 or abs(p.y)>103: return "位置超出地图"
	for r in blockers:
		if r.grow(4.5).has_point(p): return "此处已有建筑"
	for s in structures:
		if p.distance_to(s.pos)<9.99: return "离已有设施太近"
	if p.distance_to(HOMES[team])<6:return "此处是指挥所"
	return ""

func build(team,kind,p):
	if existing(team,kind,false):return "该设施已建或正在建设"
	if supplies[team]<COST[kind]:return "物资不足"
	var reason=site_error(team,p)
	if reason!="":return reason
	supplies[team]-=COST[kind]
	structures.append({"pos":p,"team":team,"kind":kind,"timer":8.0})
	return ""

func reserve(team):
	var places=max_people-troops[team]-injuries[team]
	for delivery in queues[team]:places-=delivery.count
	return places

func aid_count(team):
	var count=0
	for u in units:
		if u.team==team and u.kind==Roster.AID:count+=u.total()
	for delivery in queues[team]:
		if delivery.kind==Roster.AID:count+=delivery.count
	return count

func recruit(team,kind):
	var size=Roster.size_of(team,kind)
	var cost=TROOP_COST[team][kind]
	if mode==BASE:
		if not existing(team,0): return "请先建好营房"
		if reserve(team)<size:return "编制不足，需要 %d 个名额"%size
		if kind==Roster.AID and aid_count(team)+size>Roster.MEDICS:return "救护编制已满，每方最多 6 人"
		if supplies[team]<cost:return "物资不足"
		supplies[team]-=cost
		queues[team].append({"kind":kind,"count":size,"timer":6.0})
	elif editing:
		if reserve(team)<size:return "需要 %d 个空位，可先移除班组"%size
		spawn(team,kind,HOMES[team]+Vector2(0,rng.randf_range(-10,10)),serial%3)
		refresh_numbers()
	return ""

func boost(group):
	if cooldown[side]>0:return "整备尚未就绪"
	if group.is_empty():return "请先选择班组"
	for u in group:
		u.morale=100.
		u.aid=12.
	cooldown[side]=55.
	return ""

func logistics():
	for s in structures:
		if s.timer>0:
			s.timer=maxf(0.,snappedf(s.timer-STEP,.01))
			if s.timer<=0:
				sight.add(Rect2(s.pos-Vector2(3.5,2.9),Vector2(7.,5.8)))
				if s.team==side:dispatch.append([KINDS[s.kind]+" 已就绪",age])
	for team in 2:
		var gain = .78 + (.68 if existing(team,1) else 0.)
		for o in owner:
			if o==team:gain+=.46
		supplies[team]=minf(999.,supplies[team]+gain*STEP)
		if not queues[team].is_empty():
			var job=queues[team][0]
			job.timer=maxf(0.,snappedf(job.timer-STEP,.01))
			if job.timer<=0:
				queues[team].pop_front()
				var u=spawn(team,job.kind,HOMES[team]+Vector2(0,rng.randf_range(-8,8)),serial%3)
				u.auto = true
				if u.team==side:dispatch.append([TYPES[u.kind]+" 已抵达营地",age])
		if team!=side and tick%60==0:
			for i in 3:
				if not existing(team,i,false):
					build(team,i,HOMES[team]+Vector2((i-1)*13,26.))
					break
			var prioritize=fleet.armor.ready_count(team)<=2 and existing(team,1) and supplies[team]<108. and troops[team]>30
			if tick%120==0 and not prioritize:
				var recruit_kind=0 if reserve(team)>=Roster.size_of(team,0) else 1
				if aid_count(team)<=Roster.MEDICS-2 and (injuries[team]>1 or reserve(team)<8):recruit_kind=2
				recruit(team,recruit_kind)

func march(u):
	if u.alive<=0: return
	if u.waiting:
		u.last=u.pos
		return
	if u.mission:u.mission.plan(self,u)
	elif u.auto and u.medwork==0 and u.decision<=tick:auto_plan(u)
	var paused=reflex.prepare(self,u)
	u.last = u.pos
	u.retreat=maxf(0.,u.retreat-STEP)
	u.aid=maxf(0.,u.aid-STEP)
	if u.entrench>0:
		u.entrench=maxf(0.,u.entrench-STEP)
		if u.entrench<=0:
			u.dug=true
			events.append(["earth",u.pos,u.team])
	var tempo=behavior.pace(self,u)*Pose.group_speed(u)
	# A local flinch never stalls the squad. If most members have
	# actually stopped, keep the moving formation within reach.
	if u.auto and u.retreat<=0. and paused*2>u.alive:
		tempo*=maxf(.0,2.*(u.alive-paused)/maxi(1,u.alive))
	if u.gather==tick+13:Pose.signal_stop(u,tick)
	var braking=behavior.allow_space(self,u)
	u.relay.update(self,u,braking)
	if not u.path.is_empty() and u.medwork==0 and not braking:
		var speed = 3.6 * tempo * (1.22 if u.order=="撤回" else (.65 if u.aiming>0 else (.86 if u.contact else 1.)))
		u.pos = u.pos.move_toward(u.path[0],u.relay.allowance(STEP*speed))
		if u.relay.active:u.relay.remaining=maxf(.0,u.relay.remaining-u.last.distance_to(u.pos))
		if u.pos==u.path[0]:u.path.remove_at(0)
		if u.path.is_empty():
			u.arriving=false
			u.order="驻守"
	if u.pos.distance_to(u.last)>.02:
		u.facing=rotate_toward(u.facing,(u.pos-u.last).angle(),.18)
	u.state = u.order
	if u.dug:u.state="战壕驻守"
	if u.entrench>0:u.state="构筑 "+str(ceili(u.entrench))+"s"
	if u.hurt>0 and u.path.is_empty() and u.entrench<=0:u.state="救助中"
	if u.morale<27 and u.order!="撤回":u.state="士气低落"
	if u.contact and u.path.is_empty() and u.entrench<=0:u.state="交战中"
	if u.care and u.auto:u.state="前往救护" if not u.path.is_empty() else "就地救护"
	if (u.morale<=8 or (u.auto and u.hurt>=maxi(2,ceili(u.people.size()*.30)) and u.morale<42.)) and u.retreat<=0:
		u.retreat=6.
		var q = u.pos.lerp(HOMES[u.team],.25)
		var nearest_support=34.
		for friend in units:
			if friend!=u and friend.team==u.team and friend.kind==2 and friend.alive>0 and not friend.aboard:
				var d=u.pos.distance_to(friend.pos)
				if d<nearest_support:
					q=friend.pos.lerp(u.pos,.2)
					nearest_support=d
		u.goal=-1
		relief.cancel(self,u)
		route(u,q,"重整")
		u.morale=29.
		u.retreat=7.
		if u.team==side:dispatch.append(["第 %02d 班士气低落，暂时重整"%(u.id+1),age])
	if u.retreat>0:u.state="重整队伍"

var occupied={}
func steer_around_cars(person):
	for v in fleet.mobile:
		if not v.active or person.at.distance_squared_to(v.body)>25.:continue
		var tangent=Vector2.from_angle(v.angle)
		var d=person.at-v.body
		var side=Vector2(-tangent.y,tangent.x)
		var x=d.dot(tangent)
		var y=d.dot(side)
		var radius=2.37 if v.kind==5 else (2.16 if v.kind==4 else 1.98)
		if absf(x)>3.92 or absf(y)>radius:continue
		var sign_y=1. if y>=0 else -1.
		var q=person.at+side*sign_y*(radius+.05-absf(y))
		if valid(q):person.at=q

func formation_point(u,m,index) -> Vector2:
	var q = u.pos+(m.slot if u.cross_scene else m.slot.rotated(u.facing-u.team*PI))
	if u.formation==1:
		q=u.pos+Vector2((index%2-.5)*2.02,(index/2-(ceili(u.people.size()*.5)-1)*.5)*2.13).rotated(u.facing-PI*.5)
	elif u.formation==2:
		q=u.pos+Vector2(m.slot.x*1.35,m.slot.y*1.62).rotated(u.facing-u.team*PI)
	return q

func follow(u,m,index):
	m.prev=m.at
	m.old_gait=m.gait
	m.old_heading=m.heading
	m.old_brace=m.brace
	m.old_height=m.height
	m.height=move_toward(m.height,m.job_height if m.on_bed else 0.,.24)
	m.old_lift=m.lift
	m.old_kick=m.kick
	m.old_pose=Vector4(m.stride,m.crouch,m.work_pose,m.down)
	if m.lost and m.fall<=tick:return
	if m.wounded>0. or m.lost:
		m.on_route=false
		m.tracking_step=false
		m.move_style=0
		m.rise_tick=-1
		m.farewell_until=-1
		if m.on_bed:
			m.at=m.job_spot
			m.heading=rotate_toward(m.heading,m.job_face,.47)
		if m.down<=0.:
			Response.begin(self,u,m,index,m.preview_form)
			m.preview_form=-1
		m.speed=0.
		m.brace=0.
		m.down=move_toward(m.down,1.,1./m.fall_ticks)
		if m.down>.9999:m.down=1.
		if m.down>=.66 and m.old_pose.w<.66 and m.hit_tick>=0:
			events.append(["drop",m.at,u.id*Roster.BLOCK+index,tick,index%2])
		m.stride=move_toward(m.stride,0.,.48)
		m.work_pose=0.
		m.lift=move_toward(m.lift,0.,.26)
		m.kick=0.
		return
	if m.down>.0 and m.rise_tick<0:m.rise_tick=tick
	m.down=move_toward(m.down,0.,.154)
	if m.job!=0 or u.waiting or u.retreat>0 or u.entrench>0. or not u.path.is_empty() or m.hit_tick>=m.look_at_tick:
		m.farewell_until=-1
	var farewell=m.farewell_until>tick
	m.helping=m.hand>0 or farewell
	if m.down>.14:
		m.speed=0.
		return
	var evading=m.evade>=Reflex.DUCK
	var q = formation_point(u,m,index)
	if u.waiting:
		var v=fleet.car(u.team,0)
		if v.phase==Fleet.BOARD:
			q=v.body+Vector2(-3.4-(index%4)*.38,(index-(u.people.size()-1)*.5)*.46).rotated(v.angle)
	if evading:q=Reflex.destination(self,m)
	elif m.relay_role!=Relay.FREE:
		q=Relay.point(self,m)
	else:q=m.at if farewell else behavior.adjust(self,u,m,q,index)
	if u.edge>0.:
		q.x=minf(q.x,-u.edge) if u.team==0 else maxf(q.x,u.edge)
		q=behavior.clamp_street(q,u.team)
	elif u.contact_hold:
		var extra=(q-u.pos).dot(u.line_dir)-3.5
		if extra>0. and m.seat<0:q-=u.line_dir*extra
	var stressed=m.hesitate>tick or m.stagger_until>tick
	m.brace=move_toward(m.brace,1. if stressed else 0.,.38 if stressed else .24)
	if m.relay_role==Relay.FREE and not evading:q=Stride.adjust(self,u,m,q,index)
	var watching_position=m.relay_role in [Relay.SUPPORT,Relay.SETTLE] and m.aim_at.is_finite()
	var planted=not evading and m.relay_role==Relay.FREE and not m.tracking_step and m.mark!=-1 and tick<m.until and contact_system.eligible(u,m) and (u.path.is_empty() or m.at.distance_squared_to(u.pos)<82.)
	if u.mission and not u.mission.contains(m.at) and u.mission.catch_up:planted=false
	var attending=false
	var carrying=m.hand==2
	if farewell:
		attending=true
		m.face=(m.look_at_point-m.at).angle()
		m.detour.clear()
		planted=false
	elif m.hand>0:
		q=m.job_spot
		attending=not carrying and m.at.distance_squared_to(q)<.1
		if attending or carrying:m.face=m.job_face
		planted=false
		if attending or carrying:m.detour.clear()
	elif stressed or (tick<m.start_at and not u.path.is_empty()):
		q=m.at
		if not u.mission:m.detour.clear()
		planted=false
	elif evading:
		if m.evade!=Reflex.SEEK:m.face=m.heading
	elif m.tracking_step or watching_position:
		m.face=(m.aim_at-m.at).angle()
	elif planted:
		q=m.at
		m.face=(m.aim_at-m.at).angle()
		m.detour.clear()
	m.yielding=m.yielding and not relief.lanes.is_empty()
	if not m.helping and not stressed and not u.waiting and not u.dug and u.entrench<=0 and not relief.lanes.is_empty():
		var clear=relief.make_room(self,m,q)
		if m.yielding and clear!=q:
			q=clear
			behavior.release(m)
			m.recheck=tick+9
			m.detour.clear()
			Relay.clear_member(m)
			m.tracking_step=false
			m.on_route=false
			m.shift_goal=Vector2.INF
			if m.mark!=-1 or m.watching!=-1:contact_system.release(m,tick+7)
			planted=false
	else:m.yielding=false
	if not valid(q):q=nearest(q)
	var speed = (4.92 if u.order=="撤回" else 4.18)*m.stamina*(.76+.24*m.energy)
	# A brief reaction from one nearby walker, with no break in a player order.
	if m.check_until>tick and tick>=m.look_at_tick and u.auto and m.hand==0 and not u.waiting and not m.yielding and u.retreat<=0. and u.order not in ["撤回","重整"] and m.at.distance_squared_to(u.pos)<49.:
		speed*=.41+.59*smoothstep(.0,4.,tick-m.look_at_tick)
	var personal_route=not evading and u.mission!=null and not carrying and not attending and not m.helping and not m.yielding and u.retreat<=0.
	if personal_route and q!=m.at:q=u.mission.waypoint(self,m,q)
	var to_goal=m.at.distance_squared_to(q)
	m.arrival_gap=to_goal
	if to_goal>43.:speed*=1.22
	speed*=Pose.travel(u,m)
	if evading:
		if m.evade==Reflex.SEEK:
			speed*=lerpf(.48,.84,smoothstep(1.,5.,tick-m.evade_at))
		else:speed=minf(speed,1.82)
	if m.relay_role!=Relay.FREE:
		# The first step grows out of a weight shift. Reduce stride before
		# arrival instead of dropping the current gait at the endpoint.
		speed=minf(speed,sqrt(to_goal)*5.4)
		if m.relay_role==Relay.TRAVEL:
			speed*=lerpf(.37,1.,smoothstep(-.5,3.,tick-m.relay_depart))
			speed*=1.-.54*m.motion.x
			if m.motion.y>.32:speed=0.
		elif to_goal>.0:speed=minf(speed,1.95)
	if to_goal<.027 and not carrying and (evading or not m.slot.is_zero_approx()):
		q=m.at
		m.speed=0.
	else:
		var desired=minf(speed,1.8+to_goal*3.)
		if not carrying and not attending and not m.helping and not m.yielding:
			var corner=absf(angle_difference(m.heading,(q-m.at).angle()))
			if m.tracking_step:
				desired=minf(desired,Stride.speed_limit(m,index,q-m.at))
			else:desired*=1.-.52*smoothstep(.87,2.52,corner)
			if u.path.is_empty() and not u.waiting:
				desired=minf(desired,sqrt(to_goal)*6.)
		m.speed=move_toward(m.speed,desired,1.1 if desired>m.speed else 1.53)
	if not carrying and not attending:
		m.speed*=lerpf(.72,1.,smoothstep(.06,.68,m.hp))
	if carrying:m.speed=3.45
	m.retry-=STEP
	var next = m.at.move_toward(q,m.speed*STEP)
	if not personal_route and not valid(next) and m.detour.is_empty() and m.retry<=0:
		m.detour=grid.get_point_path(cell(m.at),cell(q))
		m.retry=.7
	if not personal_route and not m.detour.is_empty():
		if m.detour[-1].distance_squared_to(q)>81.:
			m.detour.clear()
			return
		next=m.at.move_toward(m.detour[0],m.speed*STEP)
		if next==m.detour[0]:m.detour.remove_at(0)
	if u.edge>0. and not carrying:
		next.x=minf(next.x,-u.edge) if u.team==0 else maxf(next.x,u.edge)
	if u.edge>0. and not carrying:next=behavior.clamp_street(next,u.team)
	if valid(next):
		m.at=next
		var dist=m.at.distance_to(m.prev)
		if dist>.01:
			if not carrying and not m.tracking_step and not watching_position:m.face=(m.at-m.prev).angle()
			m.gait+=dist*3.36
	var moving=m.at.distance_squared_to(m.prev)>.001
	m.energy=clampf(m.energy+(.009 if not moving else -.0029/m.stamina),.17,1.)
	var kneel=attending or stressed or evading or m.settled or u.dug or u.entrench>0. or (u.shock>tick and m.nerve<1.1) or (u.contact and (m.nerve<1.02 or m.cover or m.seek_after>=0))
	var working=attending or u.entrench>0.
	if working:m.work_kind=1 if attending else 2
	if not evading and not moving and not working and not planted and not m.tracking_step and not watching_position and not carrying:
		if m.watching!=-1 and m.aim_at.is_finite() and not stressed and not m.yielding:
			m.face=(m.aim_at-m.at).angle()
		elif u.contact or u.shock>tick:m.face=u.look+.11*sin(m.gait+index*5.)
		elif u.waiting:m.face=(fleet.car(u.team,0).body-m.at).angle()
		elif u.alert>tick:m.face=u.look+.21*sin(m.gait+index*4.3)
		else:m.face=Response.observe(u,m,index,tick)
	# Speed up into the turn, then brake before the desired heading.
	var remaining=angle_difference(m.heading,m.face)
	var target_rate=clampf(remaining*.72,-.456,.456)
	m.angular_rate=move_toward(m.angular_rate,target_rate,.208 if moving else .144)
	if carrying or attending:m.angular_rate=clampf(remaining,-.57,.57)
	elif m.tracking_step or watching_position or ((m.mark!=-1 or m.watching!=-1) and not moving):
		var turn=clampf(remaining*.72,-.465,.465)
		m.angular_rate=clampf(move_toward(m.angular_rate,turn,.19),minf(0.,remaining),maxf(0.,remaining))
	if absf(remaining)<.006:m.angular_rate=remaining
	m.heading=wrapf(m.heading+m.angular_rate,-PI,PI)
	m.stride=move_toward(m.stride,clampf(m.at.distance_to(m.prev)*2.22,0.,1.16),.37)
	m.crouch=move_toward(m.crouch,1. if (kneel or working) and not moving else 0.,.295)
	m.work_pose=move_toward(m.work_pose,1. if working and not moving else 0.,.26)
	if carrying:
		m.crouch=1.-m.job_height
		m.work_pose=1.
		m.work_kind=3
	elif m.work_kind==3:m.work_kind=1
	if not carrying:
		steer_around_cars(m)
		if not attending:occupied[Vector2i((m.at/.97).round())]=m.at
	m.cover = m.settled or cover_tiles.has(cell(m.at))

func recover(u):
	var med=u.aid>0. or (u.kind==2 and u.alive>0)
	if u.hurt>0:
		var car=fleet.car(u.team,1)
		for m in u.people:
			if m.wounded<=0. or m.lost:continue
			if m.on_bed:continue
			var mobile=not m.assigned_medic and car.speed<1. and m.at.distance_squared_to(car.body)<=Fleet.TREAT_RADIUS*Fleet.TREAT_RADIUS
			var aided=u.aid>0. and not m.assigned_medic
			aided=aided or m.treated
			if not m.assigned_medic and mode==BASE and existing(u.team,2) and m.at.distance_to(HOMES[u.team])<50:aided=true
			med=med or mobile or aided
			m.wounded-=STEP
			if mobile or aided or m.attended:
				m.hp+=STEP*(.34 if mobile else (.22 if aided else (.024 if u.contact else .083)))
				if m.hp>=.78:
					m.wounded=0.
					if m.down>.0:m.rise_tick=tick
					m.hp=.78
					m.detour.clear()
					rescued[u.team]+=1
					if mobile:fleet.treated[u.team]+=1
					events.append(["aid",m.at,u.team])
					continue
			if m.wounded<=0:
				m.lost=true
				m.fall=tick+8
				Reactions.event(self,u,m,true)
				fallen[u.team]+=1
	u.morale=minf(100.,u.morale+STEP*((3.5 if not u.contact else .46)+(2.4 if med else 0.)))

func apply_pressure(other,person,points,force,strain=.47,heavy_stagger=false):
	var protection=.59 if other.dug else 1.
	if person.cover:protection*=.77
	if person.lost or person.wounded>0.:return
	var loss=points*protection
	var was_fresh=person.hp>=.99
	person.hit_tick=tick
	other.shock=tick+8
	behavior.shock(self,other,person.at,.63 if force else strain)
	person.hp=maxf(.0,person.hp-loss)
	if heavy_stagger and person.hp>.0 and not person.helping and not other.waiting:
		person.stagger_until=tick+9
		person.dip_until=tick+20
		person.strain=maxf(person.strain,.73)
	if person.hp>.0 and not person.helping and not other.waiting:
		person.hesitate=maxi(person.hesitate,tick+4+int((1.-person.hp)*4))
		contact_system.release(person,maxi(person.rest,person.hesitate))
	# Use the fraction of the full squad affected. Identical proportional
	# losses should not penalize the larger squad more often per person.
	var relative=10./maxf(8.,other.people.size())
	other.morale=maxf(0.,other.morale-loss*4.5*relative/person.nerve)
	if force:events.append(["impact",person.at,true])
	if person.hp<=0:
		Reflex.cancel(behavior,person)
		Relay.clear_member(person)
		behavior.release(person)
		contact_system.release(person,tick+10)
		other.morale=maxf(0.,other.morale-6.*relative)
		var exit_chance=.07 if heavy_stagger and was_fresh else clampf(.23+loss*.18,.25,.44)
		if rng.randf()<exit_chance:
			person.lost=true
			person.fall=tick+13
			fallen[other.team]+=1
		else:
			person.wounded=16.
			person.hp=0.
		Reactions.event(self,other,person,person.lost)

func capture():
	for n in 3:
		var head=[0,0]
		for u in units:
			if u.aboard or u.alive<=0 or u.pos.distance_squared_to(POSTS[n])>pow(15.+u.extent,2):continue
			for i in range(u.front,u.people.size()):
				var m=u.people[i]
				if not m.lost and m.wounded<=0. and m.at.distance_squared_to(POSTS[n])<=225.:
					head[u.team]+=1
		for v in fleet.armor.roster:
			if v.active and v.body.distance_squared_to(POSTS[n])<225:
				head[v.team]+=Fleet.Armor.WEIGHT[v.kind]
		for t in 2:heads[t][n]=head[t]
		var gap = head[0]-head[1]
		var before = owner[n]
		if gap!=0:
			var rate = clampf(absf(gap)*.013,.028,.18)*STEP
			control[n]=clampf(control[n]+signi(gap)*rate,-1.,1.)
			if control[n]>=1:owner[n]=0
			elif control[n]<=-1:owner[n]=1
			elif before==0 and control[n]<=0 or before==1 and control[n]>=0:owner[n]=-1
		if before!=owner[n]:
			var who = "无人控制" if owner[n]<0 else ("蓝方占领" if owner[n]==0 else "红方占领")
			dispatch.append([KEYS[n]+" · "+LOCATIONS[n]+"   "+who,age])
		if owner[n]>=0:score[owner[n]]+=STEP

func step():
	if winner>=0 or editing:return
	tick+=1
	while not resting.is_empty() and resting[0].until<=tick:resting.pop_front()
	age=tick*STEP
	for i in 2:cooldown[i]=maxf(0,cooldown[i]-STEP)
	if mode==BASE:logistics()
	occupied.clear()
	if tick%56==1:coordinate()
	fleet.step(self)
	relief.step(self)
	reflex.begin(self)
	for u in units:
		if u.total()==0 or u.aboard:
			if u.relay.active:u.relay.reset(u,tick)
			continue
		march(u)
	traffic.begin(self)
	for u in units:
		if u.aboard:continue
		var riding=fleet.boarded_count(u)
		for j in u.people.size():
			var member=u.people[j]
			follow(u,member,j)
			if j>=riding:traffic.admit(self,u,member)
	traffic.solve(self)
	# Crowd corrections cannot push the two sides over a scenario boundary.
	for u in units:
		if u.edge<=0.:continue
		for m in u.people:
			m.at.x=minf(m.at.x,-u.edge) if u.team==0 else maxf(m.at.x,u.edge)
			if not m.on_bed and not m.lost and m.wounded<=0.:
				var clear=behavior.clamp_street(m.at,u.team)
				if valid(clear):m.at=clear
	for u in units:
		if u.aboard:continue
		for j in u.people.size():
			var member=u.people[j]
			if not member.lost or member.fall>tick:Pose.sample(self,u,member,j)
		if u.total()>0:recover(u)
	relief.finish(self)
	contact_system.prepare(self)
	var first_event=events.size()
	for u in units:
		if u.total()>0 and not u.aboard:
			contact_system.advance(self,u)
			behavior.finish(self,u)
	fleet.armor.step(self)
	reflex.collect(self,first_event)
	refresh_numbers()
	if tick%30==0:
		units=units.filter(func(u):return u.total()>0 or u.people.any(func(m):return m.fall>tick))
	capture()
	for u in units:
		if u.mission:u.mission.observe(self,u)
	while dispatch.size()>3 or not dispatch.is_empty() and age-dispatch[0][1]>7.:dispatch.pop_front()
	var done=[false,false]
	for i in 2:
		done[i]=troops[i]==0 and queues[i].is_empty() and fleet.armor.ready_count(i)==0
	if done[0]!=done[1]:winner=1 if done[0] else 0
	if (age>=600. or done[0] or score.max()>=LIMIT) and winner<0:
		winner = 0 if score[0]>score[1] else (1 if score[1]>score[0] else 2)

