extends RefCounted
## A temporary post on one soldier's actual walking leg. Never looks up an
## enemy, borrows a contact or changes the squad objective. Use the same
## reservations, sidestep and firing checks as a permanent corner guard.
var post:=-1
var started:=-1
var exposed:=-1
var checked:=-1
var cleared:=-1
var until:=-1
var onward:=Vector2.INF
var behind:=-1
var defer_until:=-1
var shielding:=-1

func leave():
	post=-1
	exposed=-1
	checked=-1
	onward=Vector2.INF
	behind=-1
	shielding=-1

static func ordered(s,u,m)->bool:
	return u.auto and u.kind==s.Roster.INF and u.mission and not u.mission.direct and not u.mission.defending and not u.waiting and not u.aboard and not u.dug and u.entrench<=0. and u.retreat<=0. and u.order not in ["撤回","重整"] and m.preference==s.Pose.FREE and not m.job and not m.hand and not m.yielding and not m.vault and not m.cast

# Project the next WALKABLE leg across the end of the facade. The final
# goal can be behind a building or on a different side of a second corner.
# Use a real occluded sector, never proximity to an isolated cover label.
func find(s,u,m,leg:Vector2)->int:
	var b=s.behavior
	var c=b.corner
	var options=c.near_exits.get(Vector2i((m.at/b.BIN).floor()))
	if options==null:return -1
	var step=leg-m.at
	var length=step.length()
	if length<.08:return -1
	# A corner already chosen by the cover solver also needs a look
	# before the arrival routine hands it back to the marching formation.
	if c.exits.has(m.seat) and (cleared!=m.seat or s.tick>=until):
		var p=b.spots[m.seat]
		if p.distance_squared_to(m.at)<12.25 and p==leg and c.usable(s,b,m.seat,-b.normals[m.seat]) and s.walls.clear_leg(s,m.at,p):return m.seat
	var dir=step/length
	var best=INF
	var result=-1
	for i in options:
		if i==cleared and s.tick<until:continue
		if i==m.blocked_slot and s.tick<m.retry_slot:continue
		var tip=c.exits[i]
		var delta=tip-m.at
		if delta.length_squared()>24.:continue
		var root=b.spots[i]
		var axis=root.direction_to(tip)
		var forward=dir.dot(axis)
		var normal=b.normals[i]
		# A sliding place on the very same wall can overlap the last
		# metre of the sidestep. Its owner can upgrade that reservation
		# and watch the blind side without displacing a neighbour.
		var own=b.windows.has(m.seat) and m.seat in c.conflicts[i] and is_same(b.footprint.get(m.seat),b.footprint.get(i)) and b.normals[m.seat].dot(normal)>.98
		if own and leg==b.spots[m.seat] and leg.distance_squared_to(tip)<1.8 and m.at.distance_squared_to(root)<12.25:
			if c.usable(s,b,i,-normal) and s.walls.clear_leg(s,m.at,root) and s.walls.clear_leg(s,root,tip):return i
		if m.relay_role==s.Relay.SUPPORT or forward<.32:continue
		var run=delta.dot(axis)/forward
		if run<.06 or run>4.45 or run>length+.04:continue
		var offset=(dir*run-delta).dot(normal)
		if offset< -1.25 or offset>2.15:continue
		if (root-m.at).dot(dir)<-1.12 or m.at.distance_squared_to(root)>18.:continue
		var cost=run+absf(offset)*.85+absf(delta.dot(normal))*.5
		if cost>=best or not c.usable(s,b,i,-normal):continue
		if not s.walls.clear_leg(s,m.at,root) or not s.walls.clear_leg(s,root,tip):continue
		best=cost
		result=i
	return result

# A second walker leaves the entire sidestep to its owner. Close up only
# on the screened side, never stop in the open or wait on a distant claim.
func follow_guard(s,u,m,i:int,leg:Vector2)->Vector2:
	var b=s.behavior
	var root=b.spots[i]
	var axis=root.direction_to(b.corner.exits[i])
	var depth=(root-m.at).dot(axis)
	if depth<1.7 or depth>3.55:return leg
	var peer=null
	for id in s.spacing.goals[u.team]:
		if id==m.identity or s.spacing.goals[u.team][id]!=root:continue
		var soldier=s.contact_system.actors.get(id)
		if soldier and soldier.seat==i and soldier.at.distance_squared_to(root)<5. and s.sight.clear(m.at,soldier.at):peer=soldier
		break
	if not peer or peer.edge==b.Corner.LOOK:return leg
	if behind!=i:
		behind=i
		defer_until=s.tick+14+m.identity%4
	if s.tick>=defer_until:return leg
	var front=b.cover_focus(s,u,m)
	var radius=m.collision_radius()
	# The closest grid cell to an oblique facade can be solid. Use the
	# current footprint only if it actually screens the observed sector.
	for p in [root-axis*minf(2.35,depth),m.at]:
		var sector=front if front.is_finite() else p-b.normals[i]*10.
		if not b.screens(i,p,sector) or not s.walls.clear_leg(s,m.at,p):continue
		if not s.spacing.clear_landing(p,radius) or s.spacing.room(u.team,m.identity,p,false,radius)<0.:continue
		shielding=s.tick
		s.spacing.claim(u.team,m.identity,p)
		return p
	return leg

