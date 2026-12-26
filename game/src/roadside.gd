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
	for site in s.roadside:
		var point=Vector2(site.x,site.y)
		var r=Rect2(point-SIZE*.5,SIZE)
		s._mark(r.grow(1.63),false)
		s._mark(r.grow(.25),true)

static func seats(s,b,unique):
	for site in s.roadside:
		var point=Vector2(site.x,site.y)
		var r=Rect2(point-SIZE*.5,SIZE)
		for side in [-1.,1.]:
			var normal=Vector2.RIGHT*side
			b.add_front(s,point+normal*1.38,normal,["石墙旁","柴垛旁","弹药箱旁","木障旁"][site.z],r,unique)

# Bake the scenery in one vertex-coloured surface. No per-object draws.
static func piece(tool,box,p:Vector3,size:Vector3,tint:Color,yaw=.0):
	var basis=Basis(Vector3.UP,yaw)
	tool.set_color(tint)
	for i in box[Mesh.ARRAY_INDEX]:
		tool.set_normal(basis*box[Mesh.ARRAY_NORMAL][i])
		tool.add_vertex(p+basis*(box[Mesh.ARRAY_VERTEX][i]*size))

static func build(piles=SECTIONS,broken={}):
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box=BoxMesh.new().get_mesh_arrays()
	var rng=RandomNumberGenerator.new()
	rng.seed=9381
	for site in piles:
		var pt=Vector3(site.x,0.,site.y)
		rng.seed=9381+site.x*191+site.y
		piece(tool,box,pt+Vector3.UP*.018,Vector3(1.22,.038,4.31),Color("403a30"))
		if broken.has(Vector2(site.x,site.y)):
			for j in 21:
				var v=pt+Vector3(rng.randf_range(-1.,1.),.066,rng.randf_range(-2.3,2.3))
				piece(tool,box,v,Vector3(.11,.12,rng.randf_range(.18,1.05)),Color("534130")*rng.randf_range(.48,1.45),j*.56)
			continue
		if site.z==3:
			# Field gate infilled with split timber and brush.
			for k in 4:
				var p=pt+Vector3(.0,.56,k*1.31-1.96)
				piece(tool,box,p,Vector3(.185,1.19,.185),Color("554330"))
			for i in 5:
				var p=pt+Vector3(-.14,.17+.186*i,.01)
				piece(tool,box,p,Vector3(.143,.16,4.09),Color("785b3e")*rng.randf_range(.73,1.22))
			for j in 31:
				var p=pt+Vector3(.18,rng.randf_range(.07,.51),rng.randf_range(-1.48,1.48))
				piece(tool,box,p,Vector3(.064,.10,1.17),Color("4b482c")*rng.randf_range(.63,1.41),rng.randf_range(-.33,.41))
			continue
		if site.z==2:
			for n in 4:
				for i in (2 if n==0 else 3):
					var v=pt+Vector3(0.,.173+.35*i,n-1.5)
					piece(tool,box,v,Vector3(.86,.343,.95),Color("665839")*rng.randf_range(.73,1.18))
					for side in [-1.,1.]:
						piece(tool,box,v+Vector3(0,0,side*.32),Vector3(.878,.352,.061),Color("363526"))
						piece(tool,box,v+Vector3(side*.434,0,0),Vector3(.019,.114,.36),Color("bfaa69"))
			continue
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
