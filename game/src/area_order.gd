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
var direct=false
var defending=false
var stage="接近目标"
var guard_name=""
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
var reroutes=0
var previous_slot=Vector2.INF
var last_notice=-100
var catch_up=false
var wing=0
var needs_route=false
var approach=null
var command=preload("res://src/platoon_command.gd").new()
var support=preload("res://src/assault_support.gd").new()
var plan_state=preload("res://src/assault_plan.gd").new()
var trail=preload("res://src/cover_path.gd").new()

static func at_post(s,p:Vector2) -> int:
	for i in s.POSTS.size():
		if p.distance_squared_to(s.POSTS[i])<=POST_RADIUS*POST_RADIUS:return i
	return -1

func setup(s,p:Vector2):
	post=at_post(s,p)
	center=s.POSTS[post] if post>=0 else p
	radius=POST_RADIUS if post>=0 else LOCAL_RADIUS
	title=s.KEYS[post]+" "+s.LOCATIONS[post] if post>=0 else "指定区域"

# A clicked destination for an individual or a custom party is a
# position, even when it lies inside the village capture circle.
func set_point(s,u,p:Vector2):
	direct=true
	post=-1
	title="指定地点"
	center=s.nearest(p)
	radius=1.35 if u.alive<=1 else 4.25

func guard(s,p:Vector2):
	defending=true
	post=-1
	center=s.nearest(p)
	title="防守区域"
	stage="前往防区"
	radius=8.4

func contains(p:Vector2) -> bool:
	return center.distance_squared_to(p)<=radius*radius

# Once a fire team is inside, the others may cover it from outside.
# A defence perimeter and a precise point remain binding.
func restrict_position(u,m)->bool:
	if direct:return u.alive<=1 or contains(u.pos) or contains(m.at)
	if defending:return contains(u.pos) or contains(m.at)
	if not contains(u.pos):return false
	return not entered or contains(m.at)

func can_contribute(m) -> bool:
	return not m.lost and m.wounded<=0. and not m.on_bed and m.down<.1 and not m.helping and m.job==0 and contains(m.at)

# Sample walkable positions inside the requested zone. Keep space between
# squads sharing an order and prefer a usable tile next to scenery.
func choose_slot(s,u) -> Vector2:
	if direct or defending:return center
	var best=-INF
	var result=Vector2.INF
	# Separate arrival areas perpendicular to this attack, including
	# orders given on arbitrary ground and from the opposite direction.
	var desired=center-command.forward*radius*.8
	if wing:desired=center+(command.forward*.3+command.right*wing*.8)*radius
	for j in 193:
		var r=.0 if j==0 else radius*(.9-.16*int((j-1)/48))
		var p=center+Vector2.from_angle(float(j%48)*TAU/48.)*r
		if not s.valid(p):continue
		var room=10.
		for ally in s.units:
			if ally==u or ally.team!=u.team or ally.alive<=0 or ally.aboard or not ally.mission:continue
			room=minf(room,p.distance_to(ally.dest))
		var score=room*1.35-p.distance_to(desired)-.05*p.distance_to(u.pos)
		if s.cover_tiles.has(s.cell(p)):score+=.55
		if previous_slot.is_finite() and p.distance_squared_to(previous_slot)<10.:score-=10.
		if score>best:
			best=score
			result=p
	return result

