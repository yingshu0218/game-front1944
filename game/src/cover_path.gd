extends RefCounted
## The route is a preference, not a reservation. Only a soldier requesting
## a real place can occupy one. All keys and values are local to an order.
var shelters={}
var steps={}
var threat=Vector2.INF
var changed=0

# Reduce the large number of possible positions on a wall to grid cells.
# A cell on the firing side of the wall has no protection from that wall.
func index(s,u,goal:Vector2):
	shelters.clear()
	steps.clear()
	threat=u.link.other
	var b=s.behavior
	for id in b.spots.size():
		var at=b.spots[id]
		var key=s.cell(at)
		if shelters.has(key) or b.taken.has(id):continue
		var focus=threat if threat.is_finite() else goal
		if not b.screens(id,at,focus):continue
		shelters[key]=id

# Refine the *ordered* corridor in short sections. Preserve its bends, the
# lane negotiated with other squads and its last cell. Revert every weight
# before another unit or a medic is allowed to make a query.
func follow(s,u,original:PackedVector2Array,goal:Vector2)->PackedVector2Array:
	if original.size()<3 or not s.Default.attacking(u) or u.kind!=s.Roster.INF:return original
	index(s,u,goal)
	var route=PackedVector2Array([original[0]])
	# Respect the approach given to the squad as it fans out into its
	# initial firing line. Replanning under observation starts at the feet.
	var start=0 if u.link.other.is_finite() or not u.path.is_empty() else mini(7,original.size()-1)
	if start>0:route.append_array(original.slice(1,start+1))
	while start<original.size()-1:
		var finish=mini(start+11,original.size()-1)
		var leg=original.slice(start,finish+1)
		var a=leg[0]
		var z=leg[-1]
		var extended=.0
		for j in range(1,leg.size()):extended+=leg[j].distance_to(leg[j-1])
		if extended>a.distance_to(z)*1.27 and finish-start>=6:
			# Keep the turn at a flank rather than cutting across the front.
			finish=start+int((finish-start)*.5)
			leg=original.slice(start,finish+1)
		var part=refine(s,leg)
		route.append_array(part.slice(1))
		start=finish
	if route!=original:changed+=1
	for j in route.size():steps[s.cell(route[j])]=j
	return route

func refine(s,leg:PackedVector2Array)->PackedVector2Array:
	if leg.size()<4:return leg
	var band={}
	for p in leg:
		var k=s.cell(p)
		for dx in range(-4,5):
			for dy in range(-4,5):
				var key=k+Vector2i(dx,dy)
				var d=dx*dx+dy*dy
				if d<=16 and d<band.get(key,17):band[key]=d
	var original={}
	for key in band:
		if not s.grid.region.has_point(key) or s.grid.is_point_solid(key):continue
		var cost=.0 if shelters.has(key) else .93
		if cost>0.:
			for delta in [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP]:
				if shelters.has(key+delta):
					cost=.38
					break
			if threat.is_finite() and s.sight.clear(s.world(key),threat):cost+=.53
		original[key]=s.grid.get_point_weight_scale(key)
		s.grid.set_point_weight_scale(key,original[key]+cost+band[key]*.09)
	var path=s.grid.get_point_path(s.cell(leg[0]),s.cell(leg[-1]))
	for key in original:s.grid.set_point_weight_scale(key,original[key])
	if path.is_empty() or path.size()>leg.size()+3:return leg
	for p in path:
		if band.get(s.cell(p),17)>13:return leg
	return path

# Prefer a chain with another protected stop beyond this one. A good
# endpoint is still useful if it is the last cover before the objective.
func continuation(s,p:Vector2,forward:Vector2)->float:
	if steps.is_empty():return .0
	var here=s.cell(p)
	var result=.0 if steps.has(here) else .74
	var side=forward.orthogonal()*3.5
	for d in [6.,10.]:
		var next=p+forward*d
		for test in [next,next+side,next-side]:
			var key=s.cell(test)
			if shelters.has(key) and not s.behavior.taken.has(shelters[key]):return result-1.45
	return result

# Try the actual navigation grid only for promising blocked approaches.
# Reject lengthy excursions, occupied endpoints and paths clipping a wall.
static func around(s,from:Vector2,p:Vector2)->PackedVector2Array:
	var none=PackedVector2Array()
	var path=s.grid.get_point_path(s.cell(from),s.cell(p))
	if path.size()<3 or path.size()>11:return none
	var via=PackedVector2Array()
	var prev=from
	var length=.0
	var next=1
	while next<path.size():
		var j=path.size()-1
		var end=p
		while j>=next:
			end=p if j==path.size()-1 else path[j]
			if s.sight.clear(prev,end) and s.valid(prev.lerp(end,.25)) and s.valid(prev.lerp(end,.5)) and s.valid(prev.lerp(end,.75)):break
			j-=1
		if j<next:return none
		length+=prev.distance_to(end)
		if length>minf(18.,from.distance_to(p)+5.2):return none
		via.append(end)
		prev=end
		next=j+1
	return via if via.size()>=2 else none
