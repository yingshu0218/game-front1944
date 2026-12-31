extends RefCounted
const Lookout=preload("res://src/lookout.gd")
const Reflex=preload("res://src/near_miss.gd")
const Suppression=preload("res://src/suppression.gd")
var reflex=Reflex.new()
const Coordination=preload("res://src/coordination.gd")
const AidFollow=preload("res://src/aid_follow.gd")
var coordination=[Coordination.new(),Coordination.new()]
const AreaOrder=preload("res://src/area_order.gd")
const Works=preload("res://src/fieldworks.gd")
const Walls=preload("res://src/low_wall.gd")
const Ragdoll=preload("res://src/ragdoll.gd")
const ShotPose=preload("res://src/shot_pose.gd")
const Injury=preload("res://src/injury.gd")
const Default=preload("res://src/default_behavior.gd")
const Spread=preload("res://src/contact_spread.gd")
var spacing=Spread.Space.new()
var walls=Walls.new()
const Relay=preload("res://src/squad_relay.gd")
const Orders=preload("res://src/field_orders.gd")
const Mind=preload("res://src/field_mind.gd")
const Tactics=preload("res://src/local_tactics.gd")
## Simulation time is independent of the display rate. Coordinates are map X/Z.
const Roster=preload("res://src/roster.gd")
const Pose=preload("res://src/posture.gd")
const Relief=preload("res://src/relief.gd")
var relief=Relief.new()
var traffic=preload("res://src/passage.gd").new()
var behavior=preload("res://src/behavior.gd").new()
const Formation=preload("res://src/formation.gd")
const Grenades=preload("res://src/grenades.gd")
var grenades=Grenades.new()
const Gear=preload("res://src/gear.gd")
const Contact=preload("res://src/contact.gd")
var contact_system=Contact.new()
var air=preload("res://src/smoke_field.gd").new()
var sight=preload("res://src/sight.gd").new()
# Each map has one objective. The four stable entries per
# side double as camera targets even if a whole squad is incapacitated.
const STEP=.1
const Opening=preload("res://src/opening_march.gd")
var opening=null
var attack_tick:=0
const Bounds=preload("res://src/field_bounds.gd")
const HALF=Bounds.HIGH
const POSTS=[Vector2.ZERO]
const Assault=preload("res://src/infantry_assault.gd")
const Ridge=preload("res://src/ridgeline.gd")
const Coast=preload("res://src/coast.gd")
const Road=preload("res://src/roadside.gd")
const Pine=preload("res://src/pine_line.gd")
enum { VILLAGE, RIDGE, COAST, PINE }
const FIELDS=[Works,Ridge,Coast,Pine]
# Faction indexes equipment, colours and the signed control meter. The
# deploying side determines the local forward axis and victory condition.
var attacker:=Roster.US
var defender:=1
var scenario:int
var site
var roadside
var HOMES
var LOCATIONS
var KEYS
const FIGHT_TIME=240.
const HOLD_TIME=20.
var heads=[[0],[0]]
var groups=[[],[]]
var initial=[0,0]
var support
var ended_by=""

const Stride=preload("res://src/stride_action.gd")
const Response=preload("res://src/reaction_motion.gd")
const Reactions=preload("res://src/companions.gd")
var resting=[]
class Trooper:
	var decision=Orders.Decision.new()
	var sense=Tactics.new()
	var mind=Mind.new()
	var lookout=Lookout.new()
	var movement=preload("res://src/individual_move.gd").new()
	var turn=preload("res://src/corner_approach.gd").new()
	var action=ShotPose.new()
	var bypass=null
	var vault=null
	var vault_next=-1
	var arc=Vector4.ZERO
	var was_arc=Vector4.ZERO
	var spread_at=-1
	var spread_until=-1
	var spread_goal=Vector2.INF
	var field_offset=Vector2.INF
	var space_after=-1
	var edge := 0
	var edge_tick := 0
	var edge_deadline := 0
	var edge_axis := Vector2.ZERO
	var edge_view := Vector2.ZERO
	var rest_tick := -10
	var rest_slot := -1
	var rest_view := .0
	var pending_view := .0
	var pending_since := -1
	var peek := .0
	var was_peek := .0
	var parapet=preload("res://src/cover_watch.gd").new()
	var barrier := 0
	var rest_until := 0
	var expose_at := 0
	# Each member has a separate recovery window. The last sightline is
	# for posture only and can never be used to resolve a shot.
	var hide_until := -1
	var sightline := Vector2.INF
	var shoulder_until := -1
	var rise := .0
	var was_rise := .0
	var shelter_pose := Vector2.ZERO
	var was_shelter := Vector2.ZERO
	# Progress, leading boot and fixed facing of each sole at a low wall.
	var wall_step := Vector4.ZERO
	var was_wall_step := Vector4.ZERO
	var cue_start := -100
	var cue_peer := -1
	var cue_role := 0
	var cue := Vector4.ZERO
	var previous_cue := Vector4.ZERO
	var rival := -1
	var rival_pos := Vector2.INF
	var friend_pos := Vector2.INF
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
	var wound_zone=Injury.TORSO
	# Separate wound care from the casualty countdown and the fleeting
	# attended/treated flags. A mobile soldier can still be bleeding.
	var bleeding=false
	var bandage=0
	var bandage_job=-1
	var bandage_tick=-1
	var bandaged_at=-1
	var wound_side=1
	# Visual samples in the frame of the person struck. Never move the
	# actor or change the shot/medical outcome to animate an impact.
	var hit_delay:=.0
	var hit_direction:=Vector2.ZERO
	var hit_weight:=1.
	var hp := 1.0
	# Immutable person identity and home address, independent of membership.
	var identity := -1
	var home := -1
	var number := -1
	var home_slot := Vector2.ZERO
	var kit := 0
	var grenades:=0
	var cast=null
	var try_cast:=0
	var threw:=-100
	var ammo := int(Gear.CAPACITY[0])
	var refill_left := 0
	var bolt := -1
	var bolt_tick := -1
	var refilling := false
	var old_change := .0
	var change := .0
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
	var entry_speed := .0
	var weapon_hold := Vector4.ZERO
	var previous_hold := Vector4.ZERO
	var carry_choice := -1
	var carry_until := -1
	var brake_side := .0
	var previous_brake_side := .0
	var stance_transfer := Vector4.ZERO
	var previous_transfer := Vector4.ZERO
	var follow := Vector4.ZERO
	var was_follow := Vector4.ZERO
	var load_pose := Vector4(0.,0.,0.,1.)
	var was_load := Vector4(0.,0.,0.,1.)
	var left_plant := Vector4(0.,0.,0.,-8192.)
	var right_plant := Vector4(0.,0.,0.,-8192.)
	var cover_for := -1
	var cover_mark := -1
	var escape=null
	var guard := .0
	var old_guard := .0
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
	var pressure=Suppression.new()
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
	var sight_pitch := 0.0
	var old_sight_pitch := 0.0
	var stride := 0.
	var crouch := 0.
	var work_pose := 0.
	var down := 0.
	var old_pose := Vector4.ZERO
	var detour := PackedVector2Array()
	var retry := 0.0
	var cover := false
	var mark := -1
	# Recently masked firing lines, per shooter. Only numeric IDs and
	# snapshots are retained, never references to other soldiers.
	var blocked_aim := {}
	var sight_ticks := 0
	# A visual focus between actions. It never pins the feet or emits events.
	var watching := -1
	var aim_at := Vector2.INF
	var next_scan := 0
	var ready := 0
	var until := 0
	var pressing:=false
	var observed_at:=-100
	var fired := -100
	var fired_at := Vector2.INF
	var fired_from := Vector3.INF
	var bore_pitch := .0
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
	var impact_momentum := 0.
	var impact_lift := 0.
	var impact_fatal := false
	# Frozen on impact. The body moves in map coordinates, so the
	# camera, medic and ground contact use the same landing position.
	var body:Ragdoll
	var fall_origin := Vector2.ZERO
	var fall_travel := Vector2.ZERO
	var fall_stride := .0
	var blackout_end := -1
	var fall_start := -1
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
	var aid_post := Vector2.INF
	var aid_call := -1
	var notice_origin := Vector2.INF
	var notice_until := -1
	var shelter_focus := Vector2.INF
	var shelter_until := -1
	var exposed_since := -1
	var seat := -1
	var approach_step := Vector2.ZERO
	var reversed_at := -100
	var blocked_slot := -1
	var retry_slot := -1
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
	var dragged := false
	var carry_pose := Vector3.ZERO
	var was_carry := Vector3.ZERO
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
	const Front=preload("res://src/cover_front.gd")
	var gap := Front.RADIUS
	var cover_radius := .0
	var body_scale := 1.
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

	func collision_radius(going_prone:bool=false)->float:
		return body_scale*(Front.LOW_RADIUS if going_prone or motion.y>=.46 else Front.RADIUS)

	func arrival_sq(fallback:float)->float:
		return Front.ARRIVAL*Front.ARRIVAL if cover_radius>.0 or (seat>=0 and aid_post.is_finite()) else fallback

	func avoiding()->bool:
		return evade>=Reflex.DUCK

