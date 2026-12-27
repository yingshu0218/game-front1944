extends SceneTree
const Sim=preload("res://src/simulation.gd")
const Ranks=preload("res://src/ranks.gd")
const Gear=Sim.Gear
const Landing=Sim.Contact.Landing

# Read the very same local-space muzzle and weight as both mesh shaders.
func visible(s,m,alpha:float)->Vector3:
	var id=Gear.build_id(m)
	var wide=Gear.width(id)
	var high=Gear.height(id)
	var pixels=PackedByteArray()
	pixels.resize(Ranks.ROW_BYTES)
	var base=s.site.ground(m.at)
	Ranks.write_bore(pixels,0,s,m,m.at,m.heading,base,wide,high,1.,alpha)
	assert(pixels[125]==255)
	var offset=Vector2(pixels[128],pixels[130]-127).rotated(m.heading)*(.01*wide)
	return Vector3(m.at.x+offset.x,base+pixels[129]*.01*high,m.at.y+offset.y)

func blend():
	var s=Sim.new()
	for team in 2:
		var u=s.spawn(team,Sim.Roster.INF,Vector2(-82.+team*104.,-96.),0)
		var m=u.people[0]
		m.at=u.pos
		m.heading=PI if team else .0
		m.aim_at=m.at+Vector2.from_angle(m.heading)*68.
		var action=m.action
		for kit in Gear.BARREL.size():
			Gear.equip(m,kit)
			m.motion=Vector4.ZERO
			m.previous_pose=m.motion
			action.old_high=Vector4(1,0,0,0)
			action.high=Vector4(0,0,0,1)
			var last=INF
			for a in [.0,.25,.5,.75,1.]:
				var actual=visible(s,m,a)
				var depth=lerpf(.04,1.,a)
				assert(actual.distance_to(Landing.muzzle(s,m,m.at,68.,depth))<.012)
				assert(actual.y<last)
				last=actual.y
			action.high=Vector4(0,0,1,0)
			assert(visible(s,m,1.).distance_to(Landing.muzzle(s,m,m.at,68.,1.17))<.012)
			action.high=Vector4.ZERO
			m.motion.y=1.
			assert(visible(s,m,1.).distance_to(Landing.muzzle(s,m,m.at,68.,2.58))<.012)

# Simulate a committed shot while the locomotion layer still reads
# standing. Match the pre-fire bore, physical flight and flash even
# when the pose is released immediately after the shot.
func release_pose(team:int,mode:Vector4,blocked:bool):
	var s=Sim.new()
	s.rng.seed=155
	for side in 2:
		var group=s.spawn(side,Sim.Roster.INF,Vector2((side-.5)*24.,-96.),0)
		group.auto=false
		for actor in group.people:
			actor.lost=actor!=group.people[0]
			actor.at=group.pos
			actor.prev=actor.at
			actor.slot=Vector2.ZERO
			actor.grenades=0
	s.refresh_numbers()
	s.tick=50
	var u=s.units[team]
	var m=u.people[0]
	var target=s.units[1-team].people[0]
	Gear.equip(m,Sim.Roster.LONG if team else Sim.Roster.SEMI)
	s.contact_system.prepare(s)
	m.aim_at=target.at
	m.heading=m.at.angle_to_point(target.at)
	m.mark=target.identity
	m.rival=m.mark
	m.rival_pos=target.at
	m.lift=1.
	m.until=65
	m.ready=s.tick
	m.sequence_left=1
	m.sight_ticks=15
	m.motion=Vector4.ZERO
	m.action.high=mode
	var expected=visible(s,m,1.)
	var before=m.ammo
	if blocked:
		s.grenades.add(Rect2(-.5,-97.,1.,2.),1.85,Sim.Grenades.STONE)
	s.contact_system.advance(s,u)
	if blocked:
		assert(m.ammo==before and m.fired<s.tick)
		return
	assert(m.ammo==before-1 and m.fired==s.tick)
	assert(m.fired_from.distance_to(expected)<.012)
	m.action.high=Vector4.ZERO
	assert(visible(s,m,.1).distance_to(m.fired_from)<.012)
	for e in s.events:
		if e[0]=="shot":
			assert(e[12].muzzle==m.fired_from)
			return
	assert(false,"No projectile event")

func _initialize():
	blend()
	for side in 2:
		release_pose(side,Vector4(0,0,0,1),false)
		release_pose(side,Vector4(0,0,1,0),false)
		release_pose(side,Vector4(0,0,0,1),true)
	print("Two teams, eight weapon profiles, blended stance, occlusion, shot and flash PASS")
	quit()
