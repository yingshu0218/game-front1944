extends RefCounted
## A battered forest clearing. Build once, in map coordinates. Scenery uses
## its own seed so opening the selector never changes a firefight.
const Map=preload("res://src/ridgeline.gd")
const Road=preload("res://src/roadside.gd")
const WOOD=Color("876442")
const Field=preload("res://src/fieldworks_mesh.gd")
const SIZE=1024
const SCALE=SIZE/432.
var soil=Image.create_empty(SIZE+SIZE/2,SIZE,false,Image.FORMAT_RGBA8)
var rng=RandomNumberGenerator.new()
var forest_feet=PackedVector2Array()
var tool=SurfaceTool.new()
var cube=BoxMesh.new().get_mesh_arrays()

# Bake the cut paths, local shade and shell scars into one ground mask.
# Every brush is bounded to its footprint. R paths, G shade, B damp, A scorch.
func brush(a:Vector2,b:Vector2,radius:float,ink:Color):
	var p=a*SCALE+Vector2(SIZE,SIZE*.5)
	var q=b*SCALE+Vector2(SIZE,SIZE*.5)
	var r=radius*SCALE
	for y in range(floori(minf(p.y,q.y)-r),ceili(maxf(p.y,q.y)+r)):
		for x in range(floori(minf(p.x,q.x)-r),ceili(maxf(p.x,q.x)+r)):
			var v=Vector2(x+.5,y+.5)
			var u=p if p==q else Geometry2D.get_closest_point_to_segment(v,p,q)
			var w=1.-smoothstep(r*.42,r,u.distance_to(v))
			if w<=.0:continue
			var c=soil.get_pixel(x,y)
			soil.set_pixel(x,y,Color(maxf(c.r,ink.r*w),maxf(c.g,ink.g*w),maxf(c.b,ink.b*w),maxf(c.a,ink.a*w)))

func piece(p:Vector3,size:Vector3,tint:Color,yaw=.0):
	Road.piece(tool,cube,p,size,tint,yaw)

func beam(a:Vector3,b:Vector3,width:float,color:Color):
	var axis=a.direction_to(b)
	var x=axis.cross(Vector3.FORWARD).normalized()
	if x.is_zero_approx():x=Vector3.RIGHT
	var rot=Basis(x,axis,x.cross(axis))
	var scale=Vector3(width,a.distance_to(b),width)
	tool.set_color(color)
	for i in cube[Mesh.ARRAY_INDEX]:
		tool.set_normal(rot*cube[Mesh.ARRAY_NORMAL][i])
		tool.add_vertex((a+b)*.5+rot*(cube[Mesh.ARRAY_VERTEX][i]*scale))

func triangle(a:Vector3,b:Vector3,c:Vector3,tint:Color):
	var n=(c-a).cross(b-a).normalized()
	tool.set_normal(n if n.y>=0. else -n)
	tool.set_color(tint)
	tool.add_vertex(a)
	tool.add_vertex(b if n.y>=.0 else c)
	tool.add_vertex(c if n.y>=.0 else b)

