extends RefCounted
## Map-space thrown items. The match clock owns the arc, bounces and fuse.
## All lengths and times below are tuned for this board and its animation.
const Road=preload("res://src/roadside.gd")
const Caps=preload("res://src/wall_caps.gd")
const STOCK=2
const NAME=["Mk 2 破片手榴弹","M24 柄式手榴弹"]
const REACH=34.
const MIN_GAP=8.
const RADIUS=5.8
const WINDUP=8
const RECOVER=5
const FUSE=27
const FLOOR=.085
const PULL=16.
const CELL=8.
enum { EARTH, STONE, TIMBER, LEAVES, HOUSE }

class Flight:
	var position:Vector3
	var previous:Vector3
	var velocity:Vector3
	var team:int
	var actor:int
	var born:int
	var due:int
	var expected=Vector2.INF
	var bumps=0
	var last_sound=-1
	var resting=false
	var warned=false
	func flat()->Vector2:
		return Vector2(position.x,position.z)

class Cast:
	var start:int
	var target:int
	var partner:=-1
	var aim:Vector2
	var expected:Vector2

var live:Array[Flight]=[]
var tiles={}
var soil
var squad_after={}
var thrown=[0,0]
var bursts=0
var rebounds=0

func add(r:Rect2,height:float,kind:int,house=null,bottom=-1.):
	# A lintel or a roof blocks a high arc, leaving the opening below it clear.
	var box=AABB(Vector3(r.position.x,bottom,r.position.y),Vector3(r.size.x,height-bottom,r.size.y))
	if house!=null:
		r=Rect2(Vector2(house.bounds.position.x,house.bounds.position.z),Vector2(house.bounds.size.x,house.bounds.size.z))
	var a=Vector2i(((r.position-Vector2.ONE*.1)/CELL).floor())
	var b=Vector2i(((r.end+Vector2.ONE*.1)/CELL).floor())
	for x in range(a.x,b.x+1):
		for z in range(a.y,b.y+1):
			var k=Vector2i(x,z)
			if not tiles.has(k):tiles[k]=[]
			tiles[k].append([box,kind,house])

func index_scene(s):
	if s.land.get("earth",false):soil=s.site
	var tops=s.land.get("tops",{})
	for r in s.blockers:add(r,tops.get(r,s.land.get("roof_height",11.)),HOUSE,s.sight.turned.get(r))
	for site in s.roadside:
		var bounds=Road.footprint(site)
		var base=s.elevation(bounds.get_center())
		add(bounds,base+Road.HEIGHTS[site.z],STONE if Road.hard(site) else TIMBER,null,base-1.)
	for item in s.land.shelter:
		var p=Vector2(item[0],item[1])
		var span=Vector2(item[2],item[3])
		var caps=Caps.TOP.get(Vector2i(p))
		if caps==null:
			add(Rect2(p-span*.5,span),1.26,LEAVES)
			continue
		var axis=0 if span.x>span.y else 1
		var size=span
		size[axis]/=caps.size()
		for i in caps.size():
			var base=p-span*.5
			base[axis]+=size[axis]*i
			add(Rect2(base,size),caps[i],STONE)
	for tree in s.land.trees:
		var foot=Vector2(tree[0],tree[1])
		var base=s.elevation(foot)
		add(Rect2(foot-Vector2.ONE*.31,Vector2.ONE*.62),base+5.,TIMBER,null,base-1.)

# One collider per cap stone, including the taller end posts. Test the
# full segment in each cell so that fast items cannot skip a narrow post.
func obstruction(a:Vector3,b:Vector3):
	var first=null
	var end=b
	var lo=Vector2i((Vector2(minf(a.x,b.x),minf(a.z,b.z))/CELL).floor())
	var hi=Vector2i((Vector2(maxf(a.x,b.x),maxf(a.z,b.z))/CELL).floor())
	for x in range(lo.x,hi.x+1):
		for z in range(lo.y,hi.y+1):
			var local=tiles.get(Vector2i(x,z))
			if local==null:continue
			for item in local:
				var box:AABB=item[0]
				var house=item[2]
				var start=a if house==null else house.inverse*a
				var stop=end if house==null else house.inverse*end
				var hit=box.intersects_segment(start,stop)
				if hit==null:continue
				var normal=Vector3.ZERO
				for axis in 3:
					if absf(hit[axis]-box.position[axis])<.001 and stop[axis]>start[axis]:
						normal[axis]=-1.
						break
					if absf(hit[axis]-box.end[axis])<.001 and stop[axis]<start[axis]:
						normal[axis]=1.
						break
				if normal==Vector3.ZERO:continue
				if house!=null:
					hit=house.world*hit
					normal=house.world.basis*normal
				end=hit
				first=[end,normal,item[1]]
	if soil and minf(a.y,end.y)<soil.RIM:
		var hit=soil.earth_hit(a,end)
		if hit!=null:return [hit[0],hit[1],EARTH]
	return first

