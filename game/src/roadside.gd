extends RefCounted
## One shared footprint list drives the village mesh, navigation and cover.
## The broken garden walls and wood stacks leave the central roadway open.
# Stone returns at garden gates and wood stacked against the farmyards.
# West of the outlying farm the existing hedges are the field boundaries.
const SECTIONS=[
	Vector3i(-56,-13,1),Vector3i(-44,-9,0),Vector3i(-38,18,0),
	Vector3i(-36,24,1),Vector3i(-69,-7,0),Vector3i(-26,-8,0),
	Vector3i(-22,13,1),
	Vector3i(19,-11,0),Vector3i(34,-7,0),Vector3i(36,12,1)
]
const SIZE=Vector2(1.08,4.15)
const Field=preload("res://src/field_debris.gd")
const NAMES=["石墙旁","柴垛旁","弹药箱旁","木障旁","田界石墙","荆篱土堤","倒木","裸岩","荆篱土堤","倒木"]
const SPANS=[SIZE,SIZE,SIZE,SIZE,Vector2(1.06,5.2),Vector2(1.34,6.3),Vector2(1.32,5.65),Vector2(1.62,3.7),Vector2(5.4,1.34),Vector2(4.8,1.32)]
const HEIGHTS=[1.198,1.074,1.074,1.074,1.04,1.12,.98,1.18,1.12,.98]
static func hard(site:Vector3i)->bool:
	return site.z in [0,4,7]

static func footprint(site:Vector3i)->Rect2:
	var size=SPANS[site.z]
	return Rect2(Vector2(site.x,site.y)-size*.5,size)

static func index_scene(s):
	for site in s.roadside:
		var r=footprint(site)
		s._mark(r.grow(1.63),false)
		s._mark(r.grow(.25),true)

static func seats(s,b,unique):
	for site in s.roadside:
		var r=footprint(site)
		for side in [-1.,1.]:
			var normal=(Vector2.RIGHT if r.size.x<r.size.y else Vector2.DOWN)*side
			var reach=minf(r.size.x,r.size.y)*.5+.84
			var p=Vector2(site.x,site.y)+normal*reach
			# A wide outcrop straddling two grid cells can cover both
			# centres. Step clear of the blocked cell, still within arm's reach.
			if site.z>=4 and not s.valid(p):
				for i in 4:
					p+=normal*.115
					if s.valid(p):break
			b.add_front(s,p,normal,NAMES[site.z],r,unique)

# Bake the scenery in one vertex-coloured surface. No per-object draws.
static func piece(tool,box,p:Vector3,size:Vector3,tint:Color,yaw=.0):
	var basis=Basis(Vector3.UP,yaw)
	tool.set_color(tint)
	for i in box[Mesh.ARRAY_INDEX]:
		tool.set_normal(basis*box[Mesh.ARRAY_NORMAL][i])
		tool.add_vertex(p+basis*(box[Mesh.ARRAY_VERTEX][i]*size))

static func build(piles=SECTIONS,broken={},map=null,orchard=false):
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box=BoxMesh.new().get_mesh_arrays()
	var rng=RandomNumberGenerator.new()
	rng.seed=9381
	var debris=Field.new(tool,rng)
	for site in piles:
		var center=Vector2(site.x,site.y)
		var y=map.grade(center) if map else .0
		var pt=Vector3(site.x,y,site.y)
		rng.seed=9381+site.x*191+site.y
		if site.z>=4 and not broken.has(center):
			debris.build(site.z,pt,SPANS[site.z],HEIGHTS[site.z])
			continue
		if not broken.has(center):piece(tool,box,pt-Vector3.UP*.14,Vector3(1.04,.31,4.096),Color("403a30"))
		if broken.has(Vector2(site.x,site.y)):
			for j in 21:
				var v=pt+Vector3(rng.randf_range(-1.,1.),.066,rng.randf_range(-2.3,2.3))
				if map:v.y=map.ground(Vector2(v.x,v.z))+.05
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
	if map:
		if orchard:debris.orchard(map)
		for site in piles:
			if site.z>=4:debris.fringe(map,site,SPANS[site.z],not orchard)
	var mesh=MeshInstance3D.new()
	mesh.name="GardenWalls"
	mesh.mesh=tool.commit()
	return mesh
