extends SceneTree
## Exercise ordinary unit decisions with isolated obstacles, without
## changing either shipped battlefield or its deployments.
const S=preload("res://src/simulation.gd")
const B=preload("res://src/behavior.gd")
const O=Vector2(-40.,-82.)

class Ground:
	const TITLE="测试"
	const TARGET="区域"
	const SECTIONS=[]
	const ATTACK=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
	func ground(_p):return .0
	func terrain():return {"buildings":[],"turns":{},"trees":[],"shelter":[]}

func fixture(team:int,count:int,attack:bool):
	var s=S.new(912,Ground.new())
	s.rng.seed=13
	s.behavior=B.new()
	var u=s.spawn(team,0,O,1)
	u.people.resize(count)
	var axis=Vector2.RIGHT if team==0 else Vector2.LEFT
	for i in count:
		var m=u.people[i]
		m.slot=Vector2.ZERO
		m.at=O
		m.prev=O
		m.nerve=1.
		m.stamina=1.
	s.spawn(1-team,0,Vector2(125.,93.),1).waiting=true
	s.refresh_numbers()
	s.contact_system.prepare(s)
	if attack:
		s.groups[team].append(u)
		assert(s.set_objective([u],O+axis*60.,team)==1)
	u.contact=true
	u.alert=420
	u.last_focus=O+axis*64.
	u.look=axis.angle()
	s.tick=50
	s.spacing.prepare(s)
	return s

func wall(s,p:Vector2,axis:Vector2):
	s.behavior.add(s,p,"石墙旁",{},-axis,Rect2(p+axis*1.2-Vector2(.4,2.),Vector2(.8,4.)))

func spread(team:int,axis:Vector2):
	var s=fixture(team,3,true)
	var u=s.units[0]
	var b=s.behavior
	wall(s,O+axis*4.,axis)
	wall(s,O+axis*6.+Vector2.DOWN*12.,axis)
	wall(s,O+axis*6.-Vector2.DOWN*14.,axis)
	wall(s,O+axis*2.,-axis)
	b.corner.index_slots(b)
	var held=u.people[0]
	assert(b.choose(s,u,held,O) and held.seat==0)
	var first=b.spots[held.seat]
	for i in [1,2]:
		var m=u.people[i]
		assert(not b.preview(s,u,m,O).is_finite())
		assert(u.spread.dispatch(s,u,m,true))
		assert(m.seat==i and m.spread_goal==b.spots[i])
		assert(s.spacing.goals[team][m.identity]==m.spread_goal)
		assert(b.screens(i,m.spread_goal,u.last_focus))
	assert(held.seat==0 and b.spots[held.seat]==first and b.taken.size()==3)
	print("Full front, two distinct screened alternatives, exposed side rejected ",team," PASS")

func detour(team:int,axis:Vector2):
	var s=fixture(team,1,false)
	var u=s.units[0]
	var b=s.behavior
	var m=u.people[0]
	var obstacle=O+axis*4.
	s.grid.set_point_solid(s.cell(obstacle))
	s.sight.add(Rect2(obstacle-Vector2(.6,.75),Vector2(1.2,1.5)))
	var target=O+axis*8.
	wall(s,target,axis)
	b.corner.index_slots(b)
	assert(not s.sight.clear(O,target) and not b.preview(s,u,m,O).is_finite())
	assert(u.spread.dispatch(s,u,m,false))
	assert(m.seat==0 and m.detour.size()>=2 and m.detour[-1]==target)
	var offset=.0
	for i in 57:
		s.step()
		s.events.clear()
		offset=maxf(offset,absf(m.at.y-O.y))
		assert(s.valid(m.at) and m.at.distance_to(O)<=s.Default.EXPOSED_REACH)
		assert(m.seat==0)
	assert(offset>.8 and m.settled and s.Default.covered(s,m))
	print("Retained detour, walkable steps, post reached without an attack order ",team," PASS")