func launch(s,u,m,aim:Vector2)->Flight:
	var g=Flight.new()
	g.team=u.team
	g.actor=m.identity
	g.born=s.tick
	g.due=s.tick+FUSE
	var dir=m.at.direction_to(aim)
	var from=m.at+dir*.46-dir.orthogonal()*.25
	var high=lerpf(1.94-.43*m.motion.x,.85,m.motion.y)+s.site.ground(m.at)
	g.position=Vector3(from.x,high,from.y)
	g.previous=g.position
	var length=from.distance_to(aim)
	var hang=1.09+.021*length
	var speed=(aim-from)*.906/hang
	g.velocity=Vector3(speed.x,(FLOOR+s.site.ground(aim)-high)/hang+.5*PULL*hang,speed.y)
	return g

func fly(s,g:Flight,preview=false):
	g.previous=g.position
	if g.resting:return
	var dt=s.STEP/4.
	for step in 4:
		var next=g.position+g.velocity*dt-Vector3.UP*(.5*PULL*dt*dt)
		g.velocity.y-=PULL*dt
		var hit=obstruction(g.position,next)
		if hit==null and next.y<FLOOR:
			var surface=FLOOR+s.site.ground(Vector2(next.x,next.z))
			if next.y<surface:hit=[Vector3(next.x,surface,next.z),Vector3.UP,EARTH]
		if hit==null:
			g.position=next
			continue
		var normal:Vector3=hit[1]
		var material=hit[2]
		g.position=hit[0]+normal*.006
		var speed=-g.velocity.dot(normal)
		var flat=g.velocity+speed*normal
		var rebound=[.24,.39,.29,.12,.36][material]
		g.velocity=flat*(.36 if speed>1. else .87)+normal*speed*rebound
		if normal.y>.9 and g.velocity.y<.83:
			g.velocity.y=.0
			if g.velocity.length_squared()<.045:
				g.velocity=Vector3.ZERO
				g.resting=true
				break
		if speed<1.6:continue
		g.bumps+=1
		if not preview and g.last_sound!=s.tick:
			rebounds+=1
			s.events.append(["bounce",g.flat(),g.position.y,material,speed,g.actor])
			g.last_sound=s.tick

# Trace the blast separately for each person. Shelter only counts if it
# intersects this path, even if a soldier is relying on another wall.
func transmission(s,g:Flight,m)->float:
	if not s.sight.clear(g.flat(),m.at):return .0
	var center=Vector3(m.at.x,lerpf(1.02-.27*m.motion.x,.33,m.motion.y)+s.site.ground(m.at),m.at.y)
	var hit=obstruction(g.position,center)
	if hit==null:return 1.
	return [.0,.11,.31,.67,.0][hit[2]]

func explode(s,g:Flight):
	var affected=blast_area(s,g,RADIUS,1.89)
	bursts+=1
	var material=s.air.surface(s,g.position)
	s.air.burst(s,g.position,0,material)
	s.events.append(["blast",g.flat(),g.position.y,g.team,affected,g.actor,s.tick,material])

# Cover absorbs the current blast before any damaged section is removed.
func blast_area(s,g:Flight,radius:float,power:float)->int:
	var affected=0
	for u in s.units:
		if u.aboard:continue
		for m in u.people:
			if m.lost or m.wounded>0. or m.on_bed:continue
			var ground=s.site.ground(m.at)
			var distance=g.position.distance_to(Vector3(m.at.x,ground+.48,m.at.y))
			if distance>=radius:continue
			var strength=transmission(s,g,m)
			if strength<=0.:continue
			var impact=(1.-smoothstep(.85,radius,distance))*strength
			if impact<.02:continue
			affected+=1
			var amount=power*impact*lerpf(1.,.79,m.motion.y)
			var direction=m.at.direction_to(g.flat())
			var offset=m.at+direction*.19
			var base=lerpf(1.12,.36,m.motion.y)
			var dy=clampf((g.position.y-ground-base)*.12,-.12,.12)
			s.Injury.record(m,Vector4(offset.x,base+dy,offset.y,0.),m.at,base)
			m.notice_origin=g.flat()
			m.notice_until=s.tick+10
			s.apply_pressure(u,m,amount,false,.28+.59*impact,impact>.38,impact,true)
	return affected

func breach(at:Vector2):
	for bucket in tiles.values():
		for j in range(bucket.size()-1,-1,-1):
			var item=bucket[j]
			if item[2]!=null or item[1] not in [TIMBER,EARTH]:continue
			var c=item[0].get_center()
			if Vector2(c.x,c.z).distance_squared_to(at)<.0001:bucket.remove_at(j)

func advance(s):
	for i in range(live.size()-1,-1,-1):
		var g=live[i]
		fly(s,g)
		if s.tick>=g.due:
			explode(s,g)
			live.remove_at(i)
		elif not g.warned and g.due-s.tick<=9 and g.position.y<s.field_level(g.flat())+1.75:
			g.warned=true

