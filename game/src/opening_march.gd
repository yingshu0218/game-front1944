extends RefCounted
## Rear deployment is a starting position, never a protected route.
const DISTANCE=28.
const Advance=preload("res://src/open_advance.gd")

static func column(m,count:int)->Vector2:
	# Keep each half on its own side of the road. The front rank and
	# outer files emerge first so that nobody has to cross the other file.
	if count<=2:return m.slot
	var width=ceili(count*.5)
	var row=m.number%width
	var rank=mini(row,width-1-row)
	if m.number<width:rank+=ceili(width*.5)
	var lateral=signf(m.slot.y)*(1.14+.14*absf(m.slot.y))
	return Vector2(((width-1)*.5-rank)*1.86+.16*sin(m.gait),lateral)

# A hedge running along a route limits the whole file. Spread into the
# available space on the other side, preserving the order of the men.
static func clear_width(s,u)->Vector2:
	var available=Vector2(-10.,10.)
	for item in s.land.shelter:
		var size=Vector2(item[2],item[3])
		var hedge=Rect2(Vector2(item[0],item[1])-size*.5,size).grow(.95)
		if hedge.end.x<u.pos.x-5. or hedge.position.x>u.dest.x+5.:continue
		var lo=hedge.position.y-u.pos.y
		var hi=hedge.end.y-u.pos.y
		if hi<.0:available.x=maxf(available.x,hi)
		elif lo>.0:available.y=minf(available.y,lo)
	return available

func deploy(s,distance:float):
	for u in s.groups[s.Roster.US]:
		u.pos=s.nearest(u.pos-Vector2.from_angle(u.facing)*distance)
		u.last=u.pos
		var room=clear_width(s,u)
		u.dest=u.pos
		for m in u.people:
			var offset=column(m,u.people.size()).rotated(u.facing)
			offset.y=clampf(offset.y,room.x,room.y)
			m.at=s.nearest(u.pos+offset)
			m.prev=m.at

func assign(s):
	for u in s.groups[s.Roster.US]:
		if s.Default.attacking(u):
			u.mission.approach=Advance.new()
	index_trees(s,s.land.trees)

func index_trees(s,points):
	for u in s.groups[s.Roster.US]:
		if not u.mission or not u.mission.approach:continue
		for point in points:
			var p=Vector2(point[0],point[1])
			if p.distance_squared_to(u.pos)<Advance.HORIZON**2:u.mission.approach.trees.append(p)

# Check the actual opposing riflemen, including detached parties. A rear
# gun crew or a map marker must never trip the line for them. Return only
# a boolean. All shooters still acquire and lay their weapons individually.
func detected(s,alert_observer=false)->bool:
	var scan=s.contact_system
	for u in s.units:
		if u.team==s.Roster.US or u.kind!=s.Roster.INF or u.aboard or u.waiting:continue
		for m in u.people:
			if not s.Coordination.standing(m) or not m.ammo or m.pressure.pinned:continue
			var eye=s.behavior.Corner.origin(s,m)
			var reach=s.Gear.effective_reach(m)
			if scan.find_infantry(s,u.team,eye,reach,m.identity,null,Vector2.ZERO,m,Callable(),true)>=0:
				if alert_observer:m.next_scan=mini(m.next_scan,s.tick)
				return true
	return s.support!=null and s.support.defended_approach(s)
