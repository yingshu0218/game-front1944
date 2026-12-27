extends SceneTree
## Geometry probes exercise the normal cover planner and the existing encounter.
const Sim=preload("res://src/simulation.gd")
const Behavior=preload("res://src/behavior.gd")
const Front=Behavior.Front
const P=Vector2(-40.,-96.)

func check_face(b,f):
	for i in f.occupied:
		var a=f.occupied[i]
		assert(b.taken.has(i) and b.windows[i].front==f)
		assert(b.spots[i].distance_to(f.center+f.along*a.x)<.0001)
		assert(absf(a.x)+a.y+Front.EDGE<=f.half+.0001)
		for j in f.occupied:
			if j>=i:continue
			var other=f.occupied[j]
			assert(absf(a.x-other.x)>=a.y+other.y+Front.CLEARANCE-.0001)

func trial(s,length:float,prone:bool,normal:Vector2):
	var b=Behavior.new()
	s.behavior=b
	var point=P-normal*5.
	var size=Vector2(.7,length) if normal.x else Vector2(length,.7)
	var r=Rect2(point-normal*1.2-size*.5,size)
	b.add_front(s,point,normal,"石墙旁",r,{})
	b.corner.index_slots(b)
	var f=b.windows[0].front
	for u in s.units:
		u.contact=true
		for m in u.people:
			m.at=P
			m.prev=P
			m.aim_at=P-normal*60.
			m.motion.y=float(prone)
	s.spacing.prepare(s)
	var old=b.spots.duplicate()
	var saved={}
	var booked=[]
	for i in 10:
		var u=s.units[i%2]
		var m=u.people[i/2]
		# Measure the physical limit under incoming fire. Routine posts
		# deliberately reserve more room than this emergency capacity.
		var offer=b.Offer.new()
		b.find_cover(s,u,m,m.at,false,m.aim_at,false,b.NORMAL,offer)
		var preview=offer.point
		assert(m.seat<0 and b.taken.size()==booked.size())
		var success=b.choose(s,u,m,m.at,false,m.aim_at)
		assert(success==preview.is_finite())
		if not success:continue
		assert(b.spots[m.seat]==preview and b.faces(m,m.shelter_focus))
		assert(is_equal_approx(f.occupied[m.seat].y,m.collision_radius()))
		saved[m]=preview
		booked.append(m)
		check_face(b,f)
	for m in booked:assert(saved[m]==b.spots[m.seat])
	var count=booked.size()
	if not prone and count>0:
		var first=booked[0]
		if length==1.08:
			assert(not b.fit_posture(s,first,true))
			assert(first.cover_radius==first.collision_radius())
		if length==4.15:
			for peer in booked:
				if peer!=first:b.release(peer)
			assert(b.fit_posture(s,first,true))
			assert(first.cover_radius==first.collision_radius(true))
			first.motion.y=1.
			assert(b.fit_posture(s,first,false) and first.cover_radius==first.collision_radius(true))
			first.motion.y=.0
			assert(b.fit_posture(s,first,false) and first.cover_radius==first.collision_radius())
			assert(saved[first]==b.spots[first.seat])
			check_face(b,f)
			b.release(first)
			assert(b.taken.is_empty() and f.occupied.is_empty() and b.spots==old)
			return count
	if count>1:
		# Free an interior reservation while the other squad is still
		# walking. The same actor can reclaim it without moving anybody.
		var m=booked[1]
		var vacant=m.seat
		b.release(m)
		assert(not b.taken.has(vacant) and not f.occupied.has(vacant))
		assert(b.choose(s,s.units[1],m,m.at,false,P-normal*60.))
		check_face(b,f)
		for peer in booked:
			if peer!=m:assert(saved[peer]==b.spots[peer.seat])
	for m in booked:b.release(m)
	assert(b.taken.is_empty() and f.occupied.is_empty() and b.spots==old)
	return count

func geometry():
	var s=Sim.new()
	for lane in 2:
		var u=s.spawn(0,0,P,lane)
		u.people.resize(5)
	s.refresh_numbers()
	for normal in [Vector2.LEFT,Vector2.UP]:
		var capacities=[]
		for length in [.78,1.08,1.9,4.15,6.6]:
			capacities.append(trial(s,length,false,normal))
		var prone=trial(s,4.15,true,normal)
		print("Front ",normal," lengths [.78,1.08,1.9,4.15,6.6] ",capacities,", prone at 4.15 ",prone)
		assert(capacities[0]==0 and capacities[1]==1 and capacities[2]==2)
		assert(capacities[3]==4 and capacities[4]>4 and prone==3)
	var b=Behavior.new()
	s.behavior=b
	var point=P+Vector2.RIGHT*4.
	b.add_front(s,point,Vector2.LEFT,"石墙旁",Rect2(point+Vector2(.85,-2.5),Vector2(.7,5.)),{})
	b.corner.index_slots(b)
	var m=s.units[0].people[0]
	# Isolate the approach from the second squad's spacing preference.
	for peer in s.units[1].people:peer.at=P-Vector2.RIGHT*20.
	m.motion.y=.0
	m.aim_at=P+Vector2.RIGHT*45.
	s.spacing.prepare(s)
	m.at=P+Vector2.DOWN*.026
	var a=b.preview(s,s.units[0],m,m.at)
	m.at.y+=.04
	var next=b.preview(s,s.units[0],m,m.at)
	assert(a.is_finite() and absf(next.y-a.y-.04)<.0001)
	m.at=P+Vector2.DOWN*2.35
	m.aim_at=P+Vector2(45.,36.)
	assert(b.choose(s,s.units[0],m,m.at))
	var p=b.spots[m.seat]
	for side in [-1.,1.]:
		assert(b.screens(m.seat,p+Vector2.DOWN*side*m.collision_radius(),m.shelter_focus))
	b.release(m)
	m.aim_at=P+Vector2.LEFT*45.
	assert(not b.choose(s,s.units[0],m,m.at))
	print("Continuous placement, mixed squads, release, shoulders and back face PASS")

