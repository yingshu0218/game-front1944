extends Node3D
## Seasonal set dressing is isolated from map data and simulation RNG.
## The sunny snow shadow texture is baked using these exact eight meshes.
const WOOD=preload("res://assets/boughs.glb")
const ROOTS=preload("res://assets/winter.json")
var orchard
var margin
var planted=0
var winter=true
var branches=ShaderMaterial.new()
func prepare(view):
	var forms=WOOD.instantiate()
	var cells={}
	for r in ROOTS.data:
		var variant=int(r[0])
		# Retain automatic culling in close-up views without a node per tree.
		var cell=Vector3i(variant,floori(r[1]/98.),floori(r[2]/98.))
		if not cells.has(cell):cells[cell]=[]
		cells[cell].append(Transform3D(Basis(Vector3.UP,r[4]).scaled(Vector3.ONE*r[3]),Vector3(r[1],0.,r[2])))
		planted+=1
	branches.shader=preload("res://src/bark.gdshader")
	branches.set_shader_parameter("flecks",preload("res://assets/mottle.png"))
	view.cutaways.append(branches)
	for cell in cells:
		var node=MultiMeshInstance3D.new()
		var batch=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.mesh=forms.get_child(cell.x).mesh
		batch.instance_count=cells[cell].size()
		for i in batch.instance_count:batch.set_instance_transform(i,cells[cell][i])
		node.multimesh=batch
		node.material_override=branches
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	forms.free()

func apply(view,snow:bool):
	winter=snow
	visible=winter
	view.ranks.mist_on=winter
	view.ranks.vapour_node.visible=winter
	orchard.visible=not snow
	margin.albedo_color=Color("bac6cc") if snow else Color("80804d")
	var amount=1. if snow else 0.
	for mat in view.cutaways:mat.set_shader_parameter("winter",amount)
	for mat in [view.soil_mat,view.aftermath.flash_mat,view.meadow.shader,view.tracks.material,view.skies.storm,view.ranks.mat,view.marchers.mat,view.ranks.distant,view.marchers.distant]:
		mat.set_shader_parameter("winter",amount)
	view.fleet_view.set_season(snow)
	view.skies.winter=snow
	view.skies.last=Vector3.ZERO
	if view.model:view.skies.apply(view,0.)