# Put a temporary cost around the routes already chosen by friendly
# squads. A single gap remains passable. Personal paths, casualties and
# the opposing side see the original grid immediately after this query.
func corridor(s,u,q,path):
	if direct or defending or path.size()<5:return path
	if wing and s.Assault.applies(s,u):
		return s.Assault.Routes.route(s,u,q,path)
	var ordinary=path
	var cost={}
	for ally in s.groups[u.team]:
		if ally==u or ally.kind!=s.Roster.INF or ally.alive<2 or ally.aboard or ally.retreat>0.:continue
		if not ally.mission or ally.mission.direct or ally.mission.defending:continue
		if center.distance_squared_to(ally.mission.center)>(radius+ally.mission.radius)**2:continue
		var line=ally.path.duplicate()
		line.append(ally.pos)
		for at in line:
			var cell=s.cell(at)
			for x in range(-6,7):
				for y in range(-6,7):
					var r=x*x+y*y
					if r>=42:continue
					var key=cell+Vector2i(x,y)
					if not s.grid.region.has_point(key):continue
					cost[key]=maxf(cost.get(key,.0),1.-r/42.)
	if cost.is_empty():return ordinary
	var saved={}
	for key in cost:
		saved[key]=s.grid.get_point_weight_scale(key)
		var amount=lerpf(.17,1.65,smoothstep(radius*.7,radius+8.,s.world(key).distance_to(center)))
		s.grid.set_point_weight_scale(key,saved[key]+cost[key]*amount)
	var detour=s.grid.get_point_path(s.cell(u.pos),s.cell(q))
	for key in saved:s.grid.set_point_weight_scale(key,saved[key])
	if detour.is_empty() or detour.size()>path.size()*1.3+2:return ordinary
	return detour

func plan(s,u):
	if u.aboard or u.waiting or u.medwork>0 or u.retreat>0.:return
	if not needs_route and s.tick<next_check:return
	next_check=s.tick+8
	var d=u.pos.distance_to(center)
	if defending:
		if d<.6:
			u.path.clear()
			u.contact_hold=false
			u.order="守卫中"
			return
		if not u.path.is_empty() and u.order=="前往防区" and s.tick-last_progress<140:
			if d<last_distance-.7:
				last_distance=d
				last_progress=s.tick
			return
		last_distance=d
		last_progress=s.tick
		s.route(u,center,"前往防区",true)
		return
	# A rally or a failed path is temporary. Neither changes the assignment.
	var resume=needs_route or u.order in ["重整","撤回","道路受阻"]
	needs_route=false
	if not resume and not u.path.is_empty():
		var remaining=u.pos.distance_to(u.dest)
		if remaining<last_distance-.7:
			last_distance=remaining
			last_progress=s.tick
		if s.tick-last_progress<140:return
		retry+=1
	elif not resume and d<(minf(.45,radius*.97) if direct else radius*.97) and (entered or s.tick-last_progress<90):
		return
	elif d<radius*.97:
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

# Start from the actual feet. A crowd correction can leave a soldier in
# the right cell but on the wrong side of the centre. Only skip a bend
# when the whole connecting leg is clear, including narrow wall ends.
static func trim_bend(s,m,goal:Vector2)->void:
	if m.detour.is_empty():return
	if m.detour[-1].distance_squared_to(goal)<2.1 and m.at.distance_squared_to(goal)<10.24 and s.walls.clear_leg(s,m.at,goal):
		m.detour.clear()
		return
	for j in range(mini(m.detour.size()-1,3),0,-1):
		var ahead=m.detour[j]
		if s.walls.clear_leg(s,m.at,ahead):
			m.detour=m.detour.slice(j)
			return

