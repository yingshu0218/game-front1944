extends RefCounted
## The published battle starts with a march to the existing line of departure.
## Only waypoints and offsets belong to this phase. The same soldiers, feet,
## equipment and simulation clock continue into the attack.
const DISTANCE=28.
const PACE=1.48
const FINAL_PACE=1.29
const DEPLOY=15.
var remaining=.0
var files={}
var lines={}
var trees={}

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

func index_trees(s,points):
	for u in s.groups[s.Roster.US]:
		var lane=trees[u.id]
		for point in points:
			var p=Vector2(point[0],point[1])
			if p.x>=u.pos.x-7. and p.x<=u.dest.x+7. and absf(p.y-u.pos.y)<11.:
				lane.append(p)

func deploy(s,distance:float):
	for u in s.groups[s.Roster.US]:
		var behind=Vector2.from_angle(u.facing)*distance
		u.dest=u.pos
		u.pos=s.nearest(u.dest-behind)
		u.last=u.pos
		u.path=PackedVector2Array([u.dest])
		u.order="随队行军" if u.kind==s.Roster.AID else "低姿接近"
		u.state=u.order
		remaining=maxf(remaining,u.pos.distance_to(u.dest))
		trees[u.id]=[]
		var room=clear_width(s,u)
		var half=minf(5.65,(room.y-room.x)*.5)
		var center=clampf(.0,room.x+half,room.y-half)
		for m in u.people:
			var offset=column(m,u.people.size()).rotated(u.facing)
			offset.y=clampf(offset.y,room.x,room.y)
			files[m.identity]=offset
			var line=m.slot.rotated(u.facing)
			if u.kind==s.Roster.INF:
				line.x*=1.24
				line.y=center+clampf(line.y*.25,-1.,1.)*half
			lines[m.identity]=line
			m.at=s.nearest(u.pos+offset)
			m.prev=m.at
			# The last pair steps off a little after the first.
			m.start_at=1+u.lane+clampi(roundi((5.-offset.x)*.42),0,4)
	index_trees(s,s.land.trees)

func advance(s):
	remaining=.0
	for u in s.groups[s.Roster.US]:
		u.last=u.pos
		if s.tick>u.lane:
			var pace=lerpf(FINAL_PACE,PACE,smoothstep(1.,DEPLOY,u.pos.distance_to(u.dest)))
			u.pos=u.pos.move_toward(u.dest,pace*s.STEP)
		remaining=maxf(remaining,u.pos.distance_to(u.dest))
		if u.kind==s.Roster.INF and u.pos.distance_to(u.dest)<DEPLOY:u.state="展开队形"

func point(u,m)->Vector2:
	var gap=u.pos.distance_to(u.dest)
	var spread=1.-smoothstep(1.,DEPLOY,gap)
	var offset=files[m.identity].lerp(lines[m.identity],spread)
	# A small change in stride relative to the man in front disappears
	# as the files open up. Do not draw from the combat RNG.
	var phase=m.identity*2.41+gap*(.53+.025*(m.identity%7))
	var pace=.14*sin(phase)*smoothstep(DEPLOY-2.,DEPLOY+3.,gap)
	var p=u.pos+offset+Vector2.from_angle(u.facing)*pace
	# A short lateral step around an isolated trunk. Keep the same side
	# as the previous step while the soldier is passing it.
	for tree in trees[u.id]:
		var d=p-tree
		if absf(d.x)>=2.2 or absf(d.y)>1.:continue
		var side=1. if m.at.y>=tree.y else -1.
		var margin=.92*(1.-smoothstep(.65,2.2,absf(d.x)))
		if d.y*side<margin:p.y=tree.y+side*margin
	# The two files can converge beside a trunk as they open out.
	# Respect the previous step of the man in front, irrespective of
	# the iteration order. Release the space when he turns off the lane.
	var forward=Vector2.from_angle(u.facing)
	for peer in u.people:
		if peer==m or peer.lost:continue
		var feet=peer.prev if peer.number<m.number else peer.at
		var along=(feet-m.at).dot(forward)
		if along<=.01 or along>1.48:continue
		var across=absf((feet-p).cross(forward))
		if across>=1.06:continue
		var space=sqrt(1.06**2-across*across)
		var advance=(p-m.at).dot(forward)
		p-=forward*maxf(.0,advance-maxf(.0,along-space))
	return p

func finish(s):
	for u in s.groups[s.Roster.US]:
		u.path.clear()
		u.dest=u.pos
		u.order="驻守"
		u.state=u.order
		for m in u.people:m.start_at=0
	# A sentry has not used up his cover reservation or scan interval
	# during deployment. Stagger first scans on both sides as usual.
	for u in s.units:
		for m in u.people:
			m.next_scan+=s.tick
			m.recheck+=s.tick
			if m.settled:
				m.seat_until+=s.tick
				m.rest_until+=s.tick