class Unit:
	var platoon:=0
	var orders=Orders.new()
	var link=Coordination.Link.new()
	var mission=null
	var relay=Relay.new()
	var spread=Spread.new()
	var element=preload("res://src/covering_element.gd").new()
	var style=Default.ACTIVE
	var id := 0
	var team := 0
	var station=0
	var packing=false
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
	var check_space := 0
	var contact_hold := false
	var arriving := false
	var shift_after := 0
	var beat_after := 0
	var line_dir := Vector2.ZERO
	var aiming := 0
	var last_shot := -100
	var tasks := {}
	var aid_after := 0
	var medwork := 0
	var buddy_job := 0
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
	var last_focus := Vector2.INF
	var last_caller := -1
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
	var detachment := 0
	var walk := 0.0
	var goal := -1
	var waiting := false
	var aboard := false
	var next_ride := 0
	var assigned := -1
	var until := 0
	var care := false
	var retreat := 0.0
	var crisis_since := -1
	var retreat_after := 0
	var last := Vector2.ZERO
	func total():
		return alive+hurt

	# Rescue crews can be away from the formation anchor for the
	# entire carry. The map and follow camera use actual actor positions.
	func visible_center(alpha:float)->Vector2:
		var center=Vector2.ZERO
		var count=0
		for m in people:
			if m.lost or (alive>0 and m.wounded>0.):continue
			center+=m.visible_at(alpha)
			count+=1
		return center/count if count>0 else pos

var side:=0
var tick := 0
var age := 0.0
var units := []
var troops := [0,0]
var injuries := [0,0]
var rescued := [0,0]
var fallen := [0,0]
var score := [0.0,0.0]
var control=[0.]
var owner=[-1]
var events := []
var dispatch := []
var winner := -1
var aftermath := 0.
var rng := RandomNumberGenerator.new()
var grid := AStarGrid2D.new()
var cover_tiles := {}
var blockers := []
var serial := 0
var land

func _init(map_id:int=VILLAGE,battlefield=null):
	scenario=map_id
	site=battlefield if battlefield!=null else FIELDS[scenario]
	land=site.terrain()
	attacker=land.get("attacker",Roster.US)
	defender=1-attacker
	side=attacker
	roadside=land.get("roadside",[])
	LOCATIONS=[site.TITLE]
	KEYS=[site.TARGET]
	HOMES=[Vector2.ZERO,Vector2.ZERO]
	HOMES[attacker]=site.ATTACK[-1]
	HOMES[defender]=Vector2(80,0)
	grid.region = Bounds.GRID
	grid.cell_size = Vector2(2,2)
	grid.offset = -HALF
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	for b in land.buildings:
		var s = Vector2(b[2],b[3])
		var rect = Rect2(Vector2(b[0],b[1])-s*.5,s)
		var yaw=land.turns.get(str(blockers.size()),.0)
		blockers.append(rect)
		sight.add(rect,yaw)
		_mark(rect.grow(2.3),false,yaw)
		_mark(rect.grow(.88),true,yaw)
	for b in land.shelter:
		var s = Vector2(b[2],b[3])
		_mark(Rect2(Vector2(b[0],b[1])-s*.5,s).grow(2.0),false)
	for t in land.trees:
		cover_tiles[cell(Vector2(t[0],t[1]))] = true

	Road.index_scene(self)
	# Check building corners against the actual walls before indexing seats.
	var wall_centers=walls.index_scene(self)
	Works.index_scene(self,wall_centers)
	if land.has("index_ground"):land.index_ground.call(self)
	behavior.index_scene(self)
	walls.bind_slots(self,wall_centers)
	grenades.index_scene(self)

# Datum of a structure before trenches and shell holes are cut.
func elevation(p:Vector2)->float:
	return site.grade(p) if land.has("relief") else .0

# Ground under short local movements across a rolling field. Maps whose
# response logic already works in a fixed reference plane keep that plane.
func field_level(p:Vector2)->float:
	return site.ground(p) if land.has("rolling") else .0

func _mark(rect,solid,yaw=.0):
	var center=rect.get_center()
	var bounds=Transform2D(yaw,center)*Rect2(-rect.size*.5,rect.size)
	var a = cell(bounds.position)
	var b = cell(bounds.end)
	for i in range(a.x,b.x+1):
		for j in range(a.y,b.y+1):
			var c = Vector2i(i,j)
			if rect.has_point(center+(world(c)-center).rotated(-yaw)):
				if solid: grid.set_point_solid(c)
				else: cover_tiles[c] = true

func cell(p):
	return Vector2i(((p+HALF)*.5).round().clamp(Vector2(Bounds.GRID.position),HALF))

func world(c):
	return Vector2(c)*2-HALF

func valid(p):
	return p.x>Bounds.LOW.x and p.x<HALF.x and abs(p.y)<HALF.y and not grid.is_point_solid(cell(p))

func nearest(p):
	p = p.clamp(Bounds.LOW+Vector2(2,2),HALF-Vector2(2,2))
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

