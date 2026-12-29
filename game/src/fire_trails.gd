extends Node3D
var site=preload("res://src/fieldworks.gd")
## A finite number of real shot events, fixed draw batches. The same
## simulation clock drives travel, sound, debris, pause and single-step.
const Landing=preload("res://src/shot_landing.gd")
const Materials=Landing.Scenery
const LIMIT=240
const TTL=.94
signal passing(view,clock,path,near)
signal striking(view,clock,path)

class Round:
	var path:Landing.Flight
	var born:float
	var hit:bool
	var shooter:int
	var origin:Vector2
	var passed=false
	var struck=false
	var audible:bool

var active:Array[Round]=[]
var brass=preload("res://src/brass.gd").new()
var traces:MultiMesh
var clouds:MultiMesh
var breeze=Vector2(.76,-.32)
var chips:MultiMesh
var scars:MultiMesh
var marks:MultiMesh
var drops:MultiMesh
const Response=preload("res://src/reaction_motion.gd")
var next_drop=0
var next_mark=0
var dust=ShaderMaterial.new()
var next_scar=0

func batch(mesh,mat,limit:int,colors=false)->MultiMesh:
	var mm=MultiMesh.new()
	mm.mesh=mesh
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=colors
	mm.use_custom_data=not colors
	mm.instance_count=limit
	mm.visible_instance_count=0
	mm.custom_aabb=AABB(Vector3(-386,-2,-118),Vector3(541,18,236))
	var node=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.material_override=mat
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return mm

func _ready():
	var light=ShaderMaterial.new()
	light.shader=preload("res://src/shot_trace.gdshader")
	dust.shader=preload("res://src/shot_impact.gdshader")
	dust.set_shader_parameter("grain",preload("res://assets/mottle.png"))
	var grit=StandardMaterial3D.new()
	grit.vertex_color_use_as_albedo=true
	grit.vertex_color_is_srgb=true
	grit.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	var quad=QuadMesh.new()
	quad.size=Vector2.ONE
	traces=batch(quad,light,LIMIT)
	clouds=batch(quad,dust,LIMIT*5)
	chips=batch(BoxMesh.new(),grit,LIMIT*3,true)
	scars=batch(quad,dust,LIMIT*2)
	marks=batch(quad,dust,256)
	drops=batch(quad,dust,384)
	brass.build(self)

func reset():
	brass.reset()
	active.clear()
	next_scar=0
	next_mark=0
	next_drop=0
	pools.clear()
	slot_owner.clear()
	trails.clear()
	last_step=-1
	for mm in [traces,clouds,chips,scars,marks,drops]:mm.visible_instance_count=0

# Every pool is pinned to its original patch of terrain. The fourth channel
# is the elapsed supply time, negative while fresh blood is still arriving.
# Once sealed, the outline stays fixed and only the colour ages.
class Pool:
	var slot:int
	var start:float
	var seed_value:float
	var anchor:Vector2
	var fallen:bool
	var supplied=-1.
	func cue()->Color:
		return Color(-1.,start,seed_value,supplied)

var pools={}
var slot_owner={}
var trails={}
var last_step=-1

func seal(who:int,stamp:float):
	if not pools.has(who):return
	var p:Pool=pools[who]
	p.supplied=maxf(.0,stamp-p.start)
	marks.set_instance_custom_data(p.slot,p.cue())
	pools.erase(who)
	slot_owner.erase(p.slot)

func pool(who:int,at:Vector2,angle:float,stamp:float,anchor:Vector2,fallen:bool,fatal:bool):
	seal(who,stamp)
	var k=next_mark%marks.instance_count
	# Recycle dried patches before a living casualty's active pool.
	for i in marks.instance_count:
		if not slot_owner.has(k):break
		k=(k+1)%marks.instance_count
	if slot_owner.has(k):seal(slot_owner[k],stamp)
	var key=float(hash(Vector2i(who,roundi(stamp*10.)))&255)/255.
	var axis=Vector2.from_angle(angle+(key-.5)*1.12)
	var width=(2.54+.44*key) if fallen else (.74+.23*key)
	var base=Basis(Vector3(axis.x,0.,axis.y)*width,Vector3(axis.y,0.,-axis.x)*width*.76,Vector3.UP)
	marks.set_instance_transform(k,Transform3D(base,Vector3(at.x,site.ground(at)+.021+.002*key,at.y)))
	var p=Pool.new()
	p.slot=k
	p.start=stamp
	p.seed_value=key
	p.anchor=anchor
	p.fallen=fallen
	if fatal:p.supplied=5.3+1.7*key
	marks.set_instance_custom_data(k,p.cue())
	next_mark+=1
	marks.visible_instance_count=mini(next_mark,marks.instance_count)
	if not fatal:
		pools[who]=p
		slot_owner[k]=who