# Pick a reachable waypoint before attempting the step. Keep the path
# across brief reactions or collision nudges instead of walking into the
# same wall and returning to the first grid cell each time.
func waypoint(s,m,goal:Vector2) -> Vector2:
	if not m.detour.is_empty() and m.detour[-1].distance_squared_to(goal)>4.:
		# An old bend may lead back to the previous formation slot. A
		# stationary aim or a short correction must not restart that route.
		if m.detour[-1].distance_squared_to(goal)>81. or s.walls.clear_leg(s,m.at,goal):
			m.detour.clear()
			m.retry=.0
	var planned=false
	if m.detour.is_empty() and m.retry<=0. and m.at.distance_squared_to(goal)>1.:
		var probe=m.at.move_toward(goal,1.12)
		if not s.valid(probe) or not s.valid(m.at.move_toward(goal,.48)) or not s.sight.clear(m.at,goal):
			m.detour=s.grid.get_point_path(s.cell(m.at),s.cell(goal))
			m.retry=.5
			planned=true
	# A sidestep or a vault can put this member ahead of an old grid
	# target. Returning to it sends two followers through each other.
	# Only resume at a cell already reached on this exact path.
	if m.detour.size()>1:
		var reached=m.detour.find(s.world(s.cell(m.at)))
		if reached>0:m.detour=m.detour.slice(reached)
		# A grid centre can sit inside a low wall. A member already in
		# that cell may continue alongside it without stepping into it.
		if reached>=0 and m.detour.size()>1 and s.walls.alongside(m.detour[0],m.detour[1]):
			var ahead=m.detour[1]
			if s.valid(m.at.lerp(ahead,.5)) and s.sight.clear(m.at,ahead):
				m.detour.remove_at(0)
	while not m.detour.is_empty() and m.at.distance_squared_to(m.detour[0])<.49:
		m.detour.remove_at(0)
	if m.detour.is_empty():return goal
	# Rebuild a clipped segment in this same step. Discarding the route
	# and walking back to the grid centre for a frame causes a double turn.
	var point=m.detour[0]
	if not s.valid(m.at.move_toward(point,.48)):
		m.detour=s.grid.get_point_path(s.cell(m.at),s.cell(goal))
		m.retry=.0
		planned=true
	if planned or m.at.distance_squared_to(point)<3.24:
		trim_bend(s,m,goal)
	while not m.detour.is_empty() and m.at.distance_squared_to(m.detour[0])<.49:
		m.detour.remove_at(0)
	return goal if m.detour.is_empty() else m.detour[0]

func enemy_present(s,u) -> bool:
	for other in s.units:
		if other.team==u.team or other.aboard or other.alive<=0:continue
		if center.distance_squared_to(other.pos)>pow(radius+other.extent,2.):continue
		for j in range(other.front,other.people.size()):
			var m=other.people[j]
			if not m.lost and m.wounded<=0. and not m.on_bed and contains(m.at):return true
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
	if defending:
		opposed=enemy_present(s,u)
		secured=entered and not opposed
		progress=clampf(float(present)/maxi(1,u.alive),.0,1.)
		if not u.alive:stage="等待救护"
		elif u.retreat>0.:stage="重整中"
		elif not entered:stage="前往防区"
		else:stage="防守交火" if u.contact or opposed else "守卫中"
		return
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
	elif u.link.breach:stage=u.link.role
	elif secured:stage="防守交火" if u.contact or opposed else "守卫中"
	elif entered:stage="争夺中" if opposed else "占领中"
	elif u.relay.finishing and not u.relay.forward_count:stage="掩护入口" if u.link.guns else "寻找入口"
	elif u.relay.linking:stage="分批进入" if u.relay.closing else "接应后队"
	elif u.link.hold:stage="机枪压制" if s.Assault.applies(s,u) and s.Assault.providing(s,u) else u.link.role
	elif catch_up:stage="进入区域"
	elif u.contact_hold:stage="隐蔽观察"
	elif command.opening and (not wing or plan_state.turned):stage="增援突破口"
	elif command.follow:stage="接应左翼" if command.follow<0 else "接应右翼"
	elif plan_state.active:stage=plan_state.LABEL[plan_state.mode]
	elif wing!=0 and plan_state.turned:stage="向内推进"
	elif wing!=0:stage="左侧迂回" if wing<0 else "右侧迂回"
	elif u.link.role!="":stage=u.link.role
	elif u.relay.active:stage="交替前进" if u.relay.started else "掩护就位"
	elif u.contact:stage="接敌中"
	else:stage="接近目标"
	if secured and not previous and u.team==s.side and s.tick-last_notice>=80:
		s.dispatch.append([s.Roster.title(u)+"  ·  已控制%s，转入守卫"%title,s.age])
		last_notice=s.tick