# Roster indices are stable even if the player detaches or reforms a party.
# The last deployment point on the attacking side belongs to the aid team.
func deployment_angle(team:int)->float:
	return .0 if team==attacker else PI

func squad_count(team:int)->int:
	return site.ATTACK.size()-1 if team==attacker else site.SECTORS.size()

func medics(team:int):
	return groups[team][squad_count(team)]

# Callers studying an engagement can still deploy directly on the line.
func start(seed_value:int=194407,approach_metres:float=.0,reinforced=false):
	assert(units.is_empty())
	rng.seed=seed_value
	for team in 2:
		var count=squad_count(team)
		for slot in count+1:
			var pos=site.ATTACK[slot] if team==attacker else (site.REAR if slot==count else site.SECTORS[slot])
			var u=spawn(team,Roster.AID if slot==count else Roster.INF,pos,slot)
			if slot<count:u.platoon=slot/3
			groups[team].append(u)
			initial[team]+=u.people.size()
	if reinforced:
		support=preload("res://src/battle_support.gd").new()
		support.deploy(self)
	refresh_numbers()
	owner[0]=defender
	control[0]=1. if defender==Roster.US else -1.
	if approach_metres<=.0:set_objective(groups[attacker],POSTS[0],attacker)
	for lane in squad_count(defender):Works.deploy(self,groups[defender][lane])
	if approach_metres>.0:
		opening=Opening.new()
		opening.deploy(self,approach_metres)
		set_objective(groups[attacker],POSTS[0],attacker)
		opening.assign(self)
	for team in 2:medics(team).decision=0
	contact_system.prepare(self)
	count_heads(0)
	events.clear()

func spawn(team,kind,p,lane,amount=0):
	if amount<=0:amount=Roster.size_of(team,kind)
	assert(amount>0 and amount<Roster.BLOCK and (kind!=0 or amount==Roster.size_of(team,kind)))
	var u = Unit.new()
	u.id = serial
	serial+=1
	u.team = team
	u.facing=deployment_angle(team)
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
	# Equipment belongs to the scenario roster. The command layer reads
	# the weapons soldiers actually carry, including after regrouping.
	var loadout=lane
	if team==Roster.US and kind==Roster.INF:
		loadout=2 if lane%3==land.get("attached_gun",2) else 0
	for i in amount:
		var m = Trooper.new()
		m.home=lane
		m.number=i
		m.identity=u.id*Roster.BLOCK+i
		# Use the same width variation as the rendered uniform.
		var profile=(u.id*29+i*17+11)%97
		m.body_scale=(1.14+float(profile%11-5)*.009)/1.14
		Gear.equip(m,Roster.outfit(team,kind,i,loadout))
		m.grenades=Grenades.STOCK if kind==Roster.INF else 0
		m.duty=Roster.role_of(team,kind,i,loadout)
		var columns=span if i<span else amount-span
		var lateral=float(i%span)-.5*(columns-1)
		m.slot = Vector2((int(i/span)-.5)*2.65,lateral*1.62)+Vector2(rng.randf_range(-.59,.59),rng.randf_range(-.41,.41))
		m.slot.x+=.6*absf(lateral)
		if team==defender: m.slot.x *= -1
		m.home_slot=m.slot
		m.at = nearest(u.pos+m.slot)
		m.prev = m.at
		m.face = u.facing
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
		m.decision.character(m,Roster)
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
		if u.kind==Roster.INF:u.lead=Coordination.commander(u)
		troops[u.team]+=u.alive
		injuries[u.team]+=u.hurt
		if u.relay.active:u.relay.finish(u,tick)

func route(u,p,order,force=false):
	var q = nearest(p)
	if not force and q.distance_squared_to(u.dest)<.7 and u.order==order: return
	var path = grid.get_point_path(cell(u.pos),cell(q))
	if u.mission and order.begins_with("攻占"):
		path=u.mission.corridor(self,u,q,path)
		path=u.mission.trail.follow(self,u,path,q)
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
	u.element.reset()
	u.orders.clear(u)
	if u.mission==null:return
	u.mission=null
	if not u.medwork and u.retreat<=0.:
		u.path.clear()
		u.dest=u.pos
		u.order="驻守"
	u.link=Coordination.Link.new()
	u.goal=-1
	u.assigned=-1
	u.until=0
	u.contact_hold=false
	u.check_space=0
	u.decision=tick

# A cancelled objective drops the route and handoff, not the actor's
# shelter, reflex animation or current care assignment.
func stand_by(u,issuer:int)->bool:
	if not units.has(u) or u.team!=issuer or u.kind!=Roster.INF or u.aboard or u.alive<=0:return false
	clear_objective(u)
	u.relay.reset(u,tick)
	u.auto=true
	if u.medwork==0 and u.retreat<=0.:
		u.path.clear()
		u.pos=nearest(u.visible_center(1.))
		u.last=u.pos
		u.dest=u.pos
		u.arriving=false
		u.order="自主警戒"
		u.state=u.order
		u.spread.until=-1
		for m in u.people:
			m.movement.watch_at=m.at
			m.movement.cancel()
			m.movement.screened_slot=-1
			m.movement.approach.clear()
			m.spread_until=-1
			m.field_offset=Vector2.INF
			if m.job or m.hand or m.avoiding() or m.vault:continue
			if m.seat>=0 and not m.settled:behavior.release(m)
			m.recheck=tick
			m.seek_after=tick
			m.bypass=null
			m.detour.clear()
			Stride.reset(m,tick)
	return true

func set_objective(group,p:Vector2,issuer:int=0,point_order=false,defending=false) -> int:
	if not p.is_finite() or not Bounds.inside(p):return 0
	var count=0
	var changed=[]
	for u in group:
		if u.team!=issuer or u.aboard or u.alive<=0 or not units.has(u):continue
		if u.kind==Roster.AID:continue
		var task=AreaOrder.new()
		task.setup(self,p)
		if defending:task.guard(self,p)
		elif point_order:task.set_point(self,u,p)
		if u.mission and u.mission.defending==defending and u.mission.direct==task.direct and u.mission.center.is_equal_approx(task.center):
			count+=1
			continue
		clear_objective(u)
		for m in u.people:
			m.movement.watch_at=Vector2.INF
			Grenades.cancel(m,tick)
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
			u.order="前往防区" if defending else "攻占 "+task.title
			u.state=u.order
		# Let ongoing care finish. No need to reissue the objective afterwards.
		if u.medwork==0:
			behavior.reset_unit(u,tick)
			contact_system.stop(u,tick)
		task.last_progress=tick
		changed.append(u)
		count+=1
	# Assign a shared frame only after every new order is installed.
	# Otherwise the first squad plans as though it were alone.
	if not changed.is_empty() and not point_order and not defending:
		var peers=[]
		for ally in groups[issuer]:
			if Assault.applies(self,ally) and ally.mission.center==changed[0].mission.center:peers.append(ally)
		for u in changed:
			if not peers.has(u) and Assault.applies(self,u):peers.append(u)
		var platoons=Coordination.platoons(peers)
		if platoons.size()>1:
			var origin=Vector2.ZERO
			for peer in peers:origin+=peer.pos
			var forward=(origin/peers.size()).direction_to(changed[0].mission.center)
			for peer in peers:
				if peer in changed:peer.mission.command.front_axis=forward
		for platoon in platoons:Assault.Command.arrange(self,platoon)
	for u in changed:
		u.mission.plan(self,u)
		if defending:u.mission.observe(self,u)
	return count

