extends SceneTree
# Use live render rows, including rows recycled when a view changes scale.
# The boot projection stays at ground level even as the torso rises.
const Match=preload("res://src/simulation.gd")
const People=preload("res://src/ranks.gd")

func _initialize():
	check_terrain.call_deferred()

func check_terrain():
	var view=People.new()
	root.add_child(view)
	for scenario in [Match.VILLAGE,Match.RIDGE]:
		var sim=Match.new(scenario)
		sim.start(194407)
		var depressed=0
		var flat=0
		var planted=0
		var leads={}
		var mobile=0
		var anchors=0
		for tick in 23:
			sim.step()
			sim.events.clear()
			if not tick in [0,9,22]:continue
			var close_rows={}
			for compact in [false,true]:
				view.set_compact(compact)
				for alpha in [.0,.23,.5,.77,1.]:
					view.sync(sim,alpha,-1.,Vector2.ZERO,320.,.0 if compact else 295.)
					for i in view.contacts.visible_instance_count:
						var index=i*16
						var at=Vector2(view.pads[index+3],view.pads[index+11])
						var ground=sim.site.ground(at)
						assert(absf(view.pads[index+7]-ground-.022)<.001)
						if ground<-.08:depressed+=1
						elif absf(ground)<.001:flat+=1
						var row=i*People.ROW_BYTES
						if view.pixels[row+104]>201:planted+=1
						leads[view.pixels[row+112]]=true
						if view.pixels[row+115]>192:mobile+=1
						# A zoom change cannot release or resample a planted boot.
						var key=Vector2i(i,roundi(alpha*100.))
						var both=PackedByteArray()
						for base in [row+16,row+20]:
							if view.pixels[base+3]>0:
								anchors+=1
								both.append_array(view.pixels.slice(base,base+4))
							else:both.append(0)
						if compact:assert(close_rows[key]==both)
						else:close_rows[key]=both
		assert(depressed>0 and flat>0 and planted>0)
		assert(leads.has(0) and leads.has(254) and mobile>0)
		assert(anchors>0)
		print("Shared near and distant boot contacts ",anchors," PASS")
		print("Terrain ",scenario," contact rows over depressions ",depressed,", flat ",flat,", planted ",planted," PASS")
	view.queue_free()
	await process_frame
	quit()