func relief(team:int,axis:Vector2):
	var s=fixture(team,3,true)
	var u=s.units[0]
	var b=s.behavior
	var m=u.people[0]
	var other=u.people[1]
	var guard=u.people[2]
	wall(s,O+axis*11.,axis)
	wall(s,O+axis*12.+Vector2.DOWN*5.,axis)
	b.corner.index_slots(b)
	u.aiming=2
	for actor in [m,other]:
		actor.relay_role=S.Relay.SUPPORT
		actor.relay_point=O
		actor.relay_stop=8
		actor.fired=s.tick-4
		actor.aim_at=u.last_focus
	assert(not b.preview(s,u,m,O,false,false,B.OVERWATCH).is_finite())
	assert(not u.spread.alternative(s,u,m))
	guard.mark=99
	guard.aim_at=u.last_focus
	guard.fired_at=u.last_focus
	guard.lift=1.
	guard.fired=s.tick
	assert(m.movement.backed(s,u,m,u.last_focus))
	m.pressure.pinned=true
	assert(not u.spread.alternative(s,u,m))
	m.pressure.clear()
	assert(u.spread.alternative(s,u,m))
	assert(m.seat==0 and m.relay_point==b.spots[0] and m.relay_stop==0)
	assert(not u.spread.alternative(s,u,other) and other.seat<0)
	assert(not S.Default.can_act(s,u,m,.0))
	print("Overwatch waits for relief, then reserves one distant screen ",team," PASS")

func reopen(team:int,axis:Vector2):
	var s=fixture(team,1,false)
	var u=s.units[0]
	var b=s.behavior
	var m=u.people[0]
	wall(s,O+axis*6.,axis)
	wall(s,O+axis*16.,axis)
	b.corner.index_slots(b)
	b.taken[0]=true
	for i in 34:
		s.step()
		s.events.clear()
		assert(m.seat<0 and m.at.distance_to(O)<=s.Default.EXPOSED_REACH)
	assert(m.motion.y>=.76 and S.Default.can_act(s,u,m,.0))
	b.taken.erase(0)
	var started=-1
	for i in 58:
		s.step()
		s.events.clear()
		if started<0 and m.seat>=0:started=i
		if S.Default.seeking(m):assert(not S.Default.can_act(s,u,m,.0))
	assert(started>=0 and started<=10 and m.settled and m.seat==0)
	print("No vacancy, prone return fire, retry after a place opens ",team," PASS")

func guard(team:int,axis:Vector2):
	var s=fixture(team,1,false)
	var u=s.units[0]
	var m=u.people[0]
	var b=s.behavior
	assert(s.set_objective([u],O,team,false,true)==1)
	u.contact=true
	u.alert=s.tick+100
	m.rival_pos=O+axis*24.
	u.last_focus=m.rival_pos
	wall(s,O+axis*10.,axis)
	wall(s,O+axis*4.,axis)
	b.corner.index_slots(b)
	s.spacing.prepare(s)
	b.taken[1]=true
	assert(not u.spread.alternative(s,u,m))
	assert(not S.Default.guard_screen(s,u,m,0,b.spots[0]))
	b.taken.erase(1)
	s.tick+=10
	assert(u.spread.alternative(s,u,m) and m.seat==1)
	var step=O+axis*.22
	assert(S.Coordination.limit_step(s,u,m,step).is_equal_approx(step))
	m.rival_pos=O+axis*11.
	assert(not S.Default.guard_screen(s,u,m,1,b.spots[1]))
	assert(not S.Coordination.limit_step(s,u,m,step).is_equal_approx(step))
	print("Return to the guard post, defence radius and close-contact limit ",team," PASS")

