extends RefCounted
## Rear deployment is a starting position, never a protected route.
const DISTANCE=28.
const Advance=preload("res://src/open_advance.gd")

# Map construction only. The margin is measured from the outermost possible
# western edge of defensive fire. No knowledge of these positions goes to AI.
static func western_limit(s)->float:
	var limit=INF
	for u in s.groups[s.defender]:
		if u.kind!=s.Roster.INF:continue
		for m in u.people:
			limit=minf(limit,m.at.x-s.Gear.REACH[m.kit])
	if s.support:
		for c in s.support.posts:
			if c.team==s.attacker:continue
			var reach=s.Gear.REACH[c.unit.people[c.gunner].kit] if c.kind==s.support.HMG else s.support.MORTAR_REACH
			limit=minf(limit,c.at.x-reach)
		for v in s.support.armor:
			if v.team!=s.attacker:limit=minf(limit,v.at.x-s.support.Steel.MAIN_SPAN)
	return limit

# Short staggered files leave the centre of each neighbouring lane open.
# Preserve individual variation, the leader's place and the original frontage.
static func dispersed(m,count:int)->Vector2:
	if count<=2:return m.slot
	var rank=m.number/4
	var column=m.number%4
	return Vector2(3.25-3.25*rank-.81*(column%2)+.45*sin(m.gait),
		(column-1.5)*3.05+.83*(rank%2)+.35*cos(m.gait))

func deploy(s,distance:float):
	var line=floorf(western_limit(s)-distance)
	var lead=-INF
	for u in s.groups[s.attacker]:
		if u.kind==s.Roster.INF:lead=maxf(lead,u.pos.x)
	for u in s.groups[s.attacker]:
		var aid=u.kind==s.Roster.AID
		var stagger=17. if aid else minf(6.,lead-u.pos.x)
		u.pos=s.nearest(Vector2(minf(u.pos.x-distance,line-stagger-(.0 if aid else 3.25)),u.pos.y))
		u.last=u.pos
		u.dest=u.pos
		if aid:s.HOMES[s.attacker]=u.pos
		for m in u.people:
			m.slot=dispersed(m,u.people.size())
			var point=u.pos+m.slot
			point.x=minf(point.x,line)
			m.at=s.nearest(point)
			m.prev=m.at
	if s.support:s.support.set_back(s,line)

func assign(s):
	for u in s.groups[s.attacker]:
		if s.Default.attacking(u):
			u.mission.approach=Advance.new()
	index_trees(s,s.land.trees)

func index_trees(s,points):
	for u in s.groups[s.attacker]:
		if not u.mission or not u.mission.approach:continue
		for point in points:
			var p=Vector2(point[0],point[1])
			if absf(p.y-u.pos.y)<Advance.HORIZON:u.mission.approach.trees.append(p)

# Check the actual opposing riflemen, including detached parties. A rear
# gun crew or a map marker must never trip the line for them. Return only
# a boolean. All shooters still acquire and lay their weapons individually.
func detected(s,alert_observer=false)->bool:
	var scan=s.contact_system
	for u in s.units:
		if u.team==s.attacker or u.kind!=s.Roster.INF or u.aboard or u.waiting:continue
		for m in u.people:
			if not s.Coordination.standing(m) or not m.ammo or m.pressure.pinned:continue
			var eye=s.behavior.Corner.origin(s,m)
			var reach=s.Gear.effective_reach(m)
			if scan.find_infantry(s,u.team,eye,reach,m.identity,null,Vector2.ZERO,m,Callable(),true)>=0:
				if alert_observer:m.next_scan=mini(m.next_scan,s.tick)
				return true
	return s.support!=null and s.support.defended_approach(s)
