extends RefCounted
## Squad intent for one area order. The platoon shares observed contacts
## and covering fire, never coordinates from the opposing roster.
enum { NORMAL, TURN, REINFORCE, MOVE_UP }
const LABEL=["","换路推进","接应友班","掩护跟进"]
var mode=NORMAL
var until=0
var next_review=0
var landmark=Vector2.INF
var gained=0
var via=Vector2.INF
var previous=Vector2.INF
var partner=-1
var turned=false
var next_turn=0
var changes=0
var last_push=-100
var support_until=-1
var best_range=INF
var active=false
var sector=Vector2.INF
var next_cover=Vector2.INF
var flank=0
var turns=0
var exchanges=0

func turning()->bool:
	return active and flank!=0

func reached(s,u)->bool:
	if not turning():return u.link.center.distance_squared_to(via)<7.
	for m in u.people:
		if not s.Coordination.standing(m) or not m.settled or m.seat<0 or m.at.distance_to(via)>4.5:continue
		if s.behavior.faces(m,sector):return true
	return false

static func eligible(s,u)->bool:
	return s.Default.attacking(u) and u.kind==s.Roster.INF and not u.waiting and not u.aboard and not u.medwork and not u.entrench and not u.dug and u.stance!=s.Pose.GROUND

func observe(s,u):
	var c=u.link
	if not eligible(s,u) or u.alive<1:
		active=false
		mode=NORMAL
		landmark=Vector2.INF
		return
	# A marker can reach a flag without its men. Count progress only
	# from the actual group, even while another squad has right of way.
	var distance=c.center.distance_to(u.mission.center)
	# Once the bend has been cleared, only plan the inward leg.
	var frame=u.mission.command
	if u.mission.wing and not turned and (frame.depth(u.pos)>=9. or (frame.depth(u.pos)>=-3. and absf(frame.width(u.pos))<u.mission.radius*2.2)):
		turned=true
	if not landmark.is_finite() or distance<best_range-2. or (s.Assault.wing(u) and (c.center-landmark).dot(s.Assault.direction(u))>3.):
		best_range=minf(best_range,distance)
		landmark=c.center
		gained=s.tick
		u.mission.last_progress=s.tick
	if not active:return
	var arrived=reached(s,u)
	if arrived and next_cover.is_finite():
		via=next_cover
		next_cover=Vector2.INF
		exchanges+=1
		until=s.tick+82
		arrived=false
	if s.tick>=until or arrived or u.mission.catch_up or u.alive<2 or u.morale<26. or u.link.breach:
		if turning():next_review=s.tick+22
		active=false
		mode=NORMAL
		partner=-1

# Once an outside squad is abeam of the post, compare its remaining
# loop with a shorter, screened approach into the capture area. Require
# real cover and an unoccupied landing. Never pull it back out again.
func converge(s,u)->bool:
	var order=u.mission
	if not order.wing or turned or not eligible(s,u) or u.alive<2 or u.link.breach or s.tick<next_turn:return false
	var at=u.link.center
	var rel=at-order.center
	if order.command.depth(at)<(-2. if order.command.opening else .42*order.radius) or order.wing*order.command.width(at)<order.radius*1.75:return false
	if at.distance_to(u.pos)>8. or u.relay.linking or u.evading*2>u.alive:return false
	if u.relay.started and s.tick-u.relay.since<28:return false
	next_turn=s.tick+28
	var b=s.behavior
	var contact=u.link.other if u.link.other.is_finite() else order.center
	var choice=Vector2.INF
	var cost=INF
	for i in b.spots.size():
		var p=b.spots[i]
		if b.taken.has(i) or b.corner.reserved.has(i) or not (b.low_cover(i) or b.corner.exits.has(i)):continue
		if order.command.width(p)*order.wing<order.radius*.91:continue
		var d=at.distance_to(p)
		if d<5. or d>22. or p.distance_to(order.center)>rel.length()-7.:continue
		if not b.screens(i,p,contact) or p.distance_to(contact)<14.:continue
		var expense=d+p.distance_to(u.dest)
		if s.sight.clear(at.lerp(p,.5),contact):expense+=10.
		if expense<cost:
			cost=expense
			choice=p
	if not choice.is_finite():return false
	var a=s.grid.get_point_path(s.cell(u.pos),s.cell(choice))
	var z=s.grid.get_point_path(s.cell(choice),s.cell(u.dest))
	if a.size()<2 or z.is_empty() or a.size()+z.size()+3>=u.path.size():return false
	var path=order.trail.follow(s,u,a,choice)
	path.append_array(order.trail.follow(s,u,z,u.dest).slice(1))
	if path[-1]!=u.dest:path.append(u.dest)
	u.path=path.slice(1)
	for j in u.path.size():order.trail.steps[s.cell(u.path[j])]=j
	turned=true
	previous=choice
	order.reroutes+=1
	order.last_progress=s.tick
	landmark=at
	gained=s.tick
	return true

