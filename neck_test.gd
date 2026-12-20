extends SceneTree

# The neck is baked into the jacket mesh, yet the shader binds its upper
# ring to the head. Check the actual vertex tags and attachment points of
# every exported uniform at both levels of detail.
func check_mesh(id:int):
	var mesh=load("res://assets/company/field_%d.res"%id)
	var a=mesh.surface_get_arrays(0)
	var uv=a[Mesh.ARRAY_TEX_UV]
	var mat=a[Mesh.ARRAY_TEX_UV2]
	var vertices=a[Mesh.ARRAY_VERTEX]
	var lower={}
	var upper={}
	var collar=AABB()
	var face=AABB()
	for i in vertices.size():
		var part=roundi(fmod(uv[i].x,16.))
		var kind=roundi(mat[i].x)
		var p=vertices[i]
		if part==0 and kind==1:
			if p.y>1.55:
				assert(is_equal_approx(p.y,1.630))
				upper[p]=true
			else:
				assert(is_equal_approx(p.y,1.478))
				lower[p]=true
		elif part==6 and kind==1 and absf(p.y-1.63)<.06:
			face=AABB(p,Vector3.ZERO) if face==AABB() else face.expand(p)
		elif part==0 and kind==2 and p.y>1.4:
			collar=AABB(p,Vector3.ZERO) if collar==AABB() else collar.expand(p)
	assert(upper.size()>=6 and upper.size()==lower.size())
	var attachment=Vector3(.017,1.630,.0)
	assert(collar.has_point(Vector3(.0,1.478,.0)))
	assert(face.has_point(attachment))
	for point in upper:
		assert(point.distance_to(attachment)<.086)
		assert(face.has_point(attachment.lerp(point,.80)))
	for point in lower:assert(collar.has_point(point))

func _initialize():
	for id in 12:check_mesh(id)
	print("Head, neck and collar sockets on 12 uniform meshes PASS")
	quit()