# A platoon crossing the open fields might never reach the village.
# Exercise the actual indexed garden wall independently of which route
# that platoon takes, with two adjacent reservations on the same face.
func garden():
	var s=Sim.new()
	var b=s.behavior
	var u=s.spawn(0,0,Vector2(-46.,-9.),0)
	u.people.resize(2)
	s.refresh_numbers()
	u.contact=true
	var point=Vector2(-44.,-9.)
	var focus=point+Vector2.RIGHT*32.
	for i in 2:
		var m=u.people[i]
		m.at=point+Vector2(-2.3,-.82+1.64*i)
		m.prev=m.at
		m.aim_at=focus
	s.spacing.prepare(s)
	for m in u.people:
		assert(b.choose(s,u,m,m.at,false,focus))
		assert(b.source[m.seat]=="石墙旁" and s.walls.by_slot[m.seat].at==point)
	var f=b.windows[u.people[0].seat].front
	assert(f==b.windows[u.people[1].seat].front and f.occupied.size()==2)
	check_face(b,f)
	print("Two shared reservations at a real garden wall PASS")

func encounter():
	var s=Sim.new()
	s.start(194410)
	var b=s.behavior
	var peak=0
	var seen={}
	# Check every occupied frontage, including the surviving hedges
	# and the garrison, for at least 46 ticks after the first arrival.
	var arrived=-1
	for tick in 1000:
		s.step()
		s.events.clear()
		var groups={}
		var occupied={}
		for u in s.units:
			for m in u.people:
				if not b.windows.has(m.seat):continue
				var f=b.windows[m.seat].front
				assert(not occupied.has(m.seat) and f.occupied.has(m.seat))
				occupied[m.seat]=true
				if not groups.has(f):
					groups[f]=[]
					check_face(b,f)
				if not m.settled:continue
				for peer in groups[f]:
					assert(peer.at.distance_to(m.at)>=peer.collision_radius()+m.collision_radius()-.001)
				groups[f].append(m)
				if s.walls.by_slot.has(m.seat):
					if arrived<0:arrived=tick
					assert(f.occupied.has(m.seat) and s.walls.by_slot[m.seat]!=null)
					peak=maxi(peak,groups[f].size())
					seen[m]=true
		for face in groups:
			for i in face.occupied:assert(occupied.has(i))
		if arrived>=0 and tick-arrived>=46 and seen.size()>=2:break
	print("Real village encounter, ",seen.size()," soldiers, peak settled on one cover face ",peak)
	# check_face verifies each body's actual clearance for the full
	# frontage. A long trench may hold more people than a garden wall.
	assert(seen.size()>=2 and peak>=1)
	print("Shared cover PASS")

func outline(r:Rect2,yaw=.0):
	var mid=r.get_center()
	var points=PackedVector2Array()
	for x in [r.position.x,r.end.x]:
		for z in [r.position.y,r.end.y]:
			points.append(mid+(Vector2(x,z)-mid).rotated(yaw))
	return Geometry2D.convex_hull(points)

func layout():
	for scene in [Sim.VILLAGE,Sim.RIDGE,Sim.COAST]:
		var s=Sim.new(scene)
		for site in s.roadside:
			var at=Vector2(site.x,site.y)
			var bounds=Rect2(at-Sim.Road.SIZE*.5,Sim.Road.SIZE)
			assert(not s.walls.room_for_feet(at))
			var face=outline(bounds)
			for r in s.blockers:
				assert(Geometry2D.intersect_polygons(face,outline(r,s.sight.angle(r))).is_empty())
			for row in s.site.SECTIONS:
				assert(not s.Works.wall(row).intersects(bounds))
			for item in s.land.shelter:
				var size=Vector2(item[2],item[3])
				assert(not bounds.intersects(Rect2(Vector2(item[0],item[1])-size*.5,size)))
		print(s.site.TITLE," closed footprints without overlap ",s.roadside.size()," PASS")

func _initialize():
	layout()
	geometry()
	garden()
	encounter()
	quit()
