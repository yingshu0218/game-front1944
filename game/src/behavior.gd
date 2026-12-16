extends RefCounted
const Reflex=preload("res://src/near_miss.gd")
## Small, local decisions. Shared scene slots are indexed once and occupied by
## individual actors. No simulation object retains a reference to its owner.
const BIN=8.
const Corner=preload("res://src/cover_corner.gd")
var corner=Corner.new()
var bins={}
var spots=PackedVector2Array()
var normals=PackedVector2Array()
var source=PackedStringArray()
var taken={}
var bounds={}
var count_claimed=0
var count_arrived=0
var count_waits=0
var count_ducks=0
var count_reforms=0
func add(s,p:Vector2,label:String,unique,normal=Vector2.ZERO,boundary=Rect2()):
	if not s.valid(p):return
	var key=Vector2i((p/1.36).round())
	if unique.has(key):return
	unique[key]=true
	var b=Vector2i((p/BIN).floor())
	if not bins.has(b):bins[b]=[]
	bins[b].append(spots.size())
	if boundary.has_area():bounds[spots.size()]=AABB(Vector3(boundary.position.x,-1.,boundary.position.y),Vector3(boundary.size.x,2.,boundary.size.y))
	spots.append(p)
	normals.append(normal)
	source.append(label)

func index_scene(s):
	var unique={}
	for r:Rect2 in s.blockers:corner.add_edges(s,self,r,unique)
	preload("res://src/roadside.gd").seats(s,self,unique)
	for r:Rect2 in s.blockers:
		var mid=r.get_center()
		for sign0 in [-1,1]:
			for i in maxi(1,int(r.size.x/2.1)):
				add(s,Vector2(r.position.x+1.15+2.1*i,mid.y+sign0*(r.size.y*.5+1.89)),"建筑旁",unique)
			for i in maxi(1,int(r.size.y/2.1)):
				add(s,Vector2(mid.x+sign0*(r.size.x*.5+1.89),r.position.y+1.15+2.1*i),"建筑旁",unique)
	for piece in s.land.shelter:
		var center=Vector2(piece[0],piece[1])
		var length=maxf(piece[2],piece[3])
		var hedge=minf(piece[2],piece[3])>1.
		var dir=Vector2.RIGHT if piece[2]>piece[3] else Vector2.DOWN
		var amount=maxi(1,int(length/2.12))
		var boundary=Rect2(center-Vector2(piece[2],piece[3])*.5,Vector2(piece[2],piece[3]))
		for i in amount:
			for side in [-1,1]:
				var p=center+dir*((i+.5)*length/amount-length*.5)+dir.orthogonal()*side*(1.9 if hedge else 1.24)
				add(s,p,"树篱边" if hedge else "矮墙旁",unique,dir.orthogonal()*side,boundary)
	for t in s.land.trees:
		for side in [-1,1]:
			var p=Vector2(t[0],t[1])
			add(s,p+Vector2(side*1.12,0.),"树旁",unique,Vector2(side,0.),Rect2(p-Vector2.ONE*.4,Vector2.ONE*.8))

	corner.index_slots(self)

func release(m):
	Corner.clear(m)
	m.barrier=0
	m.rest_until=0
	m.expose_at=0
	if m.seat>=0:
		corner.reserve(m.seat,-1)
		taken.erase(m.seat)
		m.seat=-1
	m.settled=false
	m.best_gap=INF

const Stride=preload("res://src/stride_action.gd")
func reset_unit(u,t,keep_reaction=false):
	u.relay.reset(u,t,4)
	u.shift_after=t+11
	u.beat_after=t+14
	for i in u.people.size():
		var m=u.people[i]
		# Replanning the route for the same order must not snap a
		# prone member upright or give away a reserved shelter.
		if keep_reaction and m.avoiding():continue
		release(m)
		if not keep_reaction:Reflex.cancel(self,m)
		m.spread_until=-1
		Stride.reset(m,t)
		m.hesitate=0
		m.farewell_until=-1
		m.seek_after=-1
		m.recheck=t+(i*7+u.id)%8
		m.start_at=t+(i*3+u.id)%5
		m.check_until=-1
		m.step_around_until=-1
		m.detour.clear()
	u.gather=0
	u.drift=0.