func march(u):
	if u.alive<=0: return
	if u.waiting:
		u.last=u.pos
		return
	if u.auto and u.kind==Roster.AID and u.decision<=tick:AidFollow.plan(self,u)
	u.element.prepare(self,u)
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
	if u.mission and u.mission.plan_state.eligible(self,u):
		# Match the marker to the real element through the turn. An anchor
		# still shooting at the previous bend must not freeze the other men.
		var lead=(u.pos-u.link.center).dot(Assault.direction(u))
		tempo*=lerpf(1.,.19,smoothstep(7.,13.,lead))
	# A manually assembled party follows the current lead. Give a lagging
	# commander time to rejoin without holding up urgent care or a retreat.
	if u.detachment and u.lead>=0 and u.alive>1 and u.retreat<=0.:
		tempo*=1.-.85*smoothstep(5.,10.,u.people[u.lead].at.distance_to(u.pos))
	# A local flinch never stalls the squad. If most members have
	# actually stopped, keep the moving formation within reach.
	if u.auto and u.retreat<=0. and paused*2>u.alive:
		tempo*=maxf(.0,2.*(u.alive-paused)/maxi(1,u.alive))
	if u.gather==tick+13:Pose.signal_stop(u,tick)
	var braking=behavior.allow_space(self,u)
	behavior.reconsider(self,u)
	if u.kind==Roster.INF:u.orders.plan(self,u)
	if Default.local_watch(self,u):
		for m in u.people:
			if not m.movement.watch_at.is_finite():m.movement.watch_at=m.at
	u.spread.begin(self,u)
	u.element.relieve(self,u)
	if tick<u.spread.until:tempo*=.19
	else:tempo*=Default.pace(self,u)
	u.relay.update(self,u,braking)
	u.orders.handoff(self,u)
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
	if Coordination.should_withdraw(self,u):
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
		u.crisis_since=-1
		u.retreat_after=tick+270
		if u.team==side:dispatch.append([Roster.title(u)+"士气低落，暂时重整",age])
	if u.retreat>0:u.state="重整队伍"

