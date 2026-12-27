extends SceneTree
## These tests deliberately do not instantiate a camera or renderer.
const Sim=preload("res://src/simulation.gd")
const Air=preload("res://src/smoke_field.gd")
const Arms=preload("res://src/battle_support.gd")
const Surface=Air.Surface
const Layer=Air.Layer

func ground_at(s,x:float,z:float):
	return Arms.p3(s,Vector2(x,z),.17)

func field(scene:int,reinforced=true):
	var s=Sim.new(scene)
	s.start(194407,.0,reinforced)
	return s

func advance_to(s,tick:int):
	while s.tick<tick:
		s.tick+=1
		s.air.advance(s,s.support.wind if s.support else Air.DEFAULT_WIND)

func _initialize():
	var s=field(Sim.RIDGE)
	var x=s.support
	var at=ground_at(s,-85.,-51.)
	var left=Vector2(at.x-10.,at.z)
	var right=left+Vector2.RIGHT*20.
	var initial=s.rng.state
	x.wind=Vector2(1.,.0)
	x.detonate(s,at,Arms.GUN,1)
	var c=s.air.plumes.front()
	assert(c.material==Surface.LOAM and c.life==59 and c.linger==99)
	advance_to(s,18)
	assert(s.sight.smoke.size()==1 and not s.sight.observed(left,right))
	var crown=c.parts[1]
	var skirt=c.parts[0]
	assert(crown.layer==Layer.CROWN and crown.at.y>skirt.at.y+1.)
	assert(crown.flow.length()>skirt.flow.length())
	var high=crown.at
	var old=c.at
	var spin=crown.spin
	s.air.advance(s,x.wind)
	assert(high==crown.at and spin==crown.spin and c.at==old)
	x.wind=Vector2(-1.,.0)
	advance_to(s,19)
	assert(c.at.x<old.x and c.at.distance_to(old)<.1 and crown.previous==high)
	advance_to(s,32)
	assert(crown.flow.x<-.1)
	advance_to(s,60)
	assert(s.sight.smoke.is_empty() and s.sight.observed(left,right))
	assert(s.air.plumes.has(c) and c.radius==.0 and s.rng.state==initial)
	advance_to(s,99)
	assert(s.air.plumes.is_empty())
	print("Wind shear, change of direction, paused tick, thinning and expiry PASS")

	# An impulse strikes existing particles on the near side; the distant
	# cloud is unaffected. Even a grenade can move an artillery cloud.
	var near=s.air.burst(s,at,Arms.MORTAR,Surface.LOAM)
	var far=s.air.burst(s,at+Vector3.RIGHT*30.,0,Surface.LOAM)
	advance_to(s,110)
	var particle=near.parts[3]
	var old_velocity=particle.velocity
	var other_velocity=far.parts[2].velocity
	var hit=particle.at-Vector3.RIGHT*1.6
	var grenade=s.Grenades.Flight.new()
	grenade.position=hit
	s.grenades.explode(s,grenade)
	assert(particle.velocity.x>old_velocity.x+1. and particle.stir>.1)
	assert(far.parts[2].velocity==other_velocity and far.parts[2].stir==.0)
	var energy=particle.stir
	advance_to(s,124)
	assert(particle.stir<energy*.2)
	print("Local pressure, distant control, grenade coupling and damping PASS")

	s=field(Sim.COAST)
	x=s.support
	assert(Air.surface(s,ground_at(s,-118.,1.))==Surface.SURF)
	assert(Air.surface(s,ground_at(s,-94.,-10.))==Surface.SAND)
	assert(Air.surface(s,ground_at(s,-8.,-24.))==Surface.MASONRY)
	assert(Air.surface(s,at,s.Grenades.TIMBER)==Surface.TIMBER)
	var v=x.armor[0]
	v.at=Vector2(-94.,-10.)
	v.before=v.at
	v.angle=.0
	s.tick=2
	var road=ground_at(s,v.at.x,v.at.y)
	var bank=s.air.burst(s,road,Arms.GUN,Surface.SAND)
	var plus=bank.parts[0]
	var minus=bank.parts[3]
	var upper=bank.parts[1]
	var rear=bank.parts[6]
	plus.at=road+Vector3(.81,.12,.73)
	minus.at=road+Vector3(.81,.12,-.73)
	rear.at=road+Vector3(-2.98,.12,.71)
	upper.at=road+Vector3.UP*6.
	for puff in [plus,minus,upper,rear]:puff.velocity=Vector3.ZERO
	s.air.vehicle(s,v)
	assert(s.air.trails.is_empty() and plus.velocity==Vector3.ZERO)
	v.before=v.at-Vector2.RIGHT*.41
	s.air.vehicle(s,v)
	assert(s.air.trails.size()==2 and plus.velocity.z>1. and minus.velocity.z< -1.)
	assert(plus.angular*minus.angular<.0 and rear.velocity.z<.0 and rear.velocity.y>.5)
	assert(upper.velocity==Vector3.ZERO and upper.stir==.0)
	advance_to(s,8)
	assert(plus.at.z-minus.at.z>2.)
	v.before=v.at
	s.air.vehicle(s,v)
	assert(s.air.trails.size()==2)
	v.hp=.0
	v.destroyed=s.tick
	s.air.vehicle(s,v)
	assert(s.air.trails.back().layer==Layer.STACK and s.air.trails.back().material==Surface.FUEL)
	print("Coastal surfaces, stationary vehicle, bow split, wake and wreck PASS")

	s=field(Sim.VILLAGE,false)
	grenade.position=ground_at(s,-38.,-5.)
	s.grenades.explode(s,grenade)
	assert(s.air.plumes.size()==1 and s.air.plumes.front().material==Surface.SNOW)
	assert(s.sight.smoke.is_empty())
	for i in 35:s.step()
	assert(not s.air.plumes.is_empty())
	for i in 11:s.step()
	assert(s.air.plumes.is_empty())
	for i in 39:s.air.burst(s,at,0,Surface.SNOW)
	for i in 38:s.air.discharge(s,at,at+Vector3.RIGHT,0,true)
	assert(s.air.plumes.size()==Air.MAX_PLUMES and s.air.trails.size()==Air.MAX_TRAILS)
	advance_to(s,s.tick+160)
	assert(s.air.plumes.is_empty() and s.air.trails.is_empty())
	print("Infantry-only snow, bounded particles and cleanup PASS")
	quit()
