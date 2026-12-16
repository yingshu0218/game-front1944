extends RefCounted
## The player's objective belongs to a squad, not to the strategic allocator.
## Only map coordinates and IDs are retained. There are no actor references.
const POST_RADIUS=15.
const LOCAL_RADIUS=12.
const LOCAL_STEPS=30
var post=-1
var center=Vector2.ZERO
var radius=LOCAL_RADIUS
var title=""
var stage="接近目标"
var progress=.0
var present=0
var opposed=false
var secured=false
var entered=false
var local_steps=0
var next_check=0
var last_distance=INF
var last_progress=0
var retry=0
var pauses=0
var pause_until=0
var resume_until=0
var reroutes=0
var previous_slot=Vector2.INF
var last_notice=-100
var catch_up=false

static func at_post(s,p:Vector2) -> int:
	for i in s.POSTS.size():
		if p.distance_squared_to(s.POSTS[i])<=POST_RADIUS*POST_RADIUS:return i
	return -1

func setup(s,p:Vector2):
	post=at_post(s,p)
	center=s.POSTS[post] if post>=0 else p
	radius=POST_RADIUS if post>=0 else LOCAL_RADIUS
	title=s.KEYS[post]+" "+s.LOCATIONS[post] if post>=0 else "指定区域"

func contains(p:Vector2) -> bool:
	return center.distance_squared_to(p)<=radius*radius

func can_contribute(m) -> bool:
	return not m.lost and m.wounded<=0. and not m.on_bed and m.down<.1 and not m.helping and m.job==0 and contains(m.at)

# Sample walkable positions inside the requested zone. Keep space between
# squads sharing an order and prefer a usable tile next to scenery.
func choose_slot(s,u) -> Vector2:
	var best=-INF
	var result=Vector2.INF
	var phase=float((u.id*7+retry*5)%16)*TAU/16.
	for j in 33:
		var r=.0 if j==0 else radius*(.32 if j<=16 else .59)
		var p=center+Vector2.from_angle(phase+float(j%16)*TAU/16.)*r
		if not s.valid(p):continue
		var room=9.
		for ally in s.units:
			if ally==u or ally.team!=u.team or ally.alive<=0 or ally.aboard:continue
			room=minf(room,p.distance_to(ally.dest))
		var score=room-.08*p.distance_to(u.pos)-.12*r
		if s.cover_tiles.has(s.cell(p)):score+=1.6
		if previous_slot.is_finite() and p.distance_squared_to(previous_slot)<10.:score-=10.
		if score>best:
			best=score
			result=p
	return result

func plan(s,u):
	if s.editing or u.aboard or u.waiting or u.medwork>0 or u.retreat>0.:return
	if s.tick<next_check:return
	next_check=s.tick+8
	var d=u.pos.distance_to(center)
	# A rally or a failed path is temporary. Neither changes the assignment.
	var resume=u.order in ["重整","撤回","道路受阻"]
	if not resume and not u.path.is_empty():
		var remaining=u.pos.distance_to(u.dest)
		if remaining<last_distance-.7:
			last_distance=remaining
			last_progress=s.tick
		if s.tick-last_progress<140:return
		retry+=1
	elif not resume and d<radius*.78 and (entered or s.tick-last_progress<90):
		return
	elif d<radius*.78:
		retry+=1
	var dest=choose_slot(s,u)
	if not dest.is_finite():
		u.state="道路受阻"
		next_check=s.tick+20
		return
	if previous_slot.is_finite():reroutes+=1
	previous_slot=dest
	last_distance=u.pos.distance_to(dest)
	last_progress=s.tick
	u.goal=post
	u.assigned=post
	s.route(u,dest,"攻占 "+title,true)
	if u.order=="道路受阻":next_check=s.tick+16

# An incidental encounter may interrupt travel. The old space check could
# hold an assigned squad outside the zone for the entire match.
func pause_for_contact(s,u) -> bool:
	if catch_up:return false
	if s.tick<resume_until:return s.tick<pause_until
	if u.relay.active and u.relay.started and u.relay.remaining>.1:return false
	pauses+=1
	pause_until=s.tick+13+(u.id%5)
	resume_until=pause_until+70
	return true

# Pick a reachable waypoint before attempting the step. Keep the path
# across brief reactions or collision nudges instead of walking into the
# same wall and returning to the first grid cell each time.
func waypoint(s,m,goal:Vector2) -> Vector2:
	if m.detour.size() and m.detour[-1].distance_squared_to(goal)>81.:m.detour.clear()
	if m.detour.is_empty() and m.retry<=0. and m.at.distance_squared_to(goal)>1.:
		var probe=m.at.move_toward(goal,1.12)
		if not s.valid(probe) or not s.sight.clear(m.at,goal):
			m.detour=s.grid.get_point_path(s.cell(m.at),s.cell(goal))
			m.retry=.5
	while not m.detour.is_empty() and m.at.distance_squared_to(m.detour[0])<.49:
		m.detour.remove_at(0)
	if m.detour.is_empty():return goal
	var point=m.detour[0]
	if not s.valid(m.at.move_toward(point,.48)):
		m.detour.clear()
		m.retry=.0
		return s.world(s.cell(m.at))
	return point

func enemy_present(s,u) -> bool:
	for other in s.units:
		if other.team==u.team or other.aboard or other.alive<=0:continue
		if center.distance_squared_to(other.pos)>pow(radius+other.extent,2.):continue
		for j in range(other.front,other.people.size()):
			var m=other.people[j]
			if not m.lost and m.wounded<=0. and not m.on_bed and contains(m.at):return true
	for v in s.fleet.armor.roster:
		if v.team!=u.team and v.active and contains(v.body):return true
	return false

# Called after movement, casualties, relief and the normal post capture pass.
# An order by itself can never transfer ownership or add victory points.
func observe(s,u):
	var previous=secured
	present=0
	if not u.aboard:
		for i in range(u.front,u.people.size()):
			if can_contribute(u.people[i]):present+=1
	var required=mini(2,u.alive)
	entered=present>=required and required>0 and contains(u.pos)
	catch_up=contains(u.pos) and not entered
	if post>=0:
		opposed=s.heads[1-u.team][post]>0
		var share=s.control[post]*(1. if u.team==0 else -1.)
		progress=clampf(share,.0,1.)
		secured=entered and s.owner[post]==u.team
	else:
		opposed=entered and enemy_present(s,u)
		local_steps=mini(LOCAL_STEPS,local_steps+1) if entered and not opposed else 0
		progress=float(local_steps)/LOCAL_STEPS
		secured=local_steps==LOCAL_STEPS
	if not u.alive:stage="等待救护"
	elif u.retreat>0.:stage="重整中"
	elif u.medwork>0:stage="救护中"
	elif u.order=="道路受阻":stage="重新寻路"
	elif secured:stage="防守交火" if u.contact or opposed else "守卫中"
	elif entered:stage="争夺中" if opposed else "占领中"
	elif catch_up:stage="进入区域"
	elif u.contact_hold:stage="隐蔽观察"
	elif u.relay.active:stage="交替前进" if u.relay.started else "掩护就位"
	elif u.contact:stage="接敌中"
	else:stage="接近目标"
	if secured and not previous and u.team==s.side and s.tick-last_notice>=80:
		s.dispatch.append(["第 %02d 班  ·  已控制%s，转入守卫"%[u.id+1,title],s.age])
		last_notice=s.tick