func shelter(s,index:int):
	var rect=s.blockers[index]
	var p=rect.get_center()
	var turn=-s.sight.angle(rect)
	var rot=Basis(Vector3.UP,turn)
	var origin=Vector3(p.x,0.,p.y)
	var w=rect.size.x
	var l=rect.size.y
	var wood=Color("65503b")
	brush(p,p+Vector2(1.3,-1.),l*.77,Color(.4,1.,0.,.15))
	piece(origin+Vector3.UP*1.24,Vector3(w-.24,2.48,l-.22),Color("3d3629"),turn)
	# Retaining timbers, cut ends and dark recessed vision ports.
	for side in [-1.,1.]:
		for j in 11:
			var z=side*(l*.5-.11)
			var y=.115+j*.221
			piece(origin+rot*Vector3(0,y,z),Vector3(w,.21,.21),wood*rng.randf_range(.79,1.28),turn)
			if j not in [6,7]:
				piece(origin+rot*Vector3(side*(w*.5-.1),y,0.),Vector3(.215,.213,l),wood*rng.randf_range(.75,1.21),turn)
			else:
				for sign0 in [-1.,1.]:
					piece(origin+rot*Vector3(side*(w*.5-.1),y,sign0*l*.315),Vector3(.215,.21,l*.37),wood,turn)
		piece(origin+rot*Vector3(side*(w*.5-.105),1.55,0.),Vector3(.068,.42,l*.26),Color("100e0b"),turn)
		for f in [-.42,-.17,.17,.42]:
			piece(origin+rot*Vector3(side*w*.5,1.22,l*f),Vector3(.16,2.44,.22),Color("493a2e"),turn)
	piece(origin+Vector3.UP*2.52,Vector3(w+.18,.21,l+.23),Color("443123"),turn)
	piece(origin+Vector3.UP*2.70,Vector3(w-.06,.19,l-.04),Color("625a3c"),turn)
	for sign0 in [-1.,1.]:
		# Rough crossbeams and the edge of a sod roof.
		for j in 3:
			var z=sign0*(l*.5-.27-j*.29)
			piece(origin+rot*Vector3(.0,2.76,z),Vector3(w+.12,.22,.215),Color("49351e"),turn)
	for i in int(w*l*4.1):
		var pos=origin+rot*Vector3(rng.randf_range(-.46,.46)*w,2.79,rng.randf_range(-.46,.46)*l)
		var hue=Color("23291b").lerp(Color("645533"),rng.randf())
		piece(pos,Vector3(.47,rng.randf_range(.06,.19),rng.randf_range(.45,1.13)),hue,turn+rng.randf_range(-.44,.44))

	for i in 21:
		var d=rot*Vector3(.0,.0,rng.randf_range(-.38,.38)*l)
		var a=origin+d+Vector3.UP*2.91
		var b=a+rot*Vector3(rng.randf_range(-.39,.39)*w,.0,rng.randf_range(-.85,.85))
		beam(a,b,.065,Color("34261a"))
		for j in 6:
			var branch=a.lerp(b,.18+.125*j)
			var leaf=branch+rot*Vector3(.24,rng.randf_range(.06,.24),.27 if j%2 else -.31)
			triangle(branch,leaf,branch+(b-a)*.28,Color("363d25")*rng.randf_range(.53,1.48))

func finish(parent,title:String):
	var node=MeshInstance3D.new()
	node.name=title
	node.mesh=tool.commit()
	parent.add_child(node)
	tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)

func trench_art(parent,site,high:float):
	var bags=Field.new().build(site,{},true)
	bags.position.y=high
	bags.name="Fieldworks"
	parent.add_child(bags)
	# Lay boards once, even where two trench runs cross. Sheeting ends at
	# the boundary of the UNION, so all side passages stay open.
	var boards={}
	for rect:Rect2 in site.cuts:
		var along=Vector2.DOWN if rect.size.y>=rect.size.x else Vector2.RIGHT
		var normal=along.orthogonal()
		var center=rect.get_center()
		var length=rect.size.dot(along)
		var a=center-along*(length*.5-.52)
		var b=center+along*(length*.5-.52)
		var yaw=.0 if along==Vector2.DOWN else PI*.5
		brush(a,b,2.73,Color(.97,.67,.33,.14))
		var n=maxi(1,roundi((length-1.)/.335))
		for i in n:
			var q=a.lerp(b,(i+.5)/n)
			var key=Vector2i((q*2.).round())
			if boards.has(key) and boards[key]!=along:continue
			boards[key]=along
			piece(Vector3(q.x,high-.513,q.y),Vector3(rng.randf_range(1.29,1.61),.037,.294),WOOD*rng.randf_range(.63,1.12),yaw+rng.randf_range(-.028,.028))
		var count=ceili(length/.7)
		for side in [-1.,1.]:
			for j in count:
				var q=center+along*((float(j)+.5)/count-.5)*length
				if site.trench(q+normal*side*(site.HALF+.048))<-.04:continue
				var pos=q+normal*side*1.13
				var span=length/count
				for k in 3:
					piece(Vector3(pos.x,high-.43+.164*k,pos.y),Vector3(.132,.155,span+.014),WOOD*rng.randf_range(.65,1.14),yaw)
				if j%2==0:
					pos-=normal*.14*side
					piece(Vector3(pos.x,high-.226,pos.y),Vector3(.14,.75,.14),Color("584735"))
	for r in site.SECTIONS:
		var box=Vector3(r.x+2.18,high-.354,r.y+1.69)
		piece(box,Vector3(.4,.316,.71),Color("63583b"))
		for side in [-1.,1.]:
			piece(box+Vector3(0,.014,.236*side),Vector3(.42,.329,.049),Color("42392b"))

func crater(row:Vector3,landscape=Map):
	var p=Vector2(row.x,row.y)
	brush(p,p,row.z*1.38,Color(.67,.51,.84,1.))
	# The continuous terrain forms both the bowl and the rim. Lay clods
	# on that surface, leaving the centre open to the camera and soldiers.
	for i in 29:
		var dir=Vector2.from_angle(TAU*i/29.)
		var edge=p+dir*row.z*rng.randf_range(.75,1.21)
		var size=Vector3(rng.randf_range(.09,.29),rng.randf_range(.043,.124),rng.randf_range(.08,.28))
		piece(Vector3(edge.x,landscape.ground(edge),edge.y),size,Color("5d422e")*rng.randf_range(.48,1.19),rng.randf()*PI)

