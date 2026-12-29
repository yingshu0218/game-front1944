extends RefCounted
## West of Saint-Mi. Each section describes the position of its parapet,
## its north/south length and the depth of the fighting bay behind it.
## The same data drives terrain, collision, cover slots and deployment.
const Footing=preload("res://src/footing.gd")
const TITLE="圣弥村"
const TARGET="村口"
const SECTIONS=[
	Vector4(-32,-17,7.8,.52),Vector4(-30,-10.3,5.7,0),Vector4(-28,-22.25,6.4,.52),
	Vector4(-8,-3.8,5.7,0),Vector4(-8,3.8,5.7,0),Vector4(-2,0,7.4,.52),
	Vector4(-32,23,7.4,.52),Vector4(-30,16.85,5.5,0),Vector4(-26,28.5,6.6,.52)
]
const SECTORS=[Vector2(-28.75,-16.55),Vector2(-5.,0.),Vector2(-27.,22.9)]
const ATTACK=[Vector2(-98,-24),Vector2(-94,0),Vector2(-98,30),Vector2(-110,0)]
const REAR=Vector2(9,0)
const WIDTH=.48
const STAND=1.31
const DEPTH=2.78
const EDGE=.47
const END=1.08
const TOP=1.22
const TRENCH="战壕"
const BAGS="沙袋"
# Slot codes are local to a squad. The central gun position faces the
# approach. The other two groups occupy the offsets, not one centre point.
const DETAIL=[[2,3,5, 1,0,6, 7,4,8],[3,2,5, 6,1,8, 7,0,4],[3,2,5, 1,0,6, 7,4,8]]

static func wall(row:Vector4)->Rect2:
	return Rect2(row.x-WIDTH,row.y-row.z*.5,2.*WIDTH,row.z)

static func cut(row:Vector4)->Rect2:
	return Rect2(row.x+.28,row.y-row.z*.5-.31,DEPTH,row.z+.62)

static func ground(p:Vector2)->float:
	if p.x< -32. or p.x>1.2 or absf(p.y)>33.:return .0
	return height_at(p,SECTIONS)

static func height_at(p:Vector2,sections:Array)->float:
	for row in sections:
		if row.w<=0. or p.x<row.x+.28 or p.x>=row.x+.28+DEPTH:continue
		var offset=p.x-row.x-.28
		var along=row.z*.5+.31-absf(p.y-row.y)
		if along>.0:return -row.w*minf(1.,minf(along/END,minf(offset,DEPTH-offset)/EDGE))
	return .0

# Shared with the sandbag mesh. Each successive course narrows and
# recedes slightly, leaving the blocking footprint unchanged.
static func bag_width(course:int)->float:
	return .98-.046*course

static func bag_offset(course:int)->float:
	return -.015*course

static func index_scene(s,centers):
	for i in s.site.SECTIONS.size():
		var r=s.site.SECTIONS[i]
		var gun_bay=i in s.land.get("bunkers",[])
		var boundary=wall(r)
		s._mark(boundary.grow(1.92),false)
		s._mark(boundary.grow(.26),true)
		var p=boundary.get_center()
		var cap=s.walls.add(p,boundary.size,WIDTH,[TOP-r.w],not gun_bay)
		cap.base=s.elevation(p)
		var course=2 if r.w>0. else 4
		if not gun_bay:
			cap.cap_inset=WIDTH-.5*bag_width(course)
			cap.cap_shift=bag_offset(course)
		centers[p]=cap
		s.grenades.add(boundary,cap.base+TOP-r.w,s.Grenades.STONE if gun_bay else s.Grenades.EARTH)

static func seats(s,b,unique):
	# Three starting works per platoon sector. The remaining trenches
	# and parapets are available to troops of either side during play.
	for i in s.site.SECTIONS.size():
		var r=s.site.SECTIONS[i]
		var boundary=wall(r)
		var label=TRENCH if r.w>0. else BAGS
		if i in s.land.get("bunkers",[]):label="机枪碉堡"
		b.add_front(s,Vector2(r.x+STAND,r.y),Vector2.RIGHT,label,boundary,unique,i<s.site.SECTORS.size()*3)
		b.add_front(s,Vector2(r.x-STAND,r.y),Vector2.LEFT,BAGS,boundary,unique)

static func deploy(s,u):
	s.set_objective([u],s.site.SECTORS[u.lane],u.team,false,true)
	u.mission.radius=s.land.get("guard_radius",u.mission.radius)
	u.mission.guard_name=["北侧",s.site.TARGET,"南侧"][u.lane]
	u.mission.title=u.mission.guard_name+"防线"
	var deployment=DETAIL[u.lane]
	if u.lane*3 in s.land.get("bunkers",[]):deployment=[3,2,5,1,0,6,7,4,8]
	for n in 9:
		var m=u.people[deployment[n]]
		var id=s.behavior.garrison[u.lane*9+n]
		var p=s.behavior.spots[id]
		assert(u.mission.contains(p) and not s.behavior.taken.has(id))
		m.at=p
		m.prev=p
		s.behavior.occupy(m,id,p)
		m.settled=true
		m.barrier=1
		m.cover=true
		m.shelter_focus=p+Vector2.LEFT*45.
		m.best_gap=.0
		m.seat_until=48
		m.rest_until=1+(m.identity*3)%7
		m.motion.x=1.
		m.previous_pose=m.motion
		m.shelter_pose.x=1.
		m.was_shelter=m.shelter_pose
		m.wall_step=Vector4(1.,Footing.leading_side(m.step_cycle),m.heading,m.heading)
		m.was_wall_step=m.wall_step
	u.mission.observe(s,u)
	u.state=u.mission.stage

static func terrain()->Dictionary:
	var data=JSON.parse_string(FileAccess.get_file_as_string("res://assets/land.json"))
	data.roadside=preload("res://src/roadside.gd").SECTIONS+[
		Vector3i(-44,15,2),Vector3i(39,7,2),
		Vector3i(-55,-24,3),Vector3i(-54,-28,3),
		# Gaps at field entrances, split rails and stacked cordwood.
		Vector3i(-289,-28,3),Vector3i(-288,-24,3),Vector3i(-279,4,1),
		Vector3i(-285,31,3),Vector3i(-286,35,3),Vector3i(-263,-6,3),
		Vector3i(-260,-19,1),Vector3i(-249,23,3),Vector3i(-249,19,3),
		Vector3i(-229,-26,1),Vector3i(-226,-21,3),Vector3i(-225,7,3),
		Vector3i(-224,3,3),Vector3i(-232,31,1),Vector3i(-201,-12,3),
		Vector3i(-200,-8,3),Vector3i(-196,21,1),Vector3i(-180,-34,1),
		Vector3i(-168,3,3),Vector3i(-167,7,3),Vector3i(-158,30,3)]
	data.support=[[Vector2(-81,-7),Vector2(-105,12),Vector2(-110,0),Vector2(-36,0)],
		[Vector2(-5,-1),Vector2(44,17),Vector2(47,0),Vector2(8,0)]]
	return data
