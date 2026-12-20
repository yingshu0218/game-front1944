extends RefCounted
## One shared footprint list drives the village mesh, navigation and cover.
## The broken garden walls and wood stacks leave the central roadway open.
const SECTIONS=[
	Vector3i(-46,-6,0),Vector3i(-42,5,1),Vector3i(-38,-13,1),
	Vector3i(-36,-4,0),Vector3i(-32,4,1),Vector3i(-26,15,0),
	Vector3i(-22,3,0),Vector3i(-14,4,1),
	Vector3i(48,12,0),Vector3i(42,-9,1),Vector3i(35,16,0),
	Vector3i(36,6,1),Vector3i(34,-7,0),Vector3i(22,-18,1),
	Vector3i(24,5,1),Vector3i(14,-4,0),
	# Broken field boundaries on the outer approach. Leave both the
	# roadway and the gaps between the farm plots open to movement.
	Vector3i(-66,-4,1),Vector3i(-62,4,0),Vector3i(-64,-14,0),
	Vector3i(-64,15,0),Vector3i(-61,21,1),Vector3i(-56,-6,1),
	Vector3i(66,4,0),Vector3i(62,-5,1),Vector3i(64,16,1),
	Vector3i(67,-15,0),Vector3i(63,-21,1),Vector3i(56,6,0),
	# Stagger the outer farm boundaries on both sides of the approach.
	# The road and the gaps between plots remain passable.
	Vector3i(-73,-5,1),Vector3i(-71,4,0),Vector3i(-75,8,1),
	Vector3i(-68,10,0),Vector3i(-77,-10,0),
	Vector3i(-74,26,0),Vector3i(-69,32,1),Vector3i(-64,27,0)
]
const SIZE=Vector2(1.08,4.15)

static func index_scene(s):
	for site in SECTIONS:
		var point=Vector2(site.x,site.y)
		var r=Rect2(point-SIZE*.5,SIZE)
		s._mark(r.grow(1.63),false)
		s._mark(r.grow(.25),true)

static func seats(s,b,unique):
	for site in SECTIONS:
		var point=Vector2(site.x,site.y)
		var r=Rect2(point-SIZE*.5,SIZE)
		for side in [-1.,1.]:
			for offset in [-1.16,1.16]:
				var p=point+Vector2(1.38*side,offset)
				b.add(s,p,"柴垛旁" if site.z else "石墙旁",unique,Vector2.RIGHT*side,r)

# Bake the scenery in one vertex-coloured surface. No per-object draws.
static func piece(tool,box,p:Vector3,size:Vector3,tint:Color,yaw=.0):
	var basis=Basis(Vector3.UP,yaw)
	tool.set_color(tint)
	for i in box[Mesh.ARRAY_INDEX]:
		tool.set_normal(basis*box[Mesh.ARRAY_NORMAL][i])
		tool.add_vertex(p+basis*(box[Mesh.ARRAY_VERTEX][i]*size))

static func build():
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box=BoxMesh.new().get_mesh_arrays()
	var rng=RandomNumberGenerator.new()
	rng.seed=9381
	for site in SECTIONS:
		var pt=Vector3(site.x,0.,site.y)
		piece(tool,box,pt+Vector3.UP*.018,Vector3(1.22,.038,4.31),Color("403a30"))
		if site.z:
			for i in 5:
				for side in [-1.,1.]:
					var p=pt+Vector3(side*.225,.11+i*.215,rng.randf_range(-.09,.09))
					var size=Vector3(.419,.207,rng.randf_range(3.61,4.12))
					piece(tool,box,p,size,Color("805f41")*rng.randf_range(.74,1.17),rng.randf_range(-.018,.018))
					for tip in [-1.,1.]:
						piece(tool,box,p+Vector3(0.,.0,tip*size.z*.5),Vector3(.367,.165,.028),Color("b18e62"))
			for i in [-1.,1.]:
				for side in [-1.,1.]:
					piece(tool,box,pt+Vector3(.52*side,.57,1.33*i),Vector3(.103,1.14,.14),Color("594736"))
		else:
			piece(tool,box,pt+Vector3.UP*.497,Vector3(.803,.995,4.07),Color("675f54"))
			for row in 4:
				var count=5+row%2
				var length=4.18/count
				for i in count:
					var p=pt+Vector3(.0,.14+row*.279,(i+.5)*length-2.09)
					piece(tool,box,p,Vector3(rng.randf_range(.89,1.03),.27,length-.026),Color("938b79")*rng.randf_range(.77,1.09),rng.randf_range(-.053,.053))
			for i in 5:
				piece(tool,box,pt+Vector3(.0,1.153,(i-2)*.839),Vector3(1.059,.09,.826),Color("a09c8b"))
	var mesh=MeshInstance3D.new()
	mesh.name="GardenWalls"
	mesh.mesh=tool.commit()
	return mesh