func shock(s,u,center:Vector2,amount:float):
	u.alert=maxi(u.alert,s.tick+38)
	for m in u.people:
		if m.lost or m.wounded>0. or m.job!=0:continue
		var d=m.at.distance_squared_to(center)
		if d>52.:continue
		m.strain=minf(1.,m.strain+amount*maxf(.23,1.-d*.018)/m.nerve)
		if m.strain>.58 and m.breath<=s.tick and u.entrench<=0 and not u.waiting and u.retreat<=0 and (u.auto or u.path.is_empty()):
			m.hesitate=s.tick+4+int((1.38-m.nerve)*9.)
			m.breath=s.tick+28+int(m.stamina*9.)
			m.recheck=m.hesitate
			count_ducks+=1

func pace(s,u):
	# A brief catch-up window with a hard expiry. A stranded member can never
	# freeze a whole group or prevent a player move.
	if u.waiting or u.retreat>0 or u.order=="撤回" or not u.auto or u.path.is_empty():
		u.gather=0
		return 1.
	if s.tick%4==u.id%4:
		var behind=0
		var healthy=0
		var speed=0.
		for m in u.people:
			if m.lost or m.wounded>0. or m.job!=0:continue
			healthy+=1
			if m.at.distance_squared_to(u.pos)>58.:behind+=1
			speed+=m.energy
		u.drift=float(behind)/maxi(1,healthy)
		u.vigor=speed/maxi(1,healthy)
		if behind>=2 and u.drift>=.29 and s.tick>=u.next_wait:
			u.gather=s.tick+13
			u.next_wait=s.tick+72
			count_waits+=1
		if behind==0 and u.gather>s.tick:
			u.gather=0
			count_reforms+=1
	if u.gather>s.tick:return .09
	return (1.-.33*u.drift)*(.78+.22*u.vigor)

# Slow the autonomous squad center before two approaching groups overlap.
# A stalled group retains its objective. Re-evaluate the moving gap, and
# release on loss of contact or a new command. Jobs are not movement orders.
func allow_space(s,u):
	if u.mission and not s.groups[u.team].is_empty():
		u.contact_hold=u.link.hold
		u.line_dir=u.pos.direction_to(u.link.other) if u.link.blocked and u.link.other.is_finite() else Vector2.ZERO
		return u.link.hold
	if not u.auto or u.kind==2 or u.waiting or u.medwork or u.retreat>0. or u.path.is_empty() or u.order in ["撤回","重整"] or (not u.contact and u.alert<=s.tick):
		u.contact_hold=false
		u.check_space=0
		return false
	if s.tick<u.check_space:return u.contact_hold
	u.check_space=s.tick+4
	var forward=(u.path[0]-u.pos).normalized()
	var limit=42. if u.contact_hold else 37.
	var nearest=limit*limit
	var axis=Vector2.ZERO
	for other in s.units:
		if other.team==u.team or other.aboard or other.alive<=0 or other.kind==2:continue
		var rel=other.pos-u.pos
		var d=rel.length_squared()
		if d>=nearest or d<.01 or rel.dot(forward)<.19*sqrt(d):continue
		if not s.sight.clear(u.pos,other.pos):continue
		nearest=d
		axis=rel.normalized()
	u.line_dir=axis
	u.contact_hold=not axis.is_zero_approx()
	return u.contact_hold

