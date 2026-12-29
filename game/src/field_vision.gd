extends RefCounted
## The presentation receives confirmed contacts. The AI never reads a team
## texture, a spectator selection, or the other team's explored ground.
const Mind=preload("res://src/field_mind.gd")
const Bounds=preload("res://src/field_bounds.gd")
const OFFSET=-Bounds.LOW
const SIZE=Bounds.SIZE
const REMEMBERED=Color(.43,.43,.43)
const RECT=Rect2i(Vector2i.ZERO,SIZE)
var active:=false
var fog:=true
var enabled:bool:
	get:return active and fog
var team:=-1
var observer_id:=-1
var squad_id:=-1
var contacts:={}
var count:=0
var count_at_post:=0
var eyes:=[]
var sides:=[]
var tick:=-1
var selected:=[]
var outline:=false
var revision:=-1
var generation:=0
var displayed:=-1
var rendered:=-1

class View:
	var history=Image.create_empty(SIZE.x,SIZE.y,false,Image.FORMAT_L8)
	var squad:=-1
	var at=Vector2.INF
	var heading:=.0
	var radius:=.0
	var far_cos:=.0
	var near_cos:=.0
	var strips:Array[Rect2i]=[]
	var seen:=-1
	var screen:=-1

class ArmySight:
	var history=Image.create_empty(SIZE.x,SIZE.y,false,Image.FORMAT_L8)
	var current=Image.create_empty(SIZE.x,SIZE.y,false,Image.FORMAT_L8)
	var views:={}
	var refresh:=-1

func reset():
	active=false
	team=-1
	observer_id=-1
	squad_id=-1
	sides=[ArmySight.new(),ArmySight.new()]
	contacts.clear()
	eyes.clear()
	selected.clear()
	tick=-1
	revision=-1
	count=0
	count_at_post=0
	outline=false
	generation+=1
	displayed=-1
	rendered=-1

# Convert a clipped visibility polygon to spans, never a full grid scan
# per observer. Each edge crosses a given pixel-centre row at most once.
static func spans(poly:PackedVector2Array)->Array[Rect2i]:
	var result:Array[Rect2i]=[]
	if poly.size()<3:return result
	var rows={}
	var prev=poly[-1]+OFFSET
	for v in poly:
		var next=v+OFFSET
		var lo=prev if prev.y<next.y else next
		var hi=next if prev.y<next.y else prev
		var start=maxi(0,ceili(lo.y-.5))
		var end=mini(SIZE.y,ceili(hi.y-.5))
		if end>start:
			var step=(hi.x-lo.x)/(hi.y-lo.y)
			var x=lo.x+step*(start+.5-lo.y)
			for y in range(start,end):
				if not rows.has(y):rows[y]=[]
				rows[y].append(clampi(ceili(x-.5),0,SIZE.x))
				x+=step
		prev=next
	for y in rows:
		var xs=rows[y]
		xs.sort()
		for i in range(1,xs.size(),2):
			if xs[i]>xs[i-1]:result.append(Rect2i(xs[i-1],y,xs[i]-xs[i-1],1))
	return result

static func observer(s,u,m)->bool:
	return not u.aboard and s.Coordination.standing(m) and not m.dragged

# Scoping also invalidates a paused frame. The camera changes only
# presentation, never the evidence held by the simulation.
func limit_to(actor:int,unit:int)->bool:
	if sides.is_empty():reset()
	if observer_id==actor and squad_id==unit:return false
	observer_id=actor
	squad_id=unit
	generation+=1
	tick=-1
	return true

func belongs(id:int,unit:int)->bool:
	if observer_id>=0:return id==observer_id
	return squad_id<0 or squad_id==unit

# Track exploration for both armies even if the player changes sides.
# Spread ray work over ticks and reuse the footprint of a still lookout.
func terrain(s,force:bool):
	var changed=[false,false]
	for u in s.units:
		var side:ArmySight=sides[u.team]
		for m in u.people:
			if not observer(s,u,m):continue
			var v:View=side.views.get(m.identity)
			if not v:
				v=View.new()
				side.views[m.identity]=v
			v.seen=s.tick
			if v.squad!=u.id:
				v.squad=u.id
				changed[u.team]=true
			var screen=s.behavior.Corner.blind_post(m)
			var changed_pose=v.screen!=screen
			var immediate=observer_id==m.identity and team==u.team
			if not force and not changed_pose and not immediate and v.at.is_finite() and (s.tick+m.identity)%5!=0:continue
			var p=s.behavior.Corner.origin(s,m)
			var r=Mind.radius(m)
			var outer=Mind.cone(m,false)
			var inner=Mind.cone(m,true)
			if not force and not changed_pose and s.sight.smoke.is_empty() and v.at.distance_squared_to(p)<(.01 if immediate else .33) and absf(angle_difference(v.heading,m.heading))<.045 and absf(r-v.radius)<2. and outer==v.far_cos and inner==v.near_cos:continue
			v.at=p
			v.radius=r
			v.far_cos=outer
			v.near_cos=inner
			v.heading=m.heading
			v.screen=screen
			var rays=s.sight.fan(p,r,m.heading,outer,inner)
			# Rebuild immediately on a duck or peek. Keep a sliver of
			# foreground visible at the feet, without erasing exploration.
			if screen>=0:
				for i in rays.size():
					if s.behavior.Corner.screened(s,m,rays[i]):
						rays[i]=p.move_toward(rays[i],.72)
			v.strips=spans(rays)
			for span in v.strips:
				side.history.fill_rect(span,REMEMBERED)
				v.history.fill_rect(span,REMEMBERED)
			changed[u.team]=true
	for t in 2:
		var side:ArmySight=sides[t]
		for id in side.views.keys():
			if side.views[id].seen!=s.tick:
				side.views.erase(id)
				changed[t]=true
		if changed[t]:side.refresh=s.tick
	if changed[team] or force:generation+=1

