extends SceneTree
## Exercise observed explosions through the game event and render paths.
const Arms=preload("res://src/battle_support.gd")

func _initialize():run.call_deferred()

func run():
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.silence()
	game.sound=false
	game.handle(game.keyboard(KEY_3))
	game.handle("play")
	game.handle("pause")
	var s=game.s
	var f=game.f
	var fx=f.blasts
	var p=Vector2(19.,-21.)
	var floor_y=s.site.ground(p)
	assert(floor_y>1.)
	s.step()
	s.events.clear()
	f.focus=p
	f.zoom=24.
	f.target_zoom=f.zoom
	f.vision.update(s,0,true)
	assert(f.vision.enabled)
	# An enemy burst outside observation creates no transient evidence.
	var hidden=Vector2(110.,74.)
	assert(not f.vision.visible_at(s,hidden))
	s.events.append(["tank_bloom",hidden,true,1,0,Arms.GUN,s.tick,1.])
	game.paint(.0,.0,.0)
	assert(fx.impulses.is_empty() and fx.lit==0)
	game.handle("fog")
	s.support.detonate(s,Arms.p3(s,p,.58),Arms.MORTAR,1)
	var state=s.rng.state
	var cloud=s.sight.smoke.back()
	var health=s.support.armor[0].hp
	game.paint(.0,.0,.0)
	assert(fx.impulses.size()==1 and fx.impulses[0].kind==Arms.MORTAR)
	assert(is_equal_approx(fx.impulses[0].source.y,floor_y+.58))
	assert(is_equal_approx(cloud.height,fx.impulses[0].source.y))
	var count=fx.clouds.visible_instance_count
	var sparks=fx.lights.visible_instance_count
	assert(count>10 and sparks>0 and fx.low.visible_instance_count>0)
	assert(fx.lit==1 and fx.flashes[0].visible and fx.flashes[0].position.y>floor_y)
	var energy=fx.flashes[0].light_energy
	assert(energy>0. and fx.flashes.size()==fx.FLASH_LIMIT)
	var when=fx.impulses[0].born
	for i in 4:f.sync(.0)
	assert(fx.flashes[0].light_energy==energy)
	assert(fx.impulses[0].born==when and count==fx.clouds.visible_instance_count and sparks==fx.lights.visible_instance_count)
	assert(s.rng.state==state and s.support.armor[0].hp==health and cloud.at==p and cloud.radius==.0)
	f.focus=Vector2(-100.,0.)
	f.set_view(.0,true)
	assert(fx.lights.visible_instance_count==0 and not fx.flashes[0].visible)
	f.focus=p
	f.set_view(.0,true)
	assert(fx.lights.visible_instance_count==sparks and fx.flashes[0].visible)
	f.quality(true)
	f.sync(.0)
	assert(fx.grit.visible_instance_count==0 and fx.clouds.visible_instance_count<count)
	for i in 8:
		s.tick+=1
		s.support.advance(s)
	f.sync(.5)
	assert(fx.lights.visible_instance_count==0 and f.haze.mist.visible_instance_count>0)
	assert(fx.lit==0 and not fx.flashes[0].visible)
	var near_count=f.haze.mist.visible_instance_count
	assert(near_count>cloud.parts.size())
	var snapshot=cloud.parts[0].at
	var zoom=f.zoom
	f.zoom=48.
	f.sync(.5)
	assert(f.haze.mist.visible_instance_count>0 and f.haze.mist.visible_instance_count<near_count)
	f.zoom=zoom
	f.sync(.5)
	assert(near_count==f.haze.mist.visible_instance_count and snapshot==cloud.parts[0].at)
	f.quality(false)
	print("Local flash, smoke continuity and web detail on pause PASS")
	for i in 40:
		s.tick+=1
		s.support.advance(s)
	f.sync(.0)
	assert(fx.impulses.is_empty() and fx.clouds.visible_instance_count==0 and s.sight.smoke.is_empty())
	assert(not s.air.plumes.is_empty() and f.haze.mist.visible_instance_count>0)
	s.tick+=30
	s.support.advance(s)
	f.sync(.0)
	assert(s.air.plumes.is_empty() and f.haze.mist.visible_instance_count==0)
	print("Visibility, elevation, pause, detail levels and dissipating smoke PASS")
	# A long engine frame can deliver more than one tick at once.
	for i in 19:
		fx.erupt(f,p+Vector2.RIGHT*.23*i,floor_y+1.,s.tick-2,Arms.WRECK)
	f.sync(.6)
	assert(fx.impulses.size()==fx.LIMIT and fx.lights.visible_instance_count>0)
	assert(fx.lit==fx.FLASH_LIMIT)
	for batch in [fx.grit,fx.lights,fx.low,fx.clouds]:
		assert(batch.visible_instance_count>0 and batch.visible_instance_count<=batch.instance_count)
	f.change_side(1)
	for lamp in fx.flashes:assert(not lamp.visible)
	assert(fx.impulses.is_empty() and fx.lights.visible_instance_count==0 and f.skies.glow==Vector4.ZERO)
	game.handle("home")
	game.handle("yes")
	game.handle("reinforce")
	game.silence()
	await create_timer(.33).timeout
	game.handle("play")
	game.handle("pause")
	s=game.s
	assert(not s.support)
	s.step()
	s.events.clear()
	if f.vision.enabled:game.handle("fog")
	f.focus=p
	s.events.append(["blast",p,floor_y+.13,0,0,0,s.tick])
	game.paint(.0,.31,.0)
	assert(fx.impulses.size()==1 and fx.lights.visible_instance_count>0)
	assert(fx.impulses.front().kind==fx.GRENADE and is_equal_approx(f.stains.back().position.y,floor_y+.041))
	game.handle("restart")
	game.handle("yes")
	assert(fx.lit==0)
	assert(fx.impulses.is_empty() and fx.lights.visible_instance_count==0 and f.haze.mist.visible_instance_count==0)
	print("Burst capacity, perspective change, infantry-only grenade and restart PASS")
	game.silence()
	await create_timer(.34).timeout
	game.queue_free()
	await process_frame
	await create_timer(.4).timeout
	quit()