func trunk(p:Vector2,forest:bool,landscape=Map):
	if forest:forest_feet.append(p)
	var foot=Vector3(p.x,landscape.ground(p),p.y)
	var height=rng.randf_range(6.,15.) if forest else rng.randf_range(3.9,5.)
	var bark=Color("45382c")*rng.randf_range(.71,1.22)
	var top=foot+Vector3(rng.randf_range(-.36,.36),height,rng.randf_range(-.32,.32))
	beam(foot,top,.28 if forest else .57,bark)
	brush(p,p+Vector2(.67,-.91)*height,.85 if forest else .64,Color(.0,.6,.0,.0))
	if not forest:
		for j in 7:
			var a=rng.randf()*TAU
			var dir=Vector3(cos(a),0.,sin(a))
			var branch=foot.lerp(top,rng.randf_range(.28,.93))
			beam(branch,branch+dir*rng.randf_range(.36,1.16)+Vector3.UP*.53,.107,bark*.75)
			beam(foot+dir*.15+Vector3.UP*.43,foot+dir*.74,.19,bark)
		for j in 4:beam(top,top+Vector3(rng.randf_range(-.24,.24),rng.randf_range(.13,.63),rng.randf_range(-.22,.22)),.087,Color("99754c"))
		return
	var tint=Color("303929").lerp(Color("686338"),rng.randf())
	for j in 5:
		var center=foot.lerp(top,.27+j*.138)
		var tip=center+Vector3.UP*height*.265
		var prev=center
		var offset=rng.randf()*PI
		for k in 12:
			var a=k*TAU/11.+offset
			var v=center+Vector3(cos(a),rng.randf_range(-.41,.12),sin(a))*height*(.163-.021*j)*rng.randf_range(.81,1.13)
			if k>0:triangle(prev,tip,v,tint*rng.randf_range(.59,1.14))
			prev=v

func build(s):
	rng.seed=194411
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	soil.fill(Color(0.,0.,0.,0.))
	for route in Map.PATHS:
		for j in range(1,route.size()):
			var a=Vector2(route[j-1][0],route[j-1][1])
			var b=Vector2(route[j][0],route[j][1])
			brush(a,b,2.35 if route==Map.PATHS[0] else 1.54,Color(.98,.31,.68,0.))
	for r in Map.SECTIONS:
		var a=Vector2(r.x,r.y-r.z*.5)
		var b=a+Vector2.DOWN*r.z
		brush(a,b,2.68,Color(.96,.82,.24,.13))
		brush(a+Vector2.RIGHT*1.8,b+Vector2.RIGHT*1.8,2.83,Color(.86,.42,.69,.0))
	for st in Map.TIMBER:
		var a=Vector2(st.x,st.y)
		var span=Road.SPANS[st.z]
		var dir=Vector2.DOWN if span.x<span.y else Vector2.RIGHT
		var edge=dir*(maxf(span.x,span.y)*.5-.175)
		brush(a-edge,a+edge,1.37,Color(.72,.86,.4,.0))
	for i in s.blockers.size():shelter(s,i)
	for row in Map.CRATERS:crater(row)
	for row in Map.STUMPS:trunk(Vector2(row[0],row[1]),false)
	for side in [-1.,1.]:
		for i in 180:
			var x=rng.randf_range(-126.,104.)
			trunk(Vector2(x,side*(rng.randf_range(55.,81.)+sin(x*.099)*6.)),true)
		for i in 86:
			trunk(Vector2(rng.randf_range(-141.,-100.) if side<0. else rng.randf_range(38.,94.),rng.randf_range(-50.,49.)),true)
	# Independent dressing keeps the original forest and collision survey.
	rng.seed=20381
	for row in Map.OUTER:crater(row)
	for i in 6:
		var p=Vector2(-281.+i*25.,rng.randf_range(-26.,31.))
		for j in 6:
			var foot=p+Vector2(rng.randfn(.0,4.5),rng.randfn(.0,6.8))
			forest_feet.append(foot)
			trunk(foot,false)
	for side in [-1.,1.]:
		for i in 128:
			var x=rng.randf_range(-341.,-132.)
			trunk(Vector2(x,side*(rng.randf_range(47.,75.)+5.*sin(x*.099))),true)
	soil.generate_mipmaps()
	var node=MeshInstance3D.new()
	node.mesh=tool.commit()
	node.name="Redoubt"
	return node