func edge(team:int,axis:Vector2):
	var s=fixture(team,1,false)
	var u=s.units[0]
	var m=u.people[0]
	var b=s.behavior
	assert(s.set_objective([u],O,team,false,true)==1)
	u.contact=true
	u.alert=s.tick+100
	m.rival_pos=O+axis*26.
	u.last_focus=m.rival_pos
	var center=O+axis*(u.mission.radius-.03)+Vector2.DOWN*1.59
	var size=Vector2(.7,3.15)
	assert(not u.mission.contains(center))
	b.add_front(s,center,-axis,"沙袋",Rect2(center+axis*1.2-size*.5,size),{})
	b.corner.index_slots(b)
	s.spacing.prepare(s)
	assert(u.spread.alternative(s,u,m))
	var p=b.spots[m.seat]
	assert(u.mission.contains(p) and b.screens(m.seat,p,u.last_focus))
	assert(absf(p.y-center.y)+m.collision_radius()<=size.y*.5)
	var face=b.windows[m.seat].front
	assert(not face.within(O,u.mission.radius-.2).is_finite())
	print("Partial wall at defence boundary, footprint and screening ",team," PASS")

func dodge(team:int,axis:Vector2):
	var s=fixture(team,2,false)
	var u=s.units[0]
	var m=u.people[0]
	var buddy=u.people[1]
	var b=s.behavior
	var near=O+axis*1.3
	var size=Vector2(.7,2.45)
	b.add_front(s,near,-axis,"沙袋",Rect2(near+axis*1.2-size*.5,size),{})
	var distant=O+axis*7.
	wall(s,distant,axis)
	b.corner.index_slots(b)
	var f=b.windows[0].front
	var slot=f.slots[0]
	b.occupy(buddy,slot,near-Vector2.DOWN*.61)
	buddy.at=b.spots[slot]
	buddy.settled=true
	s.spacing.prepare(s)
	m.near_from=u.last_focus
	assert(S.Reflex.seek(s,u,m) and b.spots[m.seat]==distant)
	var id=m.seat
	b.release(m)
	b.taken[id]=true
	assert(S.Reflex.seek(s,u,m) and f.occupied.has(m.seat))
	assert(b.spots[m.seat].distance_to(buddy.at)>=m.collision_radius()+buddy.collision_radius())
	assert(buddy.seat==slot and buddy.at==b.spots[slot])
	m.at=b.spots[m.seat]
	m.prev=m.at
	m.settled=true
	m.barrier=1
	m.fired=-100
	var close=m.seat
	s.spacing.prepare(s)
	for dt in [0,15,32]:
		s.tick=100+dt
		assert(not m.parapet.adjust(s,u,m,u.last_focus) and m.seat==close)
	b.taken.erase(id)
	s.tick+=20
	assert(m.parapet.adjust(s,u,m,u.last_focus))
	assert(m.seat==id and not b.taken.has(close) and buddy.seat==slot)
	print("Near miss prefers separation, narrow shelter only if needed ",team," PASS")

func obstruction(team:int,axis:Vector2):
	var s=fixture(team,1,false)
	var b=s.behavior
	var u=s.units[0]
	var m=u.people[0]
	wall(s,O+axis*4.,axis)
	wall(s,O+axis*6.+Vector2.DOWN*5.,axis)
	b.corner.index_slots(b)
	assert(b.choose(s,u,m,O) and m.seat==0)
	m.pressure.pinned=true
	for i in 20:
		s.tick+=1
		b.reconsider(s,u)
	assert(m.seat==0 and not m.movement.held_up)
	m.pressure.clear()
	for i in 15:
		s.tick+=1
		b.reconsider(s,u)
	assert(m.seat<0 and m.blocked_slot==0 and not b.taken.has(0))
	assert(u.spread.alternative(s,u,m) and m.seat==1)
	assert(s.spacing.goals[team][m.identity]==b.spots[1])
	print("Stalled route releases its reservation, suppression keeps it ",team," PASS")

func _initialize():
	for team in 2:
		var axis=Vector2.RIGHT if team==0 else Vector2.LEFT
		spread(team,axis)
		detour(team,axis)
		relief(team,axis)
		reopen(team,axis)
		guard(team,axis)
		edge(team,axis)
		dodge(team,axis)
		obstruction(team,axis)
	quit()