func rating(s,u,peers)->float:
	var c=u.link
	var task=u.mission
	var need=task.support
	var urgent=s.tick<need.lift_until or need.urgency>0. and (s.tick-need.last_gain>=55 or need.losses.size()>=2)
	if task.command.anchor(s,u) or (not urgent and (task.command.following(s,u) or task.wing and not turned and s.tick-gained<113)):return -INF
	if not eligible(s,u) or active or s.tick<next_review or c.breach or u.alive<2 or u.evading*2>u.alive or u.morale<35. or task.catch_up:return -INF
	if not c.other.is_finite() or not u.contact or u.path.is_empty():return -INF
	if u.lead<0 or not s.Coordination.standing(u.people[u.lead]) or u.people[u.lead].pressure.pinned:return -INF
	if u.relay.active and u.relay.started and s.tick-u.relay.since<25:return -INF
	var stalled=s.tick-gained
	if urgent:stalled=maxi(stalled,s.tick-need.last_gain)
	if (stalled<55 and not urgent) or c.gap<17.:return -INF
	if not urgent and s.Assault.wing(u) and c.gap>24. and stalled<113:return -INF
	if c.gap>40. and stalled<103:return -INF
	# Do not replace a successful team handoff with a detour.
	if u.relay.linking and u.relay.started and s.tick-u.relay.since<40:return -INF
	if not urgent and not c.blocked and stalled<84:return -INF
	var help=.0
	for peer in peers:
		if peer==u or not eligible(s,peer) or peer.alive<2:continue
		if peer.link.center.distance_squared_to(c.center)>55.*55.:continue
		if peer.link.guns>0:help+=3.
		if peer.mission.present:help+=6.
	# A supporting element stays put while its partner is committed.
	if c.partner_until>s.tick and c.guns and stalled<112:return -INF
	var urgency=clampf((s.age+s.HOLD_TIME+55.-s.FIGHT_TIME)/55.,.0,1.)
	return need.urgency+minf(stalled,170)*.12+help+u.alive*.55-u.evading+urgency*7.-changes*1.8

# A single usable angle remains a fallback where a pair of
# consecutive positions does not exist.
func single_cover(s,u,peers,axis:Vector2,bypass:bool,covered:bool)->Vector2:
	var task=u.mission
	var c=u.link
	var from=u.pos
	var front=from.direction_to(c.other)
	var b=s.behavior
	var best=-INF
	var bend=Vector2.INF
	var picked={}
	var min_range=18. if covered else 30.
	if s.Assault.passing(u):min_range=16. if covered else 19.
	for id in b.spots.size():
		var p=b.spots[id]
		var dist=p.distance_squared_to(from)
		if dist<42. or dist>21.*21. or b.taken.has(id) or b.corner.reserved.has(id):continue
		if previous.is_finite() and p.distance_squared_to(previous)<42.:continue
		var gain=(p-from).dot(axis)
		var width=absf((p-from).cross(front))
		if width<3.2:continue
		if bypass:
			# An outside move may temporarily increase the range. It must
			# advance along the order and preserve the assigned side.
			var forward=(p-from).dot(task.command.forward)
			if forward<2. or not s.Assault.corridor(u,p) or gain< -5.:continue
			gain=maxf(gain,forward*.7)
		elif gain<.5 or p.distance_to(task.center)>from.distance_to(task.center)+.5:continue
		if p.distance_to(c.other)<min_range or not b.screens(id,p,c.other):continue
		if not covered and (p-from).dot(front)>2.5 and s.sight.clear(p,c.other):continue
		var cell=s.cell(p)
		if picked.has(cell):continue
		picked[cell]=true
		var value=gain*.59+minf(width,10.)*.81-sqrt(dist)*.39
		if not s.sight.clear(p,c.other):value+=4.
		if not s.sight.clear(from,p):value-=2.8
		if b.low_cover(id) or b.corner.exits.has(id):value+=1.7
		if task.wing and (p-from).dot(task.command.right)*task.wing< -5. and task.command.depth(from)< -18.:value-=7.
		for peer in peers:
			if peer==u or peer.alive==0:continue
			value-=maxf(.0,15.-p.distance_to(peer.link.center))*1.3
			if peer.mission.plan_state.active:value-=maxf(.0,14.-p.distance_to(peer.mission.plan_state.via))
		if value>best:
			bend=p
			best=value
	return bend