var occupied={}
func formation_point(u,m,index) -> Vector2:
	if m.field_offset.is_finite() and u.spread.deployed(self,u):
		return u.spread.lane_point(self,u,m.field_offset)
	var q = u.pos+m.slot.rotated(u.facing-deployment_angle(u.team))
	# Keep a travelling party attached to the current leader. The planned
	# path is still the destination and each actor owns their own motion.
	if u.kind==Roster.INF and (u.detachment or u.people.size()!=Roster.LINE[u.team].size()) and u.lead>=0 and index!=u.lead and not u.path.is_empty() and not u.contact and u.mission and not u.mission.catch_up:
		var commander=u.people[u.lead]
		var drift=commander.at-u.pos-commander.slot.rotated(u.facing-deployment_angle(u.team))
		var influence=.65 if u.detachment else smoothstep(4.5,9.,drift.length())*.46
		q+=drift.limit_length(2.4)*influence
	if u.formation==1:
		q=u.pos+Vector2((index%2-.5)*2.02,(index/2-(ceili(u.people.size()*.5)-1)*.5)*2.13).rotated(u.facing-PI*.5)
	elif u.formation==2:
		q=u.pos+Vector2(m.slot.x*1.35,m.slot.y*1.62).rotated(u.facing-deployment_angle(u.team))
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
	m.was_arc=m.arc
	m.arc=Vector4.ZERO
	if m.vault:
		walls.advance(self,m)
		return
	if m.lost and m.fall<=tick:return
	if m.wounded>0. or m.lost:
		m.bypass=null
		m.was_peek=m.peek
		m.peek=move_toward(m.peek,.0,.32)
		m.on_route=false
		m.tracking_step=false
		m.move_style=0
		m.rise_tick=-1
		m.farewell_until=-1
		if m.body!=null and m.body.sleeping:
			if m.on_bed or m.dragged:
				if m.body.pickup_tick<0:m.body.pickup_tick=tick
			if m.body.pickup_tick>=0 and tick>=m.body.pickup_tick+3:m.body=null
		if m.on_bed or m.dragged:
			m.at=m.job_spot
			m.heading=rotate_toward(m.heading,m.job_face,.47)
		if m.fall_start<0 and m.down<=0.:
			Response.begin(self,u,m,index)
			Response.resolve_support(m)
		m.speed=0.
		m.brace=0.
		if tick>m.fall_start:
			advance_fall(m,STEP)
		publish_contact(m,m.old_pose.w,tick)
		m.stride=move_toward(m.stride,0.,.48)
		m.work_pose=0.
		m.lift=move_toward(m.lift,0.,.26)
		m.kick=0.
		return
	if u.station and not u.packing:
		m.kick=move_toward(m.kick,.0,.66)
		return
	m.fall_start=-1
	m.blackout_end=-1
	m.fall_travel=Vector2.ZERO
	if m.down>.0 and m.rise_tick<0:m.rise_tick=tick
	m.down=move_toward(m.down,0.,.154)
	if m.down==.0:m.body=null
	if m.job!=0 or u.waiting or u.retreat>0 or u.entrench>0. or not u.path.is_empty() or m.hit_tick>=m.look_at_tick:
		m.farewell_until=-1
	var farewell=m.farewell_until>tick
	m.helping=m.hand>0 or farewell
	if m.down>.14:
		m.speed=0.
		return
	var evading=m.evade>=Reflex.DUCK
	var hold_step=m.decision.hold_step(self,u,m)
	if u.mission and u.mission.support.posting(self,u,m):hold_step=true
	var spreading=u.spread.moving(self,u,m)
	if tick<m.mind.exchange.settle_until:hold_step=true
	if m.mind.exchange.taking_over>=0 and m.mind.exchange.shielding(self,u,m):hold_step=true
	var q = formation_point(u,m,index)
	# A handover also releases the previous formation destinations. Keep
	# local reactions and normal cover selection, without dragging the
	# supporting actors forward to catch a virtual marker.
	if u.link.hold and u.mission and not u.mission.catch_up:
		var ahead=Default.attacking(u) and (m.at-u.pos).dot(u.pos.direction_to(u.mission.center))>.0
		if u.pos.distance_squared_to(m.at)<(behavior.KEEP_COVER**2 if ahead else 144.):
			q=m.at
			if m.seat<0:m.detour.clear()
	if Default.local_watch(self,u):
		q=m.at
	elif u.path.is_empty() and Default.engaged(self,u) and (not u.mission or u.mission.contains(m.at) or (u.mission.entered and not u.mission.defending and not u.mission.direct and u.pos.distance_squared_to(m.at)<144.)):
		# Keep the clear patch chosen during the scatter. Do not immediately
		# undo that spacing by returning to the old marching formation.
		q=m.at
	if evading:q=Reflex.destination(self,m)
	elif m.turn.post>=0:
		q=behavior.spots[m.seat]
		m.tracking_step=false
		m.on_route=false
	elif spreading:
		m.tracking_step=false
		m.on_route=false
		q=m.at if tick<m.spread_at else m.spread_goal
		if tick>=m.spread_at and u.element.returning==m.identity:q=u.element.route.waypoint(self,u,m)
	elif m.relay_role!=Relay.FREE:
		q=Relay.point(self,m)
	elif hold_step or u.element.posted(self,u,m):
		q=m.at
		m.on_route=false
		m.tracking_step=false
	else:q=m.at if farewell else behavior.adjust(self,u,m,q,index)
	if u.contact_hold and not m.escape and not evading:
		# A halt limits new forward steps. Never drag a man already
		# beyond that line backwards when he drops or loses a reservation.
		var depth=maxf(3.5,(m.at-u.pos).dot(u.line_dir)) if Default.attacking(u) else 3.5
		var extra=(q-u.pos).dot(u.line_dir)-depth
		if extra>0. and m.seat<0:q-=u.line_dir*extra
	var stressed=m.hesitate>tick or m.stagger_until>tick
	m.brace=move_toward(m.brace,1. if stressed else 0.,.38 if stressed else .24)
	if not hold_step and not spreading and m.relay_role==Relay.FREE and not evading and m.turn.post<0:q=Stride.adjust(self,u,m,q,index)
	q=behavior.corner.pose(self,u,m,index,q)
	behavior.corner.low_pose(self,u,m,index)
	if m.parapet.gathering(self,m):
		q=m.at
	var watching_position=m.relay_role in [Relay.SUPPORT,Relay.SETTLE] and m.aim_at.is_finite()
	# Stay on a supported sight line for the cast. Movement orders,
	# relays, danger, and the corner's own withdrawal still take priority.
	if m.cover_for>=0 and m.relay_role==Relay.FREE and not spreading and m.aim_at.is_finite() and contact_system.eligible(u,m) and not Default.seeking(m) and (not u.mission or not u.mission.catch_up):
		var caster=contact_system.actors.get(m.cover_for)
		if caster and caster.cast and m.hide_until<=tick:
			q=m.at
			m.tracking_step=false
			m.detour.clear()
			watching_position=true
	var planted=not evading and m.relay_role==Relay.FREE and not m.tracking_step and m.mark!=-1 and tick<m.until and contact_system.eligible(u,m) and u.element.firing_position(self,u,m)
	# Looking for the next target during recovery may turn the upper
	# body but cannot delay a planned bound before the weapon is ready.
	if m.sequence_left==Gear.TRAIN[m.kit] and tick<m.rest:planted=false
	if u.mission and not u.mission.contains(m.at) and u.mission.catch_up:planted=false
	if spreading or Default.seeking(m) or (m.edge!=0 and m.edge!=behavior.Corner.LOOK):planted=false
	var attending=false
	var carrying=m.hand in [2,3]
	if farewell:
		attending=true
		m.face=(m.look_at_point-m.at).angle()
		m.detour.clear()
		planted=false
	elif m.hand>0 or (m.job>0 and m.assigned_medic and m.bleeding):
		q=m.job_spot
		attending=not carrying and m.at.distance_squared_to(q)<.1
		if attending or carrying:m.face=m.job_face
		planted=false
		if attending or carrying:m.detour.clear()
	elif stressed or (tick<m.start_at and not u.path.is_empty() and not evading and not spreading and not Default.seeking(m)):
		q=m.at
		if not u.mission:m.detour.clear()
		planted=false
	elif evading:
		if m.evade!=Reflex.SEEK:m.face=m.heading
	elif m.cast!=null and not spreading and m.relay_role not in [Relay.WAIT,Relay.TRAVEL]:
		q=m.at
		m.face=m.at.angle_to_point(m.cast.aim)
		m.detour.clear()
	elif m.tracking_step or watching_position:
		m.face=(m.aim_at-m.at).angle()
	elif planted:
		q=m.at
		m.face=(m.aim_at-m.at).angle()
		m.detour.clear()
	m.yielding=m.yielding and not relief.lanes.is_empty()
	if not m.escape and not m.helping and not stressed and not u.waiting and not u.dug and u.entrench<=0 and not relief.lanes.is_empty():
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
	# Once the feet have settled keep a small tolerance around the slot.
	# Never lock a sidestep, a withdrawal, an evasive move or a new order.
	if u.auto and m.settled and m.seat>=0 and not m.edge and not evading and not m.job and not m.yielding and not spreading and m.relay_role!=Relay.TRAVEL:
		if q==behavior.spots[m.seat] and m.at.distance_squared_to(q)<m.arrival_sq(.0625):
			q=m.at
			m.detour.clear()
	if not valid(q):q=nearest(q)
	var speed = (4.92 if u.order=="撤回" else 4.18)*m.stamina*(.76+.24*m.energy)
	# A brief reaction from one nearby walker, with no break in a player order.
	if m.check_until>tick and tick>=m.look_at_tick and u.auto and m.hand==0 and not u.waiting and not m.yielding and u.retreat<=0. and u.order not in ["撤回","重整"] and m.at.distance_squared_to(u.pos)<49.:
		speed*=.41+.59*smoothstep(.0,4.,tick-m.look_at_tick)
	# A formation correction is not permission to start another bound.
	# Guards keep a firing stance while the existing runners finish.
	if u.element.active and not m.job and not m.hand and not evading and not m.edge and not m.bypass and m.turn.post<0 and not m.tracking_step and m.seat<0 and not m.cast and not stressed and not attending and m.at.distance_squared_to(q)>1.:
		if not spreading:
			q=u.spread.follow_step(self,u,m,q)
			spreading=m.spread_until>tick
		if m.seat<0 and (q==m.at or not u.element.depart(self,u,m,false)):
			q=m.at
			m.on_route=false
			m.detour.clear()
	var personal_route=not evading and u.mission!=null and not carrying and not attending and not m.helping and not m.yielding and u.retreat<=0.
	if personal_route and q!=m.at:
		var goal=q
		if walls.try_cross(self,u,m,q):
			walls.advance(self,m)
			return
		q=m.bypass.point() if m.bypass else u.mission.waypoint(self,m,q)
		if not m.bypass and m.turn.post<0 and not planted and not stressed and not m.tracking_step:
			q=m.turn.intercept(self,u,m,q,goal)
	elif m.bypass:
		m.bypass=null
	var to_goal=m.at.distance_squared_to(q)
	m.arrival_gap=to_goal
	if to_goal>43.:speed*=1.22
	var rushing=spreading or (m.relay_role==Relay.TRAVEL and tick>=m.relay_depart)
	speed=m.movement.pace(self,u,m,q,rushing,speed)
	speed*=Pose.travel(u,m)
	if land.has("relief") and m.at.x>site.FOOT-.5 and m.at.x<site.CREST+.5:
		var rise=site.grade(m.at.move_toward(q,1.))-site.grade(m.at)
		speed*=clampf(1.-absf(rise)*(.98 if rise>.0 else .45),.59,1.)
	if m.movement.gait!=m.movement.RUSH and (spreading or (Default.seeking(m) and Default.engaged(self,u))):speed*=1.22
	if m.parapet.sliding:
		speed=minf(speed,lerpf(.79,1.80,smoothstep(.0,.42,sqrt(to_goal))))
	if m.turn.post>=0 and not m.settled:speed=minf(speed,1.65+sqrt(to_goal)*.86)
	if m.edge!=0:speed=minf(speed,2.34 if m.edge==behavior.Corner.OUT else 2.87)
	if evading:
		if m.escape:
			speed*=1.3 if tick>=m.escape.go else .0
		elif m.evade==Reflex.SEEK:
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
		elif to_goal>.0 and not Default.seeking(m):speed=minf(speed,1.95)
	# A normal stride can finish 16 cm short. The shoulder only clears
	# the facade with a much smaller error on the last sidestep.
	var stop_sq=.0025 if m.edge==behavior.Corner.OUT else m.arrival_sq(.027)
	# At a tight bend stopping even a handspan short may keep the second
	# leg blocked. Finish this stride before resuming normal tolerance.
	if spreading and u.element.returning==m.identity and u.element.route.turning(m) and q==u.element.route.bend:
		stop_sq=.0
	if to_goal<stop_sq and not carrying and (evading or not m.slot.is_zero_approx()):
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
	if m.hand==3:next=m.at.move_toward(q,.235)
	if not personal_route and not m.escape and not valid(next) and m.detour.is_empty() and m.retry<=0:
		m.detour=grid.get_point_path(cell(m.at),cell(q))
		m.retry=.7
	if not personal_route and not m.detour.is_empty():
		if m.detour[-1].distance_squared_to(q)>81.:
			m.detour.clear()
			return
		next=m.at.move_toward(m.detour[0],m.speed*STEP)
		if next==m.detour[0]:m.detour.remove_at(0)
	next=Coordination.limit_step(self,u,m,next)
	if valid(next):
		m.at=next
		var dist=m.at.distance_to(m.prev)
		if dist>.01:
			if not carrying and not m.tracking_step and not watching_position:
				if m.rival_pos.is_finite() and (m.at-m.prev).dot(m.rival_pos-m.prev)<-.01 and m.at.distance_squared_to(m.rival_pos)<256.:
					m.face=(m.rival_pos-m.at).angle()
				else:m.face=(m.at-m.prev).angle()
			m.gait+=dist*3.36
	if m.edge!=0 and not m.aim_at.is_finite() and not m.avoiding():
		m.face=m.edge_view.angle()
	elif m.turn.post>=0 and to_goal<1.45 and not m.avoiding():
		m.face=(-behavior.normals[m.seat]).angle()
	var moving=m.at.distance_squared_to(m.prev)>.001
	m.energy=clampf(m.energy+(.009 if not moving else -.0029/m.stamina),.17,1.)
	var kneel=attending or stressed or evading or m.settled or u.dug or u.entrench>0. or (u.shock>tick and m.nerve<1.1) or (m.mind.aware(m,tick) and (m.nerve<1.02 or m.cover or m.seek_after>=0))
	var working=attending or u.entrench>0.
	if working:m.work_kind=1 if attending else 2
	if m.cast==null and not evading and not moving and not working and not planted and not m.tracking_step and not watching_position and not carrying:
		if tick<m.shoulder_until and not m.aim_at.is_finite() and not stressed:
			m.face=m.at.angle_to_point(m.sightline)
		elif m.edge!=0 and not m.aim_at.is_finite():m.face=m.edge_view.angle()
		elif m.watching!=-1 and m.aim_at.is_finite() and not stressed and not m.yielding:
			m.face=(m.aim_at-m.at).angle()
		elif m.settled and m.seat>=0:
			m.face=m.at.angle_to_point(m.aim_at) if m.aim_at.is_finite() else behavior.Corner.rest_direction(self,u,m)
		elif m.mind.bearing(m,tick).is_finite():
			m.face=m.at.angle_to_point(m.mind.bearing(m,tick))
		elif m.decision.action==Orders.Action.OBSERVE and m.decision.squad==u.id:
			m.face=u.facing+m.decision.sector
		else:m.face=Response.observe(u,m,index,tick)
	if m.parapet.sliding and m.seat>=0:m.face=m.parapet.front
	m.parapet.scan_yaw=.0
	# Search from a stable post. A sweep must not turn a runner, break a
	# burst or interrupt the last few frames of a shouldered follow-through.
	if not moving and not working and not evading and not carrying and not planted and not m.tracking_step and not m.parapet.sliding and not m.aim_at.is_finite() and tick>=m.shoulder_until:
		var check_sector=m.sense.sweep(self,u,m)
		if is_finite(check_sector):
			if m.settled and m.barrier:
				# Small searches turn the head above a fixed knee, not
				# the feet and the rifle with every change of direction.
				m.parapet.scan_yaw=clampf(angle_difference(m.face,check_sector),-.53,.53)
			else:m.face=check_sector
	# A correction to the feet does not redirect the gun or the gaze to
	# the path tangent. Leave the route, step and firing checks untouched.
	var following=m.lift>.67 and m.action.keep_line(self,u,m)
	if following:
		var bearing=m.at.angle_to_point(m.aim_at if m.aim_at.is_finite() else m.sightline)
		m.face=bearing if m.aim_at.is_finite() or absf(angle_difference(m.heading,bearing))<.55 else m.heading
	elif m.lift>.77 and not m.aim_at.is_finite() and not m.refill_left and not m.action.interrupted(self,u,m):
		# Unseat the stock before turning toward a new route. A brief
		# loss and reacquisition cannot create a one-tick sideways pivot.
		m.face=m.heading
		m.angular_rate=.0
	# Speed up into the turn, then brake before the desired heading.
	var remaining=angle_difference(m.heading,m.face)
	var target_rate=clampf(remaining*.72,-.456,.456)
	m.angular_rate=move_toward(m.angular_rate,target_rate,.208 if moving else .144)
	if carrying or attending:m.angular_rate=clampf(remaining,-.57,.57)
	elif following or m.tracking_step or watching_position or ((m.mark!=-1 or m.watching!=-1 or m.settled or tick<m.shoulder_until) and not moving):
		var sighted=following or (not moving and m.lift>.75 and (m.settled or m.motion.y>.75))
		var limit=.186 if sighted else .465
		if m.rest_tick==tick:limit=.115
		var turn=clampf(remaining*(.41 if sighted else .72),-limit,limit)
		m.angular_rate=clampf(move_toward(m.angular_rate,turn,.088 if sighted else .19),maxf(-limit,minf(0.,remaining)),minf(limit,maxf(0.,remaining)))
	if absf(remaining)<.006:m.angular_rate=remaining
	m.heading=wrapf(m.heading+m.angular_rate,-PI,PI)
	m.stride=move_toward(m.stride,clampf(m.at.distance_to(m.prev)*2.22,0.,1.16),.37)
	m.crouch=move_toward(m.crouch,1. if (kneel or working) and not moving else 0.,.295)
	m.work_pose=move_toward(m.work_pose,1. if working and not moving else 0.,.26)
	if m.hand==3:
		m.crouch=1.-.85*m.job_height
		m.work_pose=1.
	elif carrying:
		m.crouch=1.-m.job_height
		m.work_pose=1.
		m.work_kind=3
	elif m.work_kind==3:m.work_kind=1
	if not carrying:
		if not attending:occupied[Vector2i((m.at/.97).round())]=m.at
	m.cover = (m.settled or cover_tiles.has(cell(m.at))) and m.edge in [behavior.Corner.FREE,behavior.Corner.TUCKED] and (not m.barrier or m.rise<.53)
	if m.cover and u.auto and u.kind==Roster.INF:
		var focus=behavior.cover_focus(self,u,m)
		m.cover=m.settled and (not focus.is_finite() or behavior.faces(m,focus))

