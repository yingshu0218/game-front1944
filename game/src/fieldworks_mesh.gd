extends RefCounted
## A single static surface for the fieldworks. No node per sandbag,
## plank or post. The visual RNG never advances the battle clock.
const Site=preload("res://src/fieldworks.gd")
const Road=preload("res://src/roadside.gd")
var tool=SurfaceTool.new()
var vertices=0
var box=BoxMesh.new().get_mesh_arrays()
var rng=RandomNumberGenerator.new()

# Subdivide the plane only at the lip and base of the cuttings. Texture
# coordinates remain those of the original 432 m plane, including the road.
static func terrain(site=Site):
	var xs=[-520.,-216.,216.]
	var zs=[-312.,312.]
	for r in site.SECTIONS:
		if r.w<=0.:continue
		var rect=Site.cut(r)
		for x in [rect.position.x,rect.position.x+Site.EDGE,rect.end.x-Site.EDGE,rect.end.x]:
			if not xs.has(x):xs.append(x)
		for z in [rect.position.y,rect.position.y+Site.END,rect.end.y-Site.END,rect.end.y]:
			if not zs.has(z):zs.append(z)
	var connected=site in [preload("res://src/coast.gd"),preload("res://src/pine_line.gd")]
	if connected:
		for rect:Rect2 in site.cuts:
			for x in [rect.position.x,rect.position.x+Site.EDGE,rect.end.x-Site.EDGE,rect.end.x]:
				if not xs.has(x):xs.append(x)
			for z in [rect.position.y,rect.position.y+Site.EDGE,rect.end.y-Site.EDGE,rect.end.y]:
				if not zs.has(z):zs.append(z)
		for i in range(-168,29):
			if not xs.has(i*.5):xs.append(i*.5)
		for i in range(-94,95):
			if not zs.has(i*.5):zs.append(i*.5)
	elif site==preload("res://src/ridgeline.gd"):
		# Include exact trench vertices as well as samples across each lip.
		for i in range(-162,45):
			if not xs.has(i*.5):xs.append(i*.5)
		for i in range(-98,99):
			if not zs.has(i*.5):zs.append(i*.5)
	# Sample only the crater footprints on the extended western plain.
	if connected or site==preload("res://src/ridgeline.gd"):
		for row in site.OUTER:
			var edge=ceili(row.z*2.4)
			for i in range(-edge,edge+1):
				if not xs.has(row.x+i*.5):xs.append(row.x+i*.5)
				if not zs.has(row.y+i*.5):zs.append(row.y+i*.5)
	var rolling=site!=preload("res://src/coast.gd")
	if rolling:
		for x in range(int(site.FOOT),int(site.CREST)+1,2):
			if not xs.has(float(x)):xs.append(float(x))
		for z in range(-84,85,2):
			if not zs.has(float(z)):zs.append(float(z))
	xs.sort()
	zs.sort()
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in zs.size():
		for i in xs.size():
			var x=xs[i]
			var z=zs[j]
			st.set_uv(Vector2(x,z)/432.+Vector2.ONE*.5)
			var p=Vector2(x,z)
			var normal=Vector3.UP
			if site==preload("res://src/coast.gd") and x>site.FOOT and x<site.CREST:
				normal=Vector3(site.grade(p-Vector2(.19,0))-site.grade(p+Vector2(.19,0)),.38,site.grade(p-Vector2(0,.19))-site.grade(p+Vector2(0,.19))).normalized()
			if rolling and x<=site.CREST:
				normal=Vector3(site.grade(p-Vector2.RIGHT)-site.grade(p+Vector2.RIGHT),2.,site.grade(p-Vector2.DOWN)-site.grade(p+Vector2.DOWN)).normalized()
			if rolling:st.set_uv2(Vector2(site.grade(p),.0))
			st.set_normal(normal)
			st.add_vertex(Vector3(x,site.ground(p),z))
			if i==0 or j==0:continue
			var a=j*xs.size()+i
			var b=a-xs.size()
			for id in [a,a-1,b,a-1,b-1,b]:st.add_index(id)
	return st.commit()

func piece(pt:Vector3,size:Vector3,c:Color,angle=.0):
	var first=vertices
	vertices+=box[Mesh.ARRAY_INDEX].size()
	Road.piece(tool,box,pt,size,c,angle)
	for i in box[Mesh.ARRAY_INDEX].size():tool.add_index(first+i)

