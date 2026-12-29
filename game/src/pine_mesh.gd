extends "res://src/ridge_mesh.gd"
## The perimeter of the clearing is dense, with bare trunks in the blast
## zone. Only surveyed stumps and fallen trees occupy the fighting lanes.
const Pine=preload("res://src/pine_line.gd")

func plant(parent):
	rng.seed=441217
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	soil.fill(Color(.0,.0,.0,.0))
	for path in [[[-82,11],[-67,14],[-47,1],[-29,-3],[-14,0],[-6,0]],
			[[9,-1],[21,4],[36,12],[48,14],[71,32]],
			[[22,4],[16,12],[16,24],[8,30]],[[21,4],[21,-11],[12,-16]]]:
		for i in range(1,path.size()):
			var a=Vector2(path[i-1][0],path[i-1][1])
			var b=Vector2(path[i][0],path[i][1])
			brush(a,b,1.75,Color(.91,.27,.67,.0))
	for st in Pine.TIMBER:
		var at=Vector2(st.x,st.y)
		var span=Road.SPANS[st.z]
		var axis=Vector2.DOWN if span.x<span.y else Vector2.RIGHT
		var edge=axis*(maxf(span.x,span.y)*.5-.175)
		brush(at-edge,at+edge,1.43,Color(.72,.86,.4,.0))
	for r in Pine.SECTIONS:
		var a=Vector2(r.x,r.y-r.z*.5)
		brush(a,a+Vector2.DOWN*r.z,2.65,Color(.96,.8,.22,.13))
	trench_art(parent,Pine,.0)
	finish(parent,"TrenchBoards")
	for row in Pine.CRATERS+Pine.OUTER:crater(row,Pine)
	for st in Pine.STUMPS:trunk(Vector2(st[0],st[1]),false,Pine)
	finish(parent,"Shellfield")
	for st in Pine.PINES:
		var p=Vector2(st[0],st[1])
		trunk(p,true,Pine)
		brush(p,p,2.78,Color(.41,.62,.21,.0))
	for side in [-1.,1.]:
		for i in 385:
			var x=rng.randf_range(-342.,86.)
			var rim=54.+3.*sin(.11*x)+2.*sin(x*.069+side)
			trunk(Vector2(x,side*(rim+rng.randf_range(0.,27.))),true,Pine)
		for i in 82:
			var x=rng.randf_range(37.,84.) if side>0. else rng.randf_range(-366.,-328.)
			var z=rng.randf_range(-51.,51.)
			if side>0. and absf(z-.62*(x-26.))<4.:continue
			trunk(Vector2(x,z),true,Pine)
	soil.generate_mipmaps()
	finish(parent,"PineWood")