func recover(u):
	var med=u.aid>0. or (u.kind==2 and u.alive>0)
	if u.hurt>0:
		for m in u.people:
			if m.wounded<=0. or m.lost:continue
			if m.on_bed or m.dragged:continue
			var aided=m.treated or (u.aid>0. and not m.assigned_medic)
			med=med or aided
			m.wounded-=STEP
			if aided or m.attended:
				m.hp+=STEP*(.22 if aided else (.024 if u.contact else .083))
				if m.hp>=.78:
					if m.treated and m.bleeding:
						m.hp=.77
						m.wounded=maxf(m.wounded,STEP)
						continue
					m.wounded=0.
					if m.down>.0:m.rise_tick=tick
					m.hp=.78
					m.detour.clear()
					rescued[u.team]+=1
					events.append(["aid",m.at,u.team])
					continue
			if m.wounded<=0:
				Injury.expire(m)
				m.lost=true
				m.fall=tick+8
				Reactions.event(self,u,m,true)
				fallen[u.team]+=1
	u.morale=minf(100.,u.morale+STEP*((3.5 if not u.contact else .46)+(2.4 if med else 0.)))

func apply_pressure(other,person,points,force,strain=.47,heavy_stagger=false,close_factor=.0,blast=false,flight=null):
	var protection=.59 if other.dug else 1.
	if blast:protection=1. # The actual blast path already accounts for cover.
	elif person.cover and (person.notice_until<=tick or behavior.faces(person,person.notice_origin)):protection*=.77
	if person.lost or person.wounded>0.:return
	var loss=points*protection
	var was_fresh=person.hp>=.99
	Grenades.cancel(person,tick)
	person.cover_for=-1
	person.cover_mark=-1
	person.hit_tick=tick
	person.hit_delay=maxf(.0,flight.duration-flight.lead)/STEP if flight!=null else .0
	person.hit_weight=clampf(.28+.79*loss,.28,1.)
	if loss>.0:Injury.open_wound(person)
	person.hit_direction=Vector2.ZERO
	if person.notice_origin.is_finite() and person.notice_until>=tick:
		person.hit_direction=person.notice_origin.direction_to(person.at).rotated(-person.heading)
	other.shock=tick+8
	behavior.shock(self,other,person.at,.63 if force else strain)
	person.hp=maxf(.0,person.hp-loss)
	if person.hp<=.0:person.pressure.clear()
	else:
		# Blast impact already contains the attenuation of the actual wall.
		var impulse=90.*close_factor if blast else 28.+20.*loss
		person.pressure.add(tick,impulse/person.nerve)
	if heavy_stagger and person.hp>.0 and not person.helping and not other.waiting:
		person.stagger_until=tick+9
		person.dip_until=tick+20
		person.strain=maxf(person.strain,.73)
	if person.hp>.0 and not person.helping and not other.waiting:
		person.hesitate=maxi(person.hesitate,tick+4+int((1.-person.hp)*4))
		# Preserve a shot already emitted earlier in this same step. The
		# hit gate breaks acquisition on the next step before any new shot.
		if person.fired!=tick:contact_system.release(person,maxi(person.rest,person.hesitate))
	# Use the fraction of the full squad affected. Identical proportional
	# losses should not penalize the larger squad more often per person.
	var relative=10./maxf(8.,other.people.size())
	other.morale=maxf(0.,other.morale-loss*4.5*relative/person.nerve)
	if force:events.append(["impact",person.at,true])
	if person.hp<=0:
		# Preserve the contact pose before releasing the cover slot, target
		# or vault. A grenade can arrive before follow(), a bullet after it.
		person.movement.witness(self,other,person,person.at)
		var physical=flight!=null and flight.surface==Contact.Landing.ACTOR and not blast and not person.on_bed
		person.body=null
		var pose=person.action.pose(person,1.)
		Response.begin(self,other,person,other.people.find(person))
		if physical:
			# Capture pose, angle, stride and vault height before releasing the post.
			person.body=Ragdoll.new()
			person.body.start(self,person,pose,Response.strike_offset(person))
		walls.cancel(person)
		if physical:person.at=person.body.origin
		Reflex.cancel(behavior,person)
		Relay.clear_member(person)
		behavior.release(person)
		contact_system.release(person,tick+10)
		other.morale=maxf(0.,other.morale-6.*relative)
		var exit_chance=.07 if heavy_stagger and was_fresh else clampf(.23+loss*.18,.25,.44)
		exit_chance=lerpf(exit_chance,.52,close_factor)
		if rng.randf()<exit_chance:
			Injury.expire(person)
			person.lost=true
			person.impact_fatal=true
			fallen[other.team]+=1
		else:
			person.wounded=16.
			person.hp=0.
		Response.resolve_support(person)
		if flight!=null and person.fall_travel!=Vector2.ZERO:
			flight.visual_offset=Response.strike_offset(person)
		if person.lost:
			var duration=ceili((Ragdoll.DT*Ragdoll.LIMIT+person.body.flight)/STEP) if physical else person.fall_ticks
			person.fall=tick+duration+2
		Reactions.event(self,other,person,person.lost)