func ground_mark(event):
	var info=event[5]
	pool(event[2],info.mark,info.angle,event[3]*.1,event[1],true,info.fatal)

func fleck(at:Vector2,axis:Vector2,span:float,stamp:float,key:float):
	var k=next_drop%drops.instance_count
	var base=Basis(Vector3(axis.x,0.,axis.y)*span,Vector3(axis.y,0.,-axis.x)*span*.6,Vector3.UP)
	drops.set_instance_transform(k,Transform3D(base,Vector3(at.x,site.ground(at)+.025,at.y)))
	drops.set_instance_custom_data(k,Color(-2.,stamp,key,.93))
	next_drop+=1
	drops.visible_instance_count=mini(next_drop,drops.instance_count)

# Advance once per simulation tick even when several are drawn together.
# Never use zoom, redraws or a random combat roll to create a trace.
func bleeding_step(s,first:int=0,vision=null):
	if s.tick==last_step:return
	last_step=s.tick
	for i in range(first,s.events.size()):
		var e=s.events[i]
		if e[0]=="drop":
			if vision and vision.enabled and not vision.visible_at(s,e[1]):continue
			ground_mark(e)
			trails.erase(e[2])
			if pools.has(e[2]):pools[e[2]].anchor=Vector2.INF
	for u in s.units:
		for m in u.people:
			if not m.bleeding and not pools.has(m.identity) and not trails.has(m.identity):continue
			if vision and not vision.sees(u.team,m):
				trails.erase(m.identity)
				continue
			bleed(m,s.tick,s.STEP)

func bleed(m,tick:int,step:float):
	var who=m.identity
	var stamp=tick*step
	if not m.bleeding or m.lost or m.on_bed:
		seal(who,stamp)
		trails.erase(who)
		return
	if tick<m.hit_tick+m.hit_delay:return
	var prone=m.wounded>.0
	var point=m.at
	var facing=Vector2.from_angle(m.heading)
	var axis=facing.orthogonal()*m.wound_side
	if prone:
		if m.down<1. and not pools.has(who):return
		var slide=Response.ground_pose(m,m.down)*(1.-m.job_height)
		var hip=m.at+Vector2(slide.x,slide.y).rotated(m.heading)*1.14
		point=Response.ground_contact(m,hip).mark
	else:
		point+=axis*(.15 if m.wound_zone==0 else .27)
	if pools.has(who):
		var p:Pool=pools[who]
		if not p.anchor.is_finite():p.anchor=m.at
		if p.fallen==prone and p.anchor.distance_squared_to(m.at)<.084:return
		seal(who,stamp)
	if not trails.has(who):trails[who]=[m.at,tick,tick]
	var trail=trails[who]
	var offset=m.at-trail[0]
	var travel=offset.length()
	if m.at.distance_squared_to(m.prev)>.0004:
		trail[1]=tick
	elif (prone and not m.dragged and m.down>=1.) or tick-trail[1]>=9:
		pool(who,point,m.heading,stamp,m.at,prone,false)
		trails.erase(who)
		return
	var key=float(hash(Vector2i(who,tick))&255)/255.
	var gap=(.35+.21*key) if prone else (.54+.44*key)
	if tick<trail[2] or travel<gap:return
	var dir=offset.normalized() if travel>.01 else facing
	var size=(.48+.28*key) if prone else (.32+.27*key)*(.61+.39*m.hit_weight)
	fleck(point+axis*(key-.5)*.22,dir,size,stamp,key)
	trail[0]=m.at
	trail[1]=tick
	trail[2]=tick+(2 if prone else 3+int(4.*key))

func remember(e,audible:bool,model=null):
	var round0=Round.new()
	round0.path=e[12]
	round0.born=e[6]*.1-round0.path.lead
	round0.hit=e[5]
	var path=round0.path
	round0.shooter=e[9]
	round0.origin=e[1]
	round0.audible=audible
	if active.size()>=LIMIT:active.pop_front()
	active.append(round0)
	if model!=null:brass.shot(e,round0.born,model)

func draw(mm:MultiMesh,at:Vector3,basis:Basis,cue:Color):
	var n=mm.visible_instance_count
	if n>=mm.instance_count:return
	mm.set_instance_transform(n,Transform3D(basis,at))
	mm.set_instance_custom_data(n,cue)
	mm.visible_instance_count=n+1

