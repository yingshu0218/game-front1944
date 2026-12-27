extends RefCounted
## Evaluate the two sides of an attack in the order's own coordinate
## frame. Only the navigation grid and the ordinary shelter index are used.
## Bends are guide points. No route claims a seat on behalf of a soldier.

const STRIDE=13.
const MAX_CHOICES=5

class Offer:
	var side=0
	var score=-INF
	var bends=PackedVector2Array()

static func shelters(s,u,focus:Vector2)->PackedVector2Array:
	var b=s.behavior
	var cells={}
	var result=PackedVector2Array()
	var reach=u.pos.distance_to(u.mission.center)+u.mission.radius
	for i in b.spots.size():
		var p=b.spots[i]
		if p.distance_to(u.pos)>reach or b.taken.has(i) or b.corner.reserved.has(i):continue
		var key=s.cell(p)
		if cells.has(key) or not s.valid(p) or not b.screens(i,p,focus):continue
		cells[key]=true
		result.append(p)
	return result

static func join(s,from:Vector2,bends:PackedVector2Array,end:Vector2)->PackedVector2Array:
	var path=PackedVector2Array([s.world(s.cell(from))])
	for j in bends.size()+1:
		var p=end if j==bends.size() else bends[j]
		if not s.valid(p):return PackedVector2Array()
		var leg=s.grid.get_point_path(s.cell(path[-1]),s.cell(p))
		if leg.is_empty():return PackedVector2Array()
		path.append_array(leg.slice(1))
	return path

# Give a chain of screened rests more weight than an isolated patch of
# cover. Sample along the approach, leaving an exposed side unassigned.
static func offer(s,u,points:PackedVector2Array,side:int,focus:Vector2)->Offer:
	var result=Offer.new()
	var order=u.mission
	var frame=order.command
	var distance=u.pos.distance_to(order.center)
	if distance<order.radius*1.65 or frame.depth(u.pos)>-order.radius:return result
	var reach=minf(distance*.75,order.radius*3.8)
	var wide=minf(order.radius*1.45,distance*.42)
	var candidates=[]
	for p in points:
		var lateral=frame.width(p)*side
		var along=frame.depth(p)
		if lateral<wide or lateral>reach or along< -order.radius*.8 or along>order.radius*1.25:continue
		var crossing=maxf(.0,-frame.width(u.pos)*side)
		var cost=p.distance_to(u.pos)+p.distance_to(order.center)-distance
		var value=minf(lateral,order.radius*2.7)*.66-absf(along-.5*order.radius)*.44-cost*.28-crossing*.42
		if not s.sight.clear(p,focus):value+=4.
		if candidates.size()==MAX_CHOICES and value<=candidates[-1][0]:continue
		var idx=0
		while idx<candidates.size() and candidates[idx][0]>=value:idx+=1
		candidates.insert(idx,[value,p])
		if candidates.size()>MAX_CHOICES:candidates.pop_back()
	var direct=s.grid.get_point_path(s.cell(u.pos),s.cell(s.nearest(order.center)))
	var budget=maxf(distance,direct.size()*s.grid.cell_size.x)
	for option in candidates:
		var bend=option[1]
		var score=option[0]
		var via=PackedVector2Array()
		var start=frame.depth(u.pos)
		var span=frame.depth(bend)-start
		var steps=clampi(roundi(span/STRIDE),1,9)
		var last=u.pos
		for n in range(1,steps):
			var target=start+span*n/steps
			var next=Vector2.INF
			var best=INF
			for p in points:
				var w=frame.width(p)*side
				if w<wide*.72 or absf(frame.depth(p)-target)>STRIDE*.54:continue
				if frame.depth(p)<frame.depth(last)+5. or frame.depth(p)>frame.depth(bend)-5.:continue
				var loss=absf(frame.depth(p)-target)+.6*absf(w-absf(frame.width(bend)))+.21*p.distance_to(last)
				if loss<best:
					best=loss
					next=p
			if next.is_finite() and best<STRIDE*1.25:
				via.append(next)
				score+=3.4 if s.sight.clear(last.lerp(next,.5),focus) else 5.
				last=next
			else:score-=3.
		# The last leg must come in from the selected side. Look for a
		# screened turn at the edge of the objective before cutting in.
		via.append(bend)
		var shoulder=Vector2.INF
		var closest=INF
		for p in points:
			var width=side*frame.width(p)
			if width<order.radius*.9 or width>side*frame.width(bend)-6.:continue
			if frame.depth(p)<minf(frame.depth(bend),.0):continue
			var length=p.distance_to(bend)+p.distance_to(order.center)
			if length<closest and length<bend.distance_to(order.center)+STRIDE*.65:
				shoulder=p
				closest=length
		if shoulder.is_finite():
			via.append(shoulder)
			score+=2.
		if via.size()==1 and distance>4.*STRIDE:continue
		# A locally attractive turn can cross another platoon's whole
		# approach or take a wing well behind the line of departure.
		if not frame.front_axis.is_zero_approx():
			var across=frame.front_axis.orthogonal()
			var start_side=(u.pos-order.center).dot(across)
			var reverse=false
			for p in via:
				if (p-u.pos).dot(frame.front_axis)<-order.radius*.45:
					reverse=true
					break
				if absf(start_side)>order.radius and (p-order.center).dot(across)*signf(start_side)<-order.radius*.6:
					reverse=true
					break
			if reverse:continue
		var route=join(s,u.pos,via,s.nearest(order.center))
		if route.is_empty() or route.size()*s.grid.cell_size.x>budget*2.22+STRIDE:continue
		score-=maxf(.0,route.size()*s.grid.cell_size.x-budget)*.12
		if score>result.score:
			result.side=side
			result.bends=via
			result.score=score
	return result