# A real piece of cover, off the stalled axis. Compare both sides of
# the current approach, avoiding another squad's path and the last bend.
func redirect(s,u,peers)->bool:
	next_review=s.tick+23
	var task=u.mission
	var c=u.link
	var axis=u.pos.direction_to(task.center)
	var need=task.support
	var pressured=need.urgency>0. or s.tick<need.lift_until
	var bypass=pressured and not turned and task.wing and task.command.depth(c.center)<0.
	var support=null
	var reinforce=false
	for peer in peers:
		if peer==u or not peer.auto or peer.waiting or peer.aboard or peer.retreat>0. or peer.alive<1 or peer.mission.direct or peer.mission.defending:continue
		if peer.mission.present>0 and not peer.mission.secured:reinforce=true
		if peer.link.guns==0 or peer.link.breach or peer.link.center.distance_to(c.center)>55.:continue
		if not support or peer.link.guns>support.link.guns:support=peer
	var covered=c.guns>0 or support!=null
	if pressured:
		covered=need.supported>=0 and s.tick-need.supported<=18
		for m in u.people:
			if s.Coordination.Support.in_sector(s,u,m,need.focus):covered=true
	var confirmed=false
	for guard in peers:
		if guard!=u and (not eligible(s,guard) or guard.link.center.distance_to(c.center)>96.):continue
		for m in guard.people:
			if not s.Coordination.Support.in_sector(s,guard,m,c.other):continue
			if guard!=u:support=guard
			confirmed=true
			break
	var path_turn=s.Assault.Routes.turn(s,u,peers,c.other,confirmed)
	var from=u.pos
	var bend=path_turn[0] if not path_turn.is_empty() else single_cover(s,u,peers,axis,bypass,covered)
	if not bend.is_finite():return false
	var lead=s.grid.get_point_path(s.cell(from),s.cell(bend))
	var join=u.dest
	# Keep the rest of an assigned flank until it has rounded the post.
	if path_turn.is_empty() and (bypass or s.Assault.wing(u) and task.command.depth(from)< -18.) and u.path.size()>12:join=u.path[11]
	var end=bend if path_turn.is_empty() else path_turn[1]
	var back=s.grid.get_point_path(s.cell(end),s.cell(join))
	if lead.size()<2 or back.is_empty() or lead.size()*2.>from.distance_to(bend)*1.6+5.:return false
	var path=task.trail.follow(s,u,lead,bend)
	if not path_turn.is_empty():
		var across=s.grid.get_point_path(s.cell(bend),s.cell(end))
		if across.size()<2:return false
		path.append_array(task.trail.follow(s,u,across,end).slice(1))
	var tail=task.trail.follow(s,u,back,join)
	path.append_array(tail.slice(1))
	if join!=u.dest:path.append_array(u.path.slice(12))
	if path[-1]!=u.dest:path.append(u.dest)
	for j in path.size():task.trail.steps[s.cell(path[j])]=j
	u.path=path.slice(1)
	active=true
	mode=REINFORCE if reinforce else (MOVE_UP if (bend-from).dot(axis)>8. else TURN)
	partner=support.id if support else -1
	support_until=s.tick+19 if confirmed else -1
	sector=c.other
	flank=0
	next_cover=Vector2.INF
	if not path_turn.is_empty():
		flank=1 if (bend-c.center).dot(task.command.right)>0. else -1
		turns+=1
		next_cover=end
		mode=TURN
	via=bend
	previous=bend
	until=s.tick+116
	next_review=until+18
	last_push=s.tick
	changes+=1
	task.reroutes+=1
	task.last_progress=s.tick
	task.last_distance=from.distance_to(u.dest)
	# The existing pair completes its move. Do not release cover, reset
	# the current burst or replace the player's objective on a new order.
	return true

static func review(s,peers):
	var bids=[]
	for u in peers:
		if u.link.breach:return
	for u in peers:
		var plan=u.mission.plan_state
		if plan.active:continue
		if plan.converge(s,u):return
		var bid=plan.rating(s,u,peers)
		if bid==-INF:continue
		# A distant turn on another flank must not lock the front.
		var busy=false
		for peer in peers:
			var other=peer.mission.plan_state
			if other.active and (other.partner==u.id or u.link.center.distance_to(peer.link.center)<24.):busy=true
		if not busy:bids.append([bid,u])
	bids.sort_custom(func(a,b):return a[0]>b[0])
	for bid in bids:
		var u=bid[1]
		if u.mission.plan_state.redirect(s,u,peers):return

# Only a covered move can close inside the open-ground stop distance.
# Final entry remains subject to the ordinary one-leader permission.
func supported(s,u):
	if not active:return
	if u.link.guns:
		for m in u.people:
			if s.Coordination.Support.in_sector(s,u,m,sector):
				support_until=s.tick+19
				break
	if s.tick>=support_until:support_until=-1
	# Give the assigned partner time to take aim. A request alone
	# never sets support_until or releases a covered runner.
	if s.tick-last_push<(34 if turning() else s.Coordination.Support.GRACE):return
	if support_until<0 and u.link.other.is_finite() and s.sight.clear(via,u.link.other):
		active=false
		mode=NORMAL
		partner=-1
		next_review=s.tick+24

func spacing(u,ordinary:float)->float:
	if not active:return ordinary
	return minf(ordinary,18. if support_until>=0 else 30.)