func streak(start:Vector3,end:Vector3,width:float,hot:bool,alpha:float,u0=.0,u1=1.):
	var span=end-start
	if span.length_squared()<.00002:return
	var side=span.cross(Vector3.UP).normalized()
	if side.length_squared()<.1:side=Vector3.RIGHT
	var basis=Basis(span,side,span.cross(side).normalized())
	draw(traces,(start+end)*.5,basis,Color(alpha if hot else -alpha,width,u0,u1))

func trace(view,path:Landing.Flight,age:float):
	var t=clampf(age/path.duration,.0,1.)
	var length=path.muzzle.distance_to(path.end)
	var length_cap=clampf(view.zoom*.238,2.26,15.8)
	var lit=path.tracer
	var dt=minf(.036 if lit else .016,(length_cap if lit else length_cap*.74)*path.duration/maxf(length,.01))
	# Let the last fraction of the streak decay at the actual impact.
	# A fast nearby pass can otherwise cross the whole view between frames.
	# Preserve the muzzle end for the first exposure, even if the round
	# has crossed the normal streak length between two rendered frames.
	dt=maxf(dt,minf(age,.04)*(1.-smoothstep(.035,.062,age)))
	var fade=1.-smoothstep(.0,.052,age-path.duration)
	var tail=clampf(t-dt*fade/path.duration,.0,1.)
	if tail>=t:return
	var w=clampf(view.zoom*.0136,.067,1.48)*(1. if lit else .73)
	var alpha=fade*(1.1 if lit else lerpf(.93,.71,smoothstep(18.,90.,view.zoom)))
	# Retain bends at a wall or on the last descent.
	var start=tail
	for cut in [path.up_to,path.split,1.]:
		if cut<=tail:continue
		var tip=minf(t,cut)
		var base=.37 if start==.0 else .0
		streak(path.visible_at(tail),path.visible_at(tip),w,lit,alpha,lerpf(base,1.,(tail-start)/(t-start)),lerpf(base,1.,(tip-start)/(t-start)))
		if cut>=t:break
		tail=cut

func scar(path:Landing.Flight,clock:float,seed0:float):
	if path.material==Materials.LEAVES:return
	var n=path.normal
	var side=n.cross(Vector3.UP)
	var ground=path.material==Materials.EARTH
	if side.length_squared()<.01:
		side=n.cross(path.end-path.muzzle)
	if side.length_squared()<.00001:return
	side=side.normalized()
	var length=(.36+seed0*.21) if ground else (.14+seed0*.067)
	var base=Basis(side*length*(.62 if ground else .98),n.cross(side)*length,n)
	var slot=next_scar%scars.instance_count
	scars.set_instance_transform(slot,Transform3D(base,path.end+n*.009))
	scars.set_instance_custom_data(slot,Color(0.,clock,seed0,float(path.material)))
	next_scar+=1
	scars.visible_instance_count=mini(next_scar,scars.instance_count)

func cloud(path:Landing.Flight,p:Vector3,width:float,height:float,layer:int,t:float,seed0:float):
	if t>=1.:return
	draw(clouds,p,Basis.IDENTITY.scaled(Vector3(width,height,1.)),Color(float(layer),t,seed0,float(path.material)))

# A short disturbance on the incoming side of the uniform. No sparks,
# masonry crater or large dust plume on a human hit.
func fabric(path:Landing.Flight,age:float,seed0:float,lite:bool):
	if age>.245:return
	var from=path.end.direction_to(path.muzzle)
	var point=path.end+path.visual_offset+from*(.105+.51*age)+Vector3.UP*(.19*age)
	var t=age/.245
	var size=.139+.263*sqrt(t)
	cloud(path,point,size,size*.87,4,t,seed0)
	if lite or age>.177:return
	var across=from.cross(Vector3.UP)
	for i in 4:
		var n=chips.visible_instance_count
		if n>=chips.instance_count:return
		var bits=hash(Vector2i(i,path.seed_value))
		var side=(bits&255)/127.5-1.
		var up=((bits>>8)&255)/255.
		var v=across*side*1.64+from*(.37+.63*up)+Vector3.UP*(.39+.94*up)
		var p=point+age*(v-Vector3.UP*age*6.6)
		var r=.021*(1.-age/.18)
		var rot=Basis(Vector3.RIGHT,up*4.+age*16.)*Basis(Vector3.UP,side*3.+age*11.)
		chips.set_instance_transform(n,Transform3D(rot.scaled_local(Vector3(r,r*.41,r*1.89)),p))
		chips.set_instance_color(n,Color("554c3e") if i%2 else Color("aea692"))
		chips.visible_instance_count=n+1