# No reliance on the lower-resolution mask for visibility of a person.
# Recheck eye, real silhouette and house occlusion on each simulation
# tick, including when a target ducks out of a window or behind a wall.
func visible_at(s,p:Vector2,target=null)->bool:
	return not enabled or in_sight(s,p,target)

func in_sight(s,p:Vector2,target=null)->bool:
	for eye in eyes:
		var delta=p-eye[1]
		if delta.length_squared()>eye[2]*eye[2]:continue
		if not Mind.can_look(s,eye[0],eye[1],p,eye[2]):continue
		if target and s.behavior.Corner.screened(s,target,eye[1]):continue
		if s.sight.observed(eye[1],p):return true
	return false

func sees(side:int,m)->bool:
	return not enabled or team==side or contacts.has(m.identity)

# A friend's tracer and impact particles must not paint a hidden target.
# Sounds are mixed independently and convey no contact to the renderer.
func show_shot(s,event)->bool:
	if not enabled:return true
	var actor=s.contact_system.actors.get(event[9])
	if not actor:return false
	var side=s.contact_system.owners[event[9]].team
	if side!=team:return contacts.has(actor.identity)
	if event[10]>=0 and not contacts.has(event[10]):return false
	return observer_id<0 and squad_id<0 or belongs(actor.identity,s.contact_system.owners[event[9]].id) or visible_at(s,event[1])

func update(s,perspective:int,force:bool=false):
	if sides.is_empty():reset()
	if not force and active and team==perspective and tick==s.tick and revision==s.sight.revision:return
	force=force or not active or team!=perspective or revision!=s.sight.revision
	team=perspective
	revision=s.sight.revision
	active=s.winner<0
	if not active:return
	tick=s.tick
	contacts.clear()
	count=0
	count_at_post=0
	eyes.clear()
	for u in s.units:
		if u.team!=team:continue
		for m in u.people:
			if belongs(m.identity,u.id) and observer(s,u,m):eyes.append([m,s.behavior.Corner.origin(s,m),Mind.radius(m)])
	for u in s.units:
		if u.team==team or u.aboard:continue
		for m in u.people:
			if not in_sight(s,s.behavior.Corner.origin(s,m),m):continue
			contacts[m.identity]=true
			if s.Coordination.standing(m):
				count+=1
				if m.at.distance_squared_to(s.POSTS[0])<=s.AreaOrder.POST_RADIUS**2:count_at_post+=1
	for u in s.resting:
		if u.team==team:continue
		for m in u.people:
			if in_sight(s,m.at):contacts[m.identity]=true
	terrain(s,force)

func mask()->Image:
	var side:ArmySight=sides[team]
	if displayed!=generation:
		# A lone observer remembers only his own explored ground. In a
		# squad view the map is shared but only the squad can clear it.
		if observer_id>=0:
			var personally=side.views.get(observer_id)
			if personally:side.current.blit_rect(personally.history,RECT,Vector2i.ZERO)
			else:side.current.fill(Color.BLACK)
		else:side.current.blit_rect(side.history,RECT,Vector2i.ZERO)
		for id in side.views:
			var v:View=side.views[id]
			if not belongs(id,v.squad):continue
			for span in v.strips:side.current.fill_rect(span,Color.WHITE)
		displayed=generation
	return side.current

func selection(ids:Array)->Image:
	var pic=Image.create_empty(SIZE.x,SIZE.y,false,Image.FORMAT_L8)
	var side:ArmySight=sides[team]
	for id in ids:
		var v:View=side.views.get(id)
		if v:
			for span in v.strips:pic.fill_rect(span,Color.WHITE)
	selected=ids.duplicate()
	rendered=generation
	return pic
