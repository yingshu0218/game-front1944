extends RefCounted
## Low scenery unique to the short snow-street scenario. Simulation footprints
## and the visible props come from the same layout in both seasons.
const TYPES=["沙袋","石墙","木箱"]
const PITCH=1.46
const ROWS=[
	[-29.37,-5.84,2,2],[-27.75,-2.16,0,3],[-27.26,1.66,1,2],[-28.94,4.47,0,2],
	[28.36,-4.73,1,2],[26.63,-1.03,0,3],[26.0,2.77,2,2],[25.08,5.94,0,2]]
static func prepare(s):
	var b=s.behavior
	b.street_start=b.spots.size()
	var unique={}
	for row in ROWS:
		var team=int(row[0]>0.)
		var half0=row[3]*PITCH*.5
		b.limits[team].append(Vector3(absf(row[0]),row[1],half0))
	for row in ROWS:
		var team=int(row[0]>0.)
		var direction=team*2.-1.
		for i in row[3]:
			var p=Vector2(row[0]+direction*1.03,row[1]+PITCH*(i+.5-row[3]*.5))
			p=b.clamp_street(p,team)
			b.add(s,p,TYPES[row[2]],unique,Vector2(direction,0.))

static func ground_shade():
	var quad=PlaneMesh.new()
	quad.size=Vector2.ONE
	var batch=MultiMesh.new()
	batch.mesh=quad
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=true
	batch.instance_count=ROWS.size()
	batch.custom_aabb=AABB(Vector3(-35.,-1.,-11.),Vector3(70.,3.,22.))
	for k in ROWS.size():
		var row=ROWS[k]
		batch.set_instance_transform(k,Transform3D(Basis.IDENTITY,Vector3(row[0],.024,row[1])))
		batch.set_instance_custom_data(k,Color(.343,row[3]*PITCH*.5-.032,0.,0.))
	var inst=MultiMeshInstance3D.new()
	inst.multimesh=batch
	inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shader=ShaderMaterial.new()
	shader.shader=preload("res://src/street_base.gdshader")
	inst.material_override=shader
	return inst