static func install(u,choice:Offer):
	u.mission.wing=choice.side
	u.mission.command.bends=choice.bends
	u.mission.plan_state.turned=false

static func route(s,u,q:Vector2,normal:PackedVector2Array)->PackedVector2Array:
	var order=u.mission
	var frame=order.command
	if order.plan_state.turned or order.contains(u.pos) or u.alive<2:return normal
	var ahead=PackedVector2Array()
	for p in frame.bends:
		if frame.depth(p)>frame.depth(u.pos)+3. and s.valid(p):ahead.append(p)
	if ahead.is_empty():return normal
	var path=join(s,u.pos,ahead,q)
	if path.is_empty() or path.size()>normal.size()*2.4+6:
		order.wing=0
		frame.bends.clear()
		return normal
	return path

# A follower seeks a free intermediate position on the successful side.
# Never require craters or a particular cover type to make the connection.
static func relay(s,u,lead,side:int)->Vector2:
	var frame=u.mission.command
	var shoulder=lead.link.center
	# A scout can reach the far side while most of the squad is still
	# resting in the previous cover. Follow the reported feet in that case.
	if frame.opening:
		for m in lead.people:
			if not s.Coordination.standing(m) or m.helping or m.job:continue
			if frame.width(m.at)*side<0. or frame.depth(m.at)<=frame.depth(shoulder):continue
			if m.at.distance_to(frame.target)<=lead.mission.radius*2.3:shoulder=m.at
	var focus=u.link.other if u.link.other.is_finite() else u.mission.center
	var best=INF
	var pivot=Vector2.INF
	for p in shelters(s,u,focus):
		if side*frame.width(p)<u.mission.radius*.55 or frame.depth(p)<=frame.depth(u.pos)+4.:continue
		if frame.depth(p)>frame.depth(shoulder)+5.:continue
		var cost=p.distance_to(u.pos)+p.distance_to(shoulder)+absf(frame.width(p)-frame.width(shoulder)*.65)
		if cost<best:
			pivot=p
			best=cost
	return pivot

# Compare a lateral bound and a second protected landing before
# abandoning the current axis. Use the feet for reach, the order for
# progress and the reported fire for the exposed side of each wall.
static func turn(s,u,peers,focus:Vector2,covered:bool)->PackedVector2Array:
	var none=PackedVector2Array()
	var task=u.mission
	var plan=task.plan_state
	var at=u.link.center
	var axis=at.direction_to(focus)
	var distance=at.distance_to(task.center)
	if not focus.is_finite() or distance<task.radius+5.:return none
	var frame=task.command
	var outside=task.wing and not plan.turned and absf(frame.width(at))>task.radius*1.55
	var b=s.behavior
	var places=[]
	var first=[]
	var cells={}
	var buffer=s.Coordination.SCREENED_BOUND if covered else s.Coordination.COVER_BUFFER
	for id in b.spots.size():
		var p=b.spots[id]
		if p.distance_squared_to(at)>28.*28. or b.taken.has(id) or b.corner.reserved.has(id):continue
		if not (b.low_cover(id) or b.corner.exits.has(id)) or not b.screens(id,p,focus):continue
		if p.distance_to(focus)<buffer or not s.valid(p):continue
		if outside and frame.width(p)*task.wing<task.radius*.65:continue
		var cell=s.cell(p)
		if cells.has(cell):continue
		cells[cell]=true
		places.append(p)
		var step=p-at
		if step.length_squared()<16. or step.length_squared()>15.*15. or p.distance_squared_to(u.pos)>17.*17.:continue
		if absf(step.cross(axis))<3.2 or p.distance_to(task.center)>distance+4.:continue
		if plan.previous.is_finite() and p.distance_to(plan.previous)<5.:continue
		if not covered and step.dot(axis)>2.5 and s.sight.clear(p,focus):continue
		first.append(p)
	var best=-INF
	var result=none
	for p in first:
		var step=p-at
		var width=step.cross(axis)
		var value=absf(width)*.61-step.length()*.31
		if not s.sight.clear(at.lerp(p,.5),focus):value+=4.
		for peer in peers:
			if peer==u or peer.alive==0:continue
			value-=maxf(.0,13.-p.distance_to(peer.link.center))
			var other=peer.mission.plan_state
			if other.active:value-=maxf(.0,14.-p.distance_to(other.via))*1.5
		for q in places:
			var leg=q-p
			if leg.length_squared()<20. or leg.length_squared()>14.*14.:continue
			# A short sidestep is useful only if it opens a way in.
			var gain=distance-q.distance_to(task.center)
			if gain<4. or p.distance_to(task.center)-q.distance_to(task.center)<1.5:continue
			if (q-at).cross(axis)*signf(width)<2. or step.normalized().dot(leg.normalized())<-.38:continue
			if not covered and leg.dot(axis)>2.5 and s.sight.clear(q,focus):continue
			var score=value+gain*.97-leg.length()*.24
			if score<=best-4.:continue
			if not s.sight.clear(p.lerp(q,.5),focus):score+=4.
			if score<=best:continue
			if not reachable(s,at,p) or not reachable(s,p,q) or not reachable(s,u.pos,p):continue
			best=score
			result=PackedVector2Array([p,q])
	return result

static func reachable(s,a:Vector2,p:Vector2)->bool:
	var walk=s.grid.get_point_path(s.cell(a),s.cell(p))
	if walk.is_empty():return false
	var d=.0
	for i in range(1,walk.size()):d+=walk[i].distance_to(walk[i-1])
	return d<a.distance_to(p)*1.4+3.