func choose(s,u,m,q:Vector2,arrival=false,from_point=Vector2.INF,spreading=false):
	var c=Vector2i((m.at/BIN).floor())
	var best=92.
	var direction=Vector2.from_angle(u.look)
	if m.aim_at.is_finite():direction=m.at.direction_to(m.aim_at)
	elif u.link.other.is_finite():direction=m.at.direction_to(u.link.other)
	var organized=u.kind==0 and u.auto
	var forward=(u.dest-u.pos).normalized()
	var selected=-1
	for dx in range(-1,2):
		for dy in range(-1,2):
			var cell=c+Vector2i(dx,dy)
			if not bins.has(cell):continue
			for i in bins[cell]:
				if taken.has(i) or corner.reserved.has(i):continue
				var p=spots[i]
				if u.mission and (u.mission.direct or u.mission.contains(u.pos)) and not u.mission.contains(p):continue
				if s.Default.guarding(u) and u.mission.contains(m.at) and not u.mission.contains(p):continue
				if u.contact_hold and (p-u.pos).dot(u.line_dir)>3.5:continue
				if m.rival_pos.is_finite() and not u.link.breach and p.distance_squared_to(m.rival_pos)<minf(s.Coordination.BUFFER*s.Coordination.BUFFER,m.at.distance_squared_to(m.rival_pos)):continue
				var d=m.at.distance_squared_to(p)
				if d>85. or p.distance_squared_to(u.pos)>89.:continue
				var edge=corner.exits.has(i)
				if edge and (not organized or not corner.usable(s,self,i,direction)):continue
				if from_point.is_finite():
					# A free slot beside scenery may be on the exposed side.
					# Only short, reachable detours count as a reaction.
					if d>25. or not s.valid(p):continue
					if normals[i]!=Vector2.ZERO:
						if normals[i].dot((p-from_point).normalized())<.15:continue
					elif s.sight.clear(from_point,p):continue
					if not s.valid(m.at.lerp(p,.25)) or not s.valid(m.at.lerp(p,.75)):continue
				var offset=q.distance_squared_to(p)
				var gain=(p-m.at).dot(forward)
				if arrival and (offset>42. or d<1. or gain<.36 or d>q.distance_squared_to(m.at)+43.):continue
				var score=(.2*d+.76*offset-.84*gain) if arrival else (.56*d+.32*offset)
				if spreading:score+=maxf(.0,3.-absf((p-u.pos).cross(direction)))*2.2
				if organized and not from_point.is_finite():
					# Reserved places count before actors arrive, also across squads.
					var crowded=false
					for j in taken:
						var room=p.distance_squared_to(spots[j])
						if room<2.72:
							crowded=true
							break
						if room<10.:score+=(10.-room)*.92
					if crowded:continue
				if edge:score-=32.
				elif bounds.has(i) and normals[i].dot(direction)<-.3:score-=9.
				elif normals[i]!=Vector2.ZERO:
					score+=normals[i].dot(direction)*4.2
				if selected>=0 and score>=best:continue
				# Do not reserve an apparently close slot behind a map corner.
				if not s.valid(m.at.lerp(p,.5)):continue
				if organized and (not s.valid(m.at.lerp(p,.25)) or not s.valid(m.at.lerp(p,.75))):continue
				if score>=best or not s.sight.clear(m.at,p):continue
				if s.occupied.has(Vector2i((p/.97).round())) and d>1.:continue
				if organized:
					var busy=false
					for peer in u.people:
						if peer==m or peer.lost or peer.wounded>0.:continue
						if peer.at.distance_squared_to(p)<2.25 and peer.relay_role!=s.Relay.TRAVEL:
							busy=true
							break
					if busy:continue
				selected=i
				best=score
	if selected>=0:
		m.seat=selected
		taken[selected]=true
		corner.reserve(selected,1)
		m.seat_until=s.tick+34+int(m.nerve*12.)
		m.best_gap=INF
		m.stalled=s.tick+16
		s.contact_system.release(m,s.tick+1)
		m.detour.clear()
		count_claimed+=1