# Tapered canvas sacks. The compressed base, a heavier shoulder at the
# middle and pinched ends break up straight edges between courses.
func sack(at:Vector3,size:Vector3,color:Color,turn:float):
	var rot=Basis(Vector3.UP,turn)
	var rings=[Vector2(-.50,.54),Vector2(-.445,.88),Vector2(-.30,.99),Vector2(.09,1.05),Vector2(.36,.97),Vector2(.46,.81),Vector2(.5,.43)]
	var start=vertices
	vertices+=rings.size()*10
	var sag=rng.randf_range(-.06,.06)
	for j in rings.size():
		var q=rings[j]
		for i in 10:
			var a=TAU*i/10.
			var x=signf(cos(a))*pow(absf(cos(a)),.61)
			var y=signf(sin(a))*pow(absf(sin(a)),.62)
			var normal=Vector3(x*.73,y,-.58 if j<2 else (.59 if j>4 else .0)).normalized()
			var p=Vector3(x*size.x*.5*q.y,(y*q.y*.51+sag*q.x)*size.y,q.x*size.z)
			var shade=(.81+.17*q.y)*(.82+.18*y)
			tool.set_color(color*shade)
			tool.set_normal(rot*normal)
			tool.add_vertex(at+rot*p)
			if j>0:
				var b=start+j*10+i
				var c=start+j*10+(i+1)%10
				for id in [b-10,b,c,c,c-10,b-10]:tool.add_index(id)
	for i in range(1,9):
		for id in [0,i,i+1,60,61+i,60+i]:tool.add_index(start+id)

func parapet(r:Vector4):
	var top=Site.TOP-r.w
	var rows=3 if r.w>0. else 5
	var step=top/rows
	var center=Vector3(r.x,.0,r.y)
	var length=r.z
	var dirt=Color("54402b")
	piece(center+Vector3(-.23,.01,.0),Vector3(1.35,.043,length+.18),dirt)
	for j in rows:
		var count=roundi(length/.94)+j%2
		var span=length/count
		for n in count:
			var p=center+Vector3(rng.randf_range(-.036,.036)+Site.bag_offset(j),step*(j+.5),(n+.5)*span-.5*length)
			var tint=Color("af9566").lerp(Color("746d46"),rng.randf()*.93)
			sack(p,Vector3(Site.bag_width(j),step*1.17,span*1.038),tint,rng.randf_range(-.065,.065))
	# Scattered spoil settles against the outer lip.
	for n in ceili(length*2.4):
		var dz=rng.randf_range(-.51,.51)*length
		var p=center+Vector3(-rng.randf_range(.46,.81),.018,dz)
		piece(p,Vector3(rng.randf_range(.19,.46),rng.randf_range(.05,.21),rng.randf_range(.16,.64)),dirt*rng.randf_range(.81,1.4),rng.randf_range(-.45,.45))

func revetment(r:Vector4):
	var c=Site.cut(r)
	var center=c.get_center()
	var span=r.z-1.16
	var timber=Color("946d45")
	# Rough timber sheeting, retaining posts and a worn duckboard path.
	for side in [-1.,1.]:
		var x=center.x+side*(Site.DEPTH*.5-.36)
		for i in 4:
			var p=Vector3(x,-r.w+.083+i*.159,r.y)
			piece(p,Vector3(.135,.152,span+.31),timber*rng.randf_range(.66,1.03))
		for i in 5:
			var p=Vector3(x-side*.112,-.15,r.y+(i-2)*(span-.15)*.25)
			piece(p,Vector3(.133,rng.randf_range(.75,.88),.158),Color("664a31"))
	var boards=floori((span-.42)/.335)
	for i in boards:
		var z=r.y+.335*(float(i)-.5*(boards-1))
		piece(Vector3(center.x,-r.w+.001,z),Vector3(rng.randf_range(1.21,1.38),.023,.302),timber*rng.randf_range(.65,.98),rng.randf_range(-.021,.021))
	for i in 2:
		var z=r.y+(-1. if i==0 else 1.)*(span*.5-.21)
		piece(Vector3(center.x+.69,-r.w+.11,z),Vector3(.39,.22,.51),Color("605738"))
		for dx in [-.10,.10]:piece(Vector3(center.x+.69+dx,-r.w+.119,z),Vector3(.026,.24,.52),Color("423929"))

func build(site=Site,broken={},connected=false):
	# Index the box geometry as well as the bags so a single draw call
	# includes both kinds of detail.
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	rng.seed=194406
	for i in site.SECTIONS.size():
		if connected and i in site.BUNKERS:continue
		var r=site.SECTIONS[i]
		rng.seed=194406+i*13
		if broken.has(Vector2(r.x,r.y)):
			for n in 18:
				var p=Vector3(r.x+rng.randf_range(-.62,.24),.038,r.y+rng.randf_range(-r.z*.5,r.z*.5))
				if n%5==0:sack(p,Vector3(.72,.105,.6),Color("7f7152"),n*.46)
				else:piece(p,Vector3(.49,.092,.36),Color("5e4936"),n*1.71)
		else:parapet(r)
		if not connected and r.w>0.:revetment(r)
	var node=MeshInstance3D.new()
	node.name="Fieldworks"
	node.mesh=tool.commit()
	return node