func advance_fall(m,seconds:float):
	if m.body==null:
		m.down=move_toward(m.down,1.,seconds/(STEP*m.fall_ticks))
		if m.down>.9999:m.down=1.
		Response.carry(m)
		return
	var body:Ragdoll=m.body
	if body.sleeping:
		if body.samples.size()>1:body.samples=[body.x]
		return
	body.advance(m,seconds)
	m.down=minf(.95,body.elapsed/(STEP*m.fall_ticks))
	if body.sleeping:
		m.down=1.
		if m.lost:m.fall=tick+2
		if m.blackout_end>=0:m.blackout_end+=tick-m.fall_start-m.fall_ticks

func publish_contact(m,previous:float,stamp:float):
	if m.body!=null:
		if not m.body.landing_pending:return
		m.body.landing_pending=false
		var touch:Vector3=m.body.landing_point
		var where=Vector2(touch.x,touch.z)
		events.append(["drop",where,m.identity,stamp,m.number%2,Response.ground_contact(m,where)])
		return
	if m.hit_tick<0 or not Response.touched_ground(m,previous):return
	var ground=Response.ground_pose(m,m.down)
	var landing=m.at+Vector2(ground.x,ground.y).rotated(m.heading)*1.14
	events.append(["drop",landing,m.identity,stamp,m.number%2,Response.ground_contact(m,landing)])