# The red haze starts at the actual wound when the projectile arrives.
# At squad scale keep a small visible silhouette without magnifying drops.
const MIST_TIME=.405
func mist(path:Landing.Flight,age:float,key:float,lite:bool,zoom:float=8.):
	if age<.0 or age>=MIST_TIME or path.surface!=Landing.ACTOR or path.hit_weight<=.0:return
	var axis=path.muzzle.direction_to(path.end)
	var side=axis.cross(Vector3.UP).normalized()
	var energy=.62+.38*path.hit_weight
	var far=smoothstep(11.,76.,zoom)
	var origin=path.end+path.visual_offset
	for i in (2 if lite else 3):
		var dt=age-.019*i
		if dt<.0:continue
		var life=dt/(.239+.014*i+.012*key+.109*far)
		if life>=1.:continue
		# A puff on the entry side, a longer wisp carried by the shot
		# and a fine fringe. Drag arrests them before the vapour disperses.
		var travel=1.-exp(-7.4*dt)
		var offset=[-.21,.18,.11][i]
		var drift=axis*[-.27,.59,.38][i]+side*(.35*key-.17+.22*sin(3.84*i))
		var pos=origin+axis*offset+drift*energy*travel
		pos.y+=.07+.115*travel+(.31+.33*i)*dt-1.53*dt*dt
		var size=(.27+sqrt(life)*(.94+.21*key+.15*i))*energy*(1.+.94*far)
		cloud(path,pos,size*1.22,size*.94,5+i,life,key+.31*i)
	if lite or age>.263:return
	for i in 7:
		var n=chips.visible_instance_count
		if n>=chips.instance_count:return
		var bits=hash(Vector2i(path.seed_value,91+i))
		var spread=(bits&255)/127.5-1.
		var up=((bits>>8)&255)/255.
		var v=(axis*(.82+up*1.92)+side*spread*1.89+Vector3.UP*(1.44*up-.28))*energy
		var p=origin+age*(v-Vector3.UP*age*4.91)
		if p.y<site.ground(Vector2(p.x,p.z))+.028:continue
		var r=.011*(1.-age/.264)
		var basis=Basis(side*r,Vector3.UP*r,(v-Vector3.UP*age*9.82).normalized()*r*2.25)
		chips.set_instance_transform(n,Transform3D(basis,p))
		chips.set_instance_color(n,Color("78241e"))
		chips.visible_instance_count=n+1

func impact(view,path:Landing.Flight,age:float,seed0:float):
	var ground=path.material==Materials.EARTH
	var wood=path.material==Materials.TIMBER
	var hard=path.material in [Materials.STONE,Materials.HOUSE]
	var n=path.normal
	var dir=path.muzzle.direction_to(path.end)
	var axis=n.cross(dir)
	if axis.length_squared()<.001:axis=n.cross(Vector3.UP)
	axis=axis.normalized() if axis.length_squared()>.0001 else Vector3.RIGHT
	var scale0=(.88+seed0*.61)*lerpf(1.13,2.73,smoothstep(13.,103.,view.zoom))
	var origin=path.end+n*.05
	var push=n*(.69 if ground else .91)+dir*(.73 if ground else .08)+Vector3.UP*(.72 if ground else .61)
	var drift=Vector3(-.48,.11,.17)*age*age
	# A narrow, fast cone of darker material followed by two slower
	# banks of suspended powder that remain after the fragments fall.
	var burst=age/(.168+.082*seed0)
	if burst<1.:
		var h=(.27+.93*sqrt(burst))*scale0
		cloud(path,origin+push*h*.34,h*(.47 if ground else .68),h,1,burst,seed0)
	var t=age/(.59+.32*seed0)
	var w=(.34+1.09*sqrt(t))*scale0
	var center=origin+push*age*(1.-.46*t)+drift
	cloud(path,center,w,w*.88,2,t,seed0+.435)
	if not view.lite and view.zoom<42.:
		cloud(path,center+axis*(seed0-.5)*w*.78+Vector3.UP*.09,w*.75,w*.72,2,t*1.36,seed0+.17)
	if age>.56 or view.zoom>56.:return
	var small=view.lite or view.zoom>27.
	var sparks=hard and path.seed_value%3==0
	var count=5 if small else (14 if wood else 16)
	for i in count:
		var key=hash(Vector2i(path.seed_value,i))
		var x=(key&255)/255.
		var y=((key>>8)&255)/255.
		var z=((key>>16)&255)/255.
		var speed=.68+3.17*y
		var v=axis*(x-.5)*5.45+Vector3.UP*(.65+z*3.46)
		v+=n*speed*(.49 if ground else 1.)+dir*(1.56 if ground else .16)
		var offset=v*age*(1.-.53*age)-Vector3.UP*age*age*7.12
		var pos=origin+offset
		if pos.y<.028 or offset.dot(n)<-.03:continue
		if sparks and i<3 and age<.117:
			streak(pos-v*minf(.013,age),pos+v*.052,.056,true,(1.-age/.117)*1.67)
			continue
		var k=chips.visible_instance_count
		if k>=chips.instance_count:return
		var col=Color("513622") if ground else Color("686058")
		if wood:col=Color("9b5b2e").lerp(Color("ffda96"),z)
		elif hard:col=col.lerp(Color("d6cbb3"),y)
		elif not ground:col=Color("535134")
		elif view.season.winter and i%3==0:col=Color("d7e4f2")
		var size=(.009+x*.024)*scale0*(1.-age/.57)
		# Small clods get a short shutter streak along the ejection vector.
		if not wood and age<.124 and i%2==1:
			streak(pos-v*minf(.024,age),pos+v*.008,.046,false,(1.-age/.124)*1.51)
		var shape=Vector3(size*.62,size,size*(3.49 if wood else 1.63))
		var spin=Basis(axis,17.*age+z*6.28)*Basis(Vector3.UP,x*4.+9.*age)
		chips.set_instance_transform(k,Transform3D(spin*Basis.IDENTITY.scaled(shape),pos))
		chips.set_instance_color(k,col)
		chips.visible_instance_count=k+1