func adjust(s,u,m,q:Vector2,index:int)->Vector2:
	m.strain=maxf(0.,m.strain-(.032 if m.cover else .021))
	var advancing=not u.path.is_empty()
	var catch_up=u.pos.distance_squared_to(m.at)>(93. if m.seat>=0 else 78.)
	var obey=advancing and (not u.auto or u.order in ["撤回","重整","赶往救护","返回队后"])
	var free=not (obey or u.waiting or u.dug or u.entrench>0. or u.retreat>0 or m.job!=0 or m.down>.01 or catch_up)
	if not free:
		if m.seat>=0:release(m)
		m.hesitate=0
		return q
	if m.hesitate>s.tick:
		if m.seat<0 and m.hesitate-s.tick<=3 and m.strain>.25:
			m.hesitate=s.tick
		else:return m.at
	if u.alert<=s.tick and not u.contact and not (s.Default.guarding(u) and u.mission.contains(u.pos)):
		m.seek_after=-1
		if m.seat>=0:
			release(m)
			count_reforms+=1
		return q
	if m.seat>=0:
		var p=spots[m.seat]
		var gap=m.at.distance_squared_to(p)
		if gap<m.best_gap-.053:
			m.best_gap=gap
			m.stalled=s.tick+16
		var waiting=advancing and not u.contact_hold
		# A stuck member can rejoin the moving group after losing focus.
		# Stagger releases, preserve reserved spaces for those still active.
		if u.auto and not s.Default.guarding(u) and m.settled and u.contact and u.shift_after<=s.tick and m.mark==-1 and m.watching==-1 and s.tick>m.seat_until+7 and s.tick-m.fired>39 and u.aiming>0:
			release(m)
			m.recheck=s.tick+21+index%5
			u.shift_after=s.tick+11
			return q
		var stale=not m.settled and (s.tick>=m.stalled or s.tick>=m.seat_until)
		var outside=s.Default.guarding(u) and (u.mission.contains(u.pos) or u.mission.contains(m.at)) and not u.mission.contains(p)
		var lagging=waiting and m.settled and (u.pos-p).dot((u.dest-u.pos).normalized())>4.5
		if p.distance_squared_to(u.pos)>91. or (waiting and s.tick>=m.seat_until) or stale or lagging or outside:
			release(m)
			m.recheck=s.tick+3+index%4
			return q
		if m.edge!=Corner.FREE:return p
		if not m.settled and gap<.19:
			m.settled=true
			count_arrived+=1
		if gap>1.17:
			if m.settled:
				m.best_gap=INF
				m.seat_until=s.tick+30
			m.settled=false
		return p
	# Looking at a character cannot lock the actor on the spot indefinitely.
	# Stagger responses and preserve explicit movement, aid and work orders.
	if m.seek_after<0:
		m.seek_after=s.tick+index%4
	var searching=u.mission!=null or s.Default.engaged(s,u) or not advancing or u.contact_hold or u.gather>s.tick or m.strain>.18 or (index+u.id)%3==0
	if s.tick>=maxi(m.recheck,m.seek_after) and searching:
		m.recheck=s.tick+6+(u.id+index)%6
		choose(s,u,m,m.at if s.Default.guarding(u) else q)
		if m.seat>=0:return spots[m.seat]
	return q

func finish(s,u):
	u.sheltered=0
	u.regaining=0
	u.hurrying=0
	u.resting=0
	for m in u.people:
		if m.lost or m.wounded>0. or m.job!=0:continue
		if (m.settled and m.edge in [Corner.FREE,Corner.TUCKED] and m.rise<.53) or (u.dug and m.stride<.1):u.sheltered+=1
		elif m.seat>=0:u.hurrying+=1
		if m.hesitate>s.tick:u.regaining+=1
		if m.energy<.34:u.resting+=1
	if u.aboard or u.waiting or u.entrench>0 or u.alive<=0 or u.retreat>0:return
	if u.medwork>0:u.state="救护中"
	elif u.spread.until>s.tick:u.state="遇敌散开"
	elif u.gather>s.tick:u.state="等候队友"
	elif u.relay.active:
		u.state=("掩护就位" if not u.relay.started else ("接替掩护" if u.relay.remaining<.025 else "交替前进"))
	elif u.regaining>=maxi(1,ceili(u.alive*.36)):u.state="暂避中"
	elif u.hurrying>0 and u.aiming==0:u.state="寻找掩护"
	elif u.sheltered>0 and not u.dug and u.aiming==0 and u.path.is_empty():u.state="隐蔽驻守"
