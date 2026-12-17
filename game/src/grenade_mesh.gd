extends RefCounted
## Both the hand prop and the released item use the same local grip.
## Channel 25 identifies the vertices attached to the right wrist.
static func part(out:SurfaceTool,primitive:PrimitiveMesh,at:Vector3,color:Color):
	var data=primitive.get_mesh_arrays()
	for i in data[Mesh.ARRAY_INDEX]:
		out.set_color(color)
		out.set_uv(Vector2(5.,1.))
		out.set_uv2(Vector2(25.,.0))
		out.set_normal(data[Mesh.ARRAY_NORMAL][i])
		out.add_vertex(data[Mesh.ARRAY_VERTEX][i]+at)

static func drum(out:SurfaceTool,y:float,h:float,r:float,c:Color):
	var geom=CylinderMesh.new()
	geom.top_radius=r
	geom.bottom_radius=r
	geom.height=h
	geom.rings=1
	geom.radial_segments=10
	part(out,geom,Vector3.UP*y,c)

static func build(team:int):
	var out=SurfaceTool.new()
	out.begin(Mesh.PRIMITIVE_TRIANGLES)
	if team==0:
		var cast_body=SphereMesh.new()
		cast_body.radius=.063
		cast_body.height=.166
		cast_body.radial_segments=10
		cast_body.rings=5
		part(out,cast_body,Vector3.UP*.021,Color("3c432b"))
		for i in 4:
			drum(out,-.021+.027*i,.021,.063 if i in [1,2] else .057,Color("636b42"))
		drum(out,.087,.015,.045,Color("d4b14e"))
		drum(out,.109,.032,.024,Color("757469"))
		var lever=BoxMesh.new()
		lever.size=Vector3(.026,.12,.028)
		part(out,lever,Vector3(-.052,.065,.0),Color("7d7969"))
	else:
		drum(out,.011,.259,.023,Color("a9804c"))
		drum(out,-.108,.033,.026,Color("514f3e"))
		drum(out,.134,.045,.034,Color("44483d"))
		drum(out,.21,.122,.061,Color("454c40"))
		for y in [.151,.263]:drum(out,y,.013,.064,Color("777b62"))
	return out.commit()
