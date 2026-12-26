extends ColorRect
## Orthographic projection makes the affine map exact at ground level.
## Camera changes only update these three uniforms, even on pause.
var shader=ShaderMaterial.new()
var field:ImageTexture
var pick:ImageTexture
var version:=-1
var picking:=false

func _ready():
	shader.shader=preload("res://src/field_veil.gdshader")
	material=shader
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible=false

func refresh(app):
	var f=app.f
	var v=f.vision
	visible=v.active and (v.fog or (v.outline and not app.clean)) and not app.menu
	shader.set_shader_parameter("fog_active",v.enabled)
	if not visible:return
	var dir=f.camera.project_ray_normal(Vector2.ZERO)
	shader.set_shader_parameter("rise",Vector2(dir.x,dir.z)/dir.y if f.coast.visible else Vector2.ZERO)
	var origin=f.plane(Vector2.ZERO)
	shader.set_shader_parameter("corner",origin)
	shader.set_shader_parameter("across",f.plane(Vector2(size.x,0.))-origin)
	shader.set_shader_parameter("down_map",f.plane(Vector2(0.,size.y))-origin)
	if version!=v.generation:
		var pixels=v.mask()
		if field:field.update(pixels)
		else:
			field=ImageTexture.create_from_image(pixels)
			shader.set_shader_parameter("reconnaissance",field)
		version=v.generation
	picking=v.outline and not app.clean
	shader.set_shader_parameter("inspect",picking)
	if not picking:return
	var ids=[]
	if app.individual:ids.append(f.actor.identity)
	else:
		var group=app.s.groups[app.team][3] if app.view==app.CARE else app.unit()
		if app.following and app.following.kind!=3:group=app.following.unit
		for m in group.people:ids.append(m.identity)
	if pick and v.selected==ids and v.rendered==version:return
	var chosen=v.selection(ids)
	if pick:pick.update(chosen)
	else:
		pick=ImageTexture.create_from_image(chosen)
		shader.set_shader_parameter("selected_view",pick)
	shader.set_shader_parameter("tint",Vector3(.32,.85,1.) if app.team==0 else Vector3(1.,.72,.38))