func sync(view,clock:float):
	brass.sync(view,clock,site)
	traces.visible_instance_count=0
	chips.visible_instance_count=0
	clouds.visible_instance_count=0
	dust.set_shader_parameter("clock",clock)
	dust.set_shader_parameter("winter",view.season.winter)
	var focus=view.point(view.focus,site.ground(view.focus)+1.)
	var ear=view.listener() if view.has_method("listener") else focus
	var radius=maxf(view.zoom*1.32,10.)
	for i in range(active.size()-1,-1,-1):
		var r=active[i]
		var age=clock-r.born
		if age<.0:continue
		var path:Landing.Flight=r.path
		var elapsed=age-path.duration
		if elapsed>TTL:
			active.remove_at(i)
			continue
		if age<.73 and view.zoom<43. and path.muzzle.distance_squared_to(focus)<radius*radius:
			var subject=view.ranks.subject
			if subject==null or subject.identity==r.shooter or not view.ranks.occludes_subject(r.origin):
				var smoke=path.muzzle+path.muzzle.direction_to(path.end)*(.12+1.17*age)+Vector3.UP*age*.66+Vector3(breeze.x,0.,breeze.y)*age*.56
				cloud(path,smoke,.21+age*1.48,.19+age*1.34,3,age/.73,float(path.seed_value&63)/63.)
		if elapsed<.052:trace(view,path,age)
		if not r.passed and r.audible and view.zoom<42. and path.muzzle.distance_squared_to(ear)>16.:
			# The flight can bend above a ridge or fall steeply behind
			# the aim point. Distance to the endpoint chord is insufficient.
			var along=path.closest_time(ear)
			if age>=path.duration*along:
				r.passed=true
				var near=path.at(along)
				if near.distance_squared_to(ear)<6.25 and near.distance_squared_to(path.end)>1.:
					if not view.has_method("audible_pass") or view.audible_pass(ear,near):
						passing.emit(view,clock,path,near)
		if elapsed<.0:continue
		var seed0=float(path.seed_value&1023)/1023.
		if not r.struck:
			r.struck=true
			r.passed=true
			if r.hit and path.hit_weight>.0:
				var axis=Vector2(path.end.x-path.muzzle.x,path.end.z-path.muzzle.z).normalized()
				var point=path.end+path.visual_offset
				fleck(Vector2(point.x,point.z)+axis*.25,axis,.38+.36*path.hit_weight,r.born+path.duration+.23,seed0)
			elif not r.hit:scar(path,r.born+path.duration,seed0)
			if r.audible:striking.emit(view,clock,path)
		if path.end.distance_squared_to(focus)>=radius*radius:continue
		if r.hit:
			if view.zoom<31.:
				fabric(path,elapsed,seed0,view.lite)
			mist(path,elapsed,seed0,view.lite or view.zoom>17.,view.zoom)
		else:impact(view,path,elapsed,seed0)