func intercept(s,u,m,leg:Vector2,goal:Vector2)->Vector2:
	if not ordered(s,u,m) or m.settled or m.bypass or m.avoiding() or m.escape or m.refill_left or m.pressure.pinned or m.brace>.1:return leg
	if m.relay_role not in [s.Relay.TRAVEL,s.Relay.FREE,s.Relay.SUPPORT] or m.cover_for>=0 or m.aim_at.is_finite() or m.motion.y>.5:return leg
	var i=find(s,u,m,leg)
	if i<0:return leg
	var b=s.behavior
	var c=b.corner
	var root=b.spots[i]
	var tip=c.exits[i]
	var radius=m.collision_radius()
	if m.seat!=i:
		# Do not exchange a protected bound for a corner on the wrong
		# side of the known fire. An unseen sector only directs the gaze.
		var threat=b.cover_focus(s,u,m)
		if threat.is_finite() and not b.screens(i,root,threat):return leg
		if m.relay_role==s.Relay.TRAVEL and m.seat>=0 and m.shelter_focus.is_finite() and not b.screens(i,root,m.shelter_focus):return leg
		if b.taken.has(i):return follow_guard(s,u,m,i,leg)
		if c.reserved.has(i) and (c.reserved[i]>1 or m.seat not in c.conflicts[i]):return leg
		for point in [root,tip]:
			if not s.spacing.clear_landing(point,radius) or s.spacing.room(u.team,m.identity,point,false,radius)<0.:return leg
		var offer=b.Offer.new()
		offer.slot=i
		offer.point=root
		offer.screened_from=root-b.normals[i]*10.
		if not b.reserve(s,u,m,offer,Vector2.INF,b.FOLLOW):return leg
	# A runner has a genuine shorter bound. His partner cannot exchange
	# roles based on the original (still unreached) landing.
	if m.relay_role in [s.Relay.TRAVEL,s.Relay.SUPPORT]:
		m.relay_point=root
		m.relay_stop=0
	m.spread_until=-1
	m.detour.clear()
	m.retry=.0
	m.tracking_step=false
	m.on_route=false
	post=i
	started=s.tick
	behind=-1
	onward=goal
	return root

# Called after local perception and before choosing a replacement post.
# The first frames of shoulder movement are not a view past the edge.
func update(s,u,m)->bool:
	var b=s.behavior
	var t=s.tick
	if not ordered(s,u,m) or m.seat!=post or m.lost or m.wounded>0.:
		leave()
		return false
	var root=b.spots[post]
	var tip=b.corner.exits[post]
	if t<m.notice_until and not b.screens(post,root,m.notice_origin):
		leave()
		return false
	if not m.settled:
		if m.at.distance_squared_to(root)<m.arrival_sq(.12):
			m.settled=true
			m.movement.arrived=t
			b.count_arrived+=1
		elif t-started>=23 or not s.spacing.clear_landing(root,m.collision_radius()):
			m.movement.reject_post(s,m)
			b.release(m)
			m.recheck=t
			return false
		else:return true
	if b.Corner.withdrawing(s,m) or m.avoiding() or m.mind.resting(s,u,m):
		checked=-1
		return true
	if t-started>65:
		# A blocked side step or sustained contact becomes a normal post.
		# A timeout never certifies that the blind sector was checked.
		leave()
		return false
	if m.edge!=b.Corner.LOOK or absf(m.peek)<.74 or m.at.distance_squared_to(tip)>.035:
		checked=-1
		return true
	if m.aim_at.is_finite() or (m.sense.observed>=exposed and t-m.sense.observed<=5) or m.shoulder_until>t:
		checked=-1
		return true
	var eye=b.Corner.origin(s,m)
	var view=-b.normals[post]
	if (eye-tip).dot(m.edge_axis)<.10 or Vector2.from_angle(m.heading).dot(view)<.88 or not s.sight.clear(eye,eye+view*5.):
		checked=-1
		return true
	if checked<0:checked=t
	if t-checked<6+m.identity%4 or m.sense.sampled<checked:return true
	cleared=post
	until=t+48
	# No extra permission to run through a halt, a held sector or a
	# relay. Let the existing squad order take this post back over.
	if m.relay_role!=s.Relay.FREE or u.link.hold or u.contact_hold or u.waiting or u.path.is_empty():
		leave()
		return true
	var goal=onward
	b.release(m)
	m.detour.clear()
	m.recheck=t
	m.retry=.0
	if goal.is_finite() and (goal-m.at).dot(tip-root)>.05:
		b.choose(s,u,m,goal,false,Vector2.INF,false,b.FOLLOW)
	return true