func clear_zone(s,u,m,p:Vector2)->bool:
	for friend in s.units:
		if friend.team!=u.team or friend.aboard:continue
		for other in friend.people:
			if other.lost:continue
			if other.at.distance_squared_to(p)<43.:return false
			# Include an ally already travelling into the intended patch.
			var ahead=other.at+(other.at-other.prev).limit_length(.42)*10.
			if ahead.distance_squared_to(p)<34.:return false
			if other==m or not other.cast:continue
			if friend==u or other.cast.expected.distance_squared_to(p)<100.:return false
	for g in live:
		if g.team==u.team and g.expected.distance_squared_to(p)<100.:return false
	return true

func safe_arc(s,u,m,p:Vector2):
	var g=launch(s,u,m,p)
	if obstruction(Vector3(m.at.x,g.position.y,m.at.y),g.position)!=null:return null
	for i in FUSE:
		fly(s,g,true)
		if g.resting:break
	if g.flat().distance_squared_to(p)>12.25 or not s.sight.clear(g.flat(),p):return null
	if not clear_zone(s,u,m,g.flat()):return null
	return g

static func cancel(m,t:int):
	if m.cast==null:return
	m.cast=null
	m.try_cast=t+11+m.identity%6
	m.next_scan=t+1

func able(s,u,m)->bool:
	return u.kind==s.Roster.INF and u.auto and m.grenades>0 and m.refill_left==0 and not m.refilling and m.hide_until<=s.tick and m.spread_until<=s.tick and m.hesitate<=s.tick and m.stagger_until<=s.tick and m.hit_tick+6<=s.tick and m.stride<.16 and m.at.distance_squared_to(m.prev)<.003 and not m.tracking_step and s.contact_system.eligible(u,m)

func consider(s,u,m):
	if u.kind!=s.Roster.INF or m.try_cast>s.tick or m.rival<0 or m.grenades<=0 or squad_after.get(u.id,0)>s.tick:return
	if m.sequence_left>0 and m.sequence_left!=s.Gear.TRAIN[m.kit]:return
	if m.bolt>=0 or s.tick-m.fired<3 or not able(s,u,m):return
	var gap=m.at.distance_squared_to(m.rival_pos)
	if gap<MIN_GAP*MIN_GAP or gap>REACH*REACH:return
	var target=s.contact_system.actors.get(m.rival)
	if target==null or target.lost or target.wounded>0.:return
	var aim=s.contact_system.point(s,u.team,m.rival,m.at)
	if not s.Mind.can_look(s,m,m.at,aim) or not s.contact_system.legal(s,m.at,aim,REACH):return
	if absf(angle_difference(m.heading,m.at.angle_to_point(aim)))>.72:return
	# At very short notice use the gun first. The squad gun normally
	# keeps covering, but a detached gunner can still throw.
	if gap<17.*17. and not target.cover and m.exchanges==0:return
	if m.kit in [s.Roster.SUPPORT,s.Roster.US_SUPPORT] and u.alive>1 and not target.cover:return
	m.try_cast=s.tick+9+m.identity%7
	if not clear_zone(s,u,m,aim):return
	var key=hash(Vector3i(m.identity,m.rival,s.tick))
	var drift=Vector2.from_angle(float(key%359)*.01745)*(.23+.091*((key>>8)%10))
	aim+=drift
	var preview=safe_arc(s,u,m,aim)
	if preview==null:return
	var order=Cast.new()
	order.aim=aim
	order.target=m.rival
	order.expected=preview.flat()
	order.start=s.tick
	m.cast=order
	s.contact_system.release(m,s.tick+WINDUP)
	m.shoulder_until=-1
	m.face=m.at.angle_to_point(aim)

func wind(s,u,m):
	var order=m.cast
	var target=s.contact_system.actors.get(order.target)
	if not able(s,u,m) or target==null or target.lost or target.wounded>0.:
		cancel(m,s.tick)
		return
	if s.tick-order.start<WINDUP:return
	# The throw goes to the observed point. Never home in on a moving
	# actor. Recheck the real release position and all friendly positions.
	var preview=safe_arc(s,u,m,order.aim)
	if m.at.distance_squared_to(m.rival_pos)<MIN_GAP*MIN_GAP or preview==null or absf(angle_difference(m.heading,m.at.angle_to_point(order.aim)))>.24:
		cancel(m,s.tick)
		return
	var g=launch(s,u,m,order.aim)
	g.expected=preview.flat()
	live.append(g)
	m.grenades-=1
	m.threw=s.tick
	m.try_cast=s.tick+156+abs(m.identity*7)%41
	squad_after[u.id]=s.tick+81+(m.identity*5)%27
	thrown[u.team]+=1
	m.cast=null
	m.next_scan=s.tick+RECOVER
	s.events.append(["toss",g.flat(),m.identity,u.team,order.aim,s.tick])