# The final shot can decide the match. Finish only the animation under the
# results panel, without another AI step, medical action or scoring tick.
func finish_falls(seconds:float)->bool:
	if winner<0:return false
	var changed=false
	for u in units:
		for m in u.people:
			if m.fall_start<0 or m.down>=1. or not (m.lost or m.wounded>0.):continue
			var previous=m.down
			m.prev=m.at
			advance_fall(m,seconds)
			m.step_cycle+=Response.last_step(m,previous)
			m.old_travel=Vector4.ZERO
			m.travel_sample=Vector4.ZERO
			publish_contact(m,previous,tick+aftermath+seconds/STEP)
			changed=true
	if changed:aftermath+=seconds/STEP
	return changed

func count_heads(n:int):
	for team in 2:heads[team][n]=0
	for u in units:
		if u.station or u.kind==Roster.AID or u.alive<=0 or u.pos.distance_squared_to(POSTS[n])>pow(AreaOrder.POST_RADIUS+u.extent,2):continue
		for i in range(u.front,u.people.size()):
			var m=u.people[i]
			if not m.lost and m.wounded<=0. and m.at.distance_squared_to(POSTS[n])<=AreaOrder.POST_RADIUS*AreaOrder.POST_RADIUS:
				heads[u.team][n]+=1

func capture():
	for n in POSTS.size():
		count_heads(n)
		var head=[heads[0][n],heads[1][n]]
		var gap = head[0]-head[1]
		var before = owner[n]
		if gap!=0:
			var rate = clampf(absf(gap)*.013,.028,.18)*STEP
			if head.min()==0:rate=minf(.32,.15+.014*absf(gap))*STEP
			control[n]=clampf(control[n]+signi(gap)*rate,-1.,1.)
			if control[n]>=1:owner[n]=0
			elif control[n]<=-1:owner[n]=1
			elif before==0 and control[n]<=0 or before==1 and control[n]>=0:owner[n]=-1
		if before!=owner[n]:
			var who = "无人控制" if owner[n]<0 else ("美军占领" if owner[n]==0 else "德军占领")
			dispatch.append([KEYS[n]+" · "+LOCATIONS[n]+"   "+who,age])
		# Attackers must actually occupy the objective. Contested time
		# pauses the hold, losing the flag resets it.
		if owner[n]!=attacker or head[attacker]==0:score[attacker]=.0
		elif head[attacker]>head[defender]:score[attacker]+=STEP
		if owner[n]==defender and not opening:score[defender]+=STEP

func step():
	if winner>=0:return
	tick+=1
	occupied.clear()
	age=.0 if opening else (tick-attack_tick)*STEP
	for u in units:
		for m in u.people:m.pressure.recover(self,u,m)
	grenades.advance(self)
	if support:support.advance(self)
	else:air.advance(self,air.wind)
	relief.step(self)
	reflex.begin(self)
	# Resolve new paths before allocating movement, including a squad
	# returning from regrouping on exactly this tick.
	for u in units:
		if not u.mission or u.alive<=0:continue
		if not u.link.hold or u.mission.needs_route:u.mission.plan(self,u)
	if not groups[0].is_empty() or not groups[1].is_empty():
		Coordination.survey(self)
		for side_id in 2:coordination[side_id].decide(self,side_id)
	Tactics.plan(self)
	spacing.prepare(self)
	for u in units:
		if u.total()==0 or u.aboard:
			if u.relay.active:u.relay.reset(u,tick)
			continue
		if not u.station:march(u)
	if support:support.carry(self)
	move_people()
	relief.finish(self)
	contact_system.prepare(self)
	# Orders, movement, perception and cover are live from deployment.
	# Crossing a defended field of fire only releases weapons and the clock.
	if opening and opening.detected(self,true):
		attack_tick=tick
		opening=null
	var first_event=events.size()
	for u in units:
		if not u.station and u.total()>0 and not u.aboard:
			if not opening:contact_system.advance(self,u)
			behavior.finish(self,u)
	if support and not opening:support.step(self)
	for u in units:
		if u.kind!=Roster.INF or u.aboard:continue
		for j in u.people.size():
			var m=u.people[j]
			if not m.lost or m.fall>tick:
				m.old_change=m.change
				m.change=move_toward(m.change,1. if m.refilling and Gear.can_refill(m,tick) else .0,.28)
				m.action.sample(self,u,m,j)
				m.parapet.sample(self,u,m)
				m.lookout.step(self,u,m)
			if land.has("relief"):
				m.old_sight_pitch=m.sight_pitch
				var target=m.aim_at
				if not target.is_finite() and tick-m.fired<8:target=m.fired_at
				var pitch=.0
				if target.is_finite():
					var height=site.ground(target)-site.ground(m.at)
					pitch=clampf(atan2(height,maxf(1.,m.at.distance_to(target))),-.32,.32)
				# Follow the shooter's own sightline through the whole burst.
				m.sight_pitch=move_toward(m.sight_pitch,pitch,.062)
	# The shot already carries the pose used to launch its projectile.
	# Sampling a new stance above must not rewrite that instant.
	reflex.collect(self,first_event)
	refresh_numbers()
	capture()
	for u in units:
		if u.mission:u.mission.observe(self,u)
	while dispatch.size()>3 or not dispatch.is_empty() and age-dispatch[0][1]>7.:dispatch.pop_front()
	finish_if_ready()

func move_people():
	traffic.begin(self)
	for u in units:
		if u.aboard:continue
		for j in u.people.size():
			var member=u.people[j]
			member.decision.assess(self,u,member)
			follow(u,member,j)
			traffic.admit(self,u,member)
	traffic.solve(self)
	for m in traffic.people:
		walls.constrain(self,m)
		if m.edge:behavior.corner.limit_lean(self,m)
	for u in units:
		if u.aboard:continue
		for j in u.people.size():
			var member=u.people[j]
			if not member.lost or member.fall>tick:
				Pose.sample(self,u,member,j)
		if u.total()>0:recover(u)

func finish_if_ready():
	var remaining=[0,0]
	for u in units:
		if u.kind==Roster.INF:remaining[u.team]+=u.total()
	# Wounded infantry can recover. Even an empty position must be held.
	var name="美军" if attacker==Roster.US else "德军"
	if remaining[attacker]==0:
		winner=2 if remaining[defender]==0 else defender
		ended_by="步兵退出战斗"
	elif score[attacker]+.0001>=HOLD_TIME:
		winner=attacker
		ended_by=name+"占领"+site.TARGET
	elif age>=FIGHT_TIME:
		winner=defender
		ended_by=name+"未能按时占领"+site.TARGET
