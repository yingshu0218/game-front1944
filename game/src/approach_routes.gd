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
