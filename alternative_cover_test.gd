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

func packed(team:int,axis:Vector2,distance:float):
	var s=fixture(team,3,false)
	var u=s.units[0]
	var m=u.people[0]
	var buddy=u.people[1]
	var b=s.behavior
	var near=O+axis*distance
	var size=Vector2(.7,2.45)
	b.add_front(s,near,-axis,"沙袋",Rect2(near+axis*1.2-size*.5,size),{})
	wall(s,O+axis*9.,axis)
	b.corner.index_slots(b)
	var f=b.windows[0].front
	b.occupy(buddy,f.slots[0],near-Vector2.DOWN*.61)
	buddy.at=b.spots[buddy.seat]
	buddy.prev=buddy.at
	buddy.settled=true
	m.near_from=u.last_focus
	s.spacing.prepare(s)
	return s

func dash(team:int,axis:Vector2):
	var s=packed(team,axis,6.8)
	var u=s.units[0]
	var m=u.people[0]
	var b=s.behavior
	var buddy=u.people[1]
	var wide=b.spots.size()-1
	var old=buddy.seat
	assert(S.Reflex.seek(s,u,m))
	assert(m.seat==wide and not m.parapet.temporary)
	assert(b.taken.size()==2 and b.taken.has(old))
	assert(s.spacing.goals[team][m.identity]==b.spots[wide])
	b.release(m)
	m.movement.impact=O+axis*8.8
	m.movement.impact_tick=s.tick
	assert(S.Reflex.seek(s,u,m) and m.parapet.temporary and m.seat!=wide)
	assert(not b.taken.has(wide) and buddy.seat==old)
	b.release(m)
	assert(not m.parapet.temporary)
	m.movement.impact_tick=-100
	m.pressure.add(s.tick,40.)
	assert(S.Reflex.seek(s,u,m) and m.parapet.temporary)
	b.release(m)
	m.pressure.clear()
	s.sight.add(Rect2(O+axis*8.-Vector2.ONE*.3,Vector2.ONE*.6))
	assert(S.Reflex.seek(s,u,m) and m.seat!=wide)
	print("Compare the emergency gap with a clear, safe and spaced dash ",team," PASS")

func transfer(team:int,axis:Vector2):
	var s=packed(team,axis,2.)
	var u=s.units[0]
	var b=s.behavior
	var m=u.people[0]
	var buddy=u.people[1]
	var guard=u.people[2]
	var wide=b.spots.size()-1
	assert(S.Reflex.seek(s,u,m) and m.parapet.temporary and m.seat!=wide)
	var old=m.seat
	m.at=b.spots[old]
	m.prev=m.at
	m.settled=true
	m.barrier=1
	m.relay_role=s.Relay.SUPPORT
	m.relay_stop=6
	m.relay_point=m.at
	s.spacing.prepare(s)
	m.parapet.note_neighbour(s,u,m)
	s.tick+=14
	assert(not m.parapet.adjust(s,u,m,u.last_focus) and m.seat==old)
	s.tick+=4
	guard.mark=99
	guard.lift=1.
	guard.aim_at=u.last_focus
	guard.fired_at=guard.aim_at
	guard.fired=s.tick
	m.mark=99
	m.sequence_left=s.Gear.TRAIN[m.kit]-1
	assert(s.Relay.in_burst(s,m))
	assert(not m.parapet.adjust(s,u,m,u.last_focus) and m.seat==old)
	s.tick+=4
	m.sequence_left=0
	m.pressure.add(s.tick,40.)
	assert(not m.parapet.adjust(s,u,m,u.last_focus))
	m.pressure.clear()
	s.tick+=4
	assert(m.parapet.adjust(s,u,m,u.last_focus))
	assert(m.relay_role==s.Relay.SUPPORT and m.relay_point==b.spots[wide] and m.relay_stop==0)
	assert(not b.taken.has(old) and m.seat==wide and not m.parapet.temporary)
	assert(buddy.settled and b.taken.has(buddy.seat) and not s.Default.can_act(s,u,m,.0))
	print("Temporary gap, actual covering shot, burst, pressure and handover ",team," PASS")

func sector(team:int,axis:Vector2):
	var s=fixture(team,1,false)
	var u=s.units[0]
	var m=u.people[0]
	var b=s.behavior
	wall(s,O,axis)
	b.corner.index_slots(b)
	assert(b.choose(s,u,m,O) and m.seat==0)
	m.settled=true
	var enemy=s.units[1]
	enemy.waiting=false
	enemy.people.resize(2)
	var side=enemy.people[0]
	var front=enemy.people[1]
	front.at=O+axis*31.
	side.at=O+Vector2.DOWN*27.
	enemy.pos=side.at.lerp(front.at,.5)
	s.refresh_numbers()
	s.contact_system.prepare(s)
	var c=s.contact_system
	assert(not b.faces(m,side.at) and b.faces(m,front.at))
	assert(c.screened_contact(s,u,m,O,side.at,90.,0,axis)==front.identity)
	assert(c.screened_contact(s,u,m,O,O+Vector2.DOWN*14.,90.,0,axis)==c.NONE)
	m.notice_until=s.tick+8
	m.notice_origin=side.at
	assert(c.screened_contact(s,u,m,O,side.at,90.,0,axis)==c.NONE)
	m.notice_until=-1
	m.cover_for=8
	assert(c.screened_contact(s,u,m,O,side.at,90.,0,axis)==c.NONE)
	m.cover_for=-1
	front.at=O+axis*35.
	assert(c.screened_contact(s,u,m,O,side.at,90.,0,axis)==c.NONE)
	assert(b.taken.has(0) and m.settled)
	print("Covered sightline, comparable ranges, close danger and assigned fire ",team," PASS")

func flank(team:int,axis:Vector2):
	var s=fixture(team,1,true)
	var b=s.behavior
	var u=s.units[0]
	var m=u.people[0]
	u.mission.wing=-1
	u.mission.command.forward=axis
	u.mission.command.right=Vector2.DOWN
	u.mission.command.target=O+axis*60.+Vector2.DOWN*12.
	var post=O+axis*3.+Vector2.DOWN*6.
	wall(s,post,axis)
	wall(s,O+axis*12.,axis)
	b.corner.index_slots(b)
	assert(not s.Assault.corridor(u,post))
	m.motion.y=1.
	assert(b.preview(s,u,m,O,false,false,b.REFUGE)==b.spots[1])
	b.taken[1]=true
	assert(not b.preview(s,u,m,O).is_finite())
	# The unit flag alone cannot tell this isolated rifleman that he
	# is under fire. A personal warning permits the short lateral leg.
	assert(not s.Default.warned(s,u,m))
	assert(not b.preview(s,u,m,O,false,false,b.REFUGE).is_finite())
	m.notice_origin=O+axis*64.
	m.notice_until=s.tick+8
	assert(s.Default.warned(s,u,m))
	assert(b.preview(s,u,m,O,false,false,b.REFUGE)==post)
	m.motion.y=.0
	assert(not b.preview(s,u,m,O,false,false,b.REFUGE).is_finite())
	m.motion.y=1.
	u.mission.command.target.y=O.y+4.
	assert(not b.preview(s,u,m,O,false,false,b.REFUGE).is_finite())
	u.mission.command.target.y=O.y+12.
	var peers=s.spawn(team,0,post-axis*3.,1)
	s.groups[team].append(peers)
	assert(not b.preview(s,u,m,O,false,false,b.REFUGE).is_finite())
	peers.pos=O-axis*30.
	assert(u.spread.alternative(s,u,m) and m.seat==0)
	assert(s.spacing.goals[team][m.identity]==post and u.mission.wing==-1)
	print("Local shelter only when stranded, no crossing into the next squad ",team," PASS")

func watch(team:int,axis:Vector2):
	var s=fixture(team,1,false)
	var b=s.behavior
	var u=s.units[0]
	var m=u.people[0]
	assert(s.set_objective([u],O,team,false,true)==1)
	var close=O+axis*28.
	var side=O+Vector2.DOWN*55.
	u.link.other=close
	wall(s,O,axis)
	b.corner.index_slots(b)
	b.occupy(m,0,O)
	m.settled=true
	m.aim_at=side
	assert(b.faces(m,close) and not b.faces(m,side))
	assert(b.cover_focus(s,u,m)==close)
	for i in 6:
		b.reconsider(s,u)
		s.tick+=1
	assert(m.seat==0 and not s.Default.can_act(s,u,m,.0))
	m.aim_at=O+Vector2.DOWN*21.
	assert(b.cover_focus(s,u,m)==m.aim_at)
	m.aim_at=side
	m.notice_origin=side
	m.notice_until=s.tick+12
	for i in 4:
		b.reconsider(s,u)
		s.tick+=1
	assert(m.seat<0 and u.mission.defending and b.cover_focus(s,u,m)==side)
	print("Watch a reported approach, no blind shot, react to real flank fire ",team," PASS")

func long_approach(team:int,axis:Vector2):
	var s=fixture(team,7,true)
	var u=s.units[0]
	var b=s.behavior
	var guard=u.people[5]
	var runner=u.people[1]
	u.last_focus=O+axis*93.
	for offset in [0.,4.,-4.,8.]:wall(s,O+axis*24.+Vector2.DOWN*offset,axis)
	b.corner.index_slots(b)
	guard.mark=99
	guard.aim_at=u.last_focus
	guard.fired_at=u.last_focus
	guard.lift=1.
	guard.fired=s.tick-21
	assert(not b.preview(s,u,runner,O,false,false,B.REFUGE).is_finite())
	guard.fired=s.tick
	assert(runner.movement.backed(s,u,runner,u.last_focus))
	# A burst into another sector, a near threat, or a pinned runner
	# cannot open the distant route.
	guard.fired_at+=Vector2.DOWN*28.
	assert(not b.preview(s,u,runner,O,false,false,B.REFUGE).is_finite())
	guard.fired_at=u.last_focus
	u.link.gap=45.
	assert(not b.preview(s,u,runner,O,false,false,B.REFUGE).is_finite())
	u.link.gap=INF
	runner.pressure.pinned=true
	assert(not b.preview(s,u,runner,O,false,false,B.REFUGE).is_finite())
	runner.pressure.clear()
	for actor in [runner,u.people[0],u.people[3]]:
		assert(b.choose(s,u,actor,O,false,Vector2.INF,false,B.REFUGE))
		assert(actor.movement.long_dash and actor.at==O and not actor.settled)
		assert(b.spots[actor.seat].distance_squared_to(u.pos)<=b.reach_limit(s,u,actor))
		assert(b.screens(actor.seat,b.spots[actor.seat],u.last_focus))
	var fourth=u.people[6]
	assert(not b.preview(s,u,fourth,O,false,false,B.REFUGE).is_finite())
	var slot=runner.seat
	runner.stride=.7
	runner.near_from=u.last_focus
	runner.near_peak=.4*runner.nerve
	runner.notice_until=s.tick+12
	s.reflex.respond(s,u,runner,1)
	assert(runner.evade==S.Reflex.TUCK and runner.seat==slot and b.taken.has(slot))
	runner.at=b.spots[runner.seat]
	runner.settled=true
	assert(b.preview(s,u,fourth,O,false,false,B.REFUGE).is_finite())
	b.release(runner)
	assert(not runner.movement.long_dash)
	var side=u.people[3]
	var released=side.seat
	side.stride=.7
	side.near_from=O+Vector2.DOWN*51.
	side.near_peak=.4*side.nerve
	side.notice_until=s.tick+12
	s.reflex.respond(s,u,side,3)
	assert(side.evade==S.Reflex.DUCK and side.seat<0 and not b.taken.has(released))
	print("Distant shelter requires covering fire, reserves in small groups ",team," PASS")

func interrupt(team:int,axis:Vector2):
	var s=fixture(team,1,true)
	var u=s.units[0]
	var m=u.people[0]
	var b=s.behavior
	u.contact_hold=true
	u.link.hold=true
	u.line_dir=axis
	m.at=O+axis*13.
	m.prev=m.at
	m.evade=S.Reflex.DROP
	m.evade_at=s.tick-4
	m.evade_until=s.tick+9
	var down=m.at
	for i in 4:
		s.follow(u,m,0)
		assert(m.at==down)
		s.tick+=1
	S.Reflex.cancel(b,m)
	s.follow(u,m,0)
	assert(m.at==down)
	# A strong near miss on the last few metres of a checked run.
	# Release the original claim, then assess the actual remaining gap.
	m.at=O+axis*19.5
	m.prev=m.at
	var goal=m.at+axis*4.5
	wall(s,goal,axis)
	b.corner.index_slots(b)
	b.occupy(m,0,goal)
	m.movement.long_dash=true
	m.stride=.8
	m.motion.y=.0
	m.near_from=u.last_focus
	m.near_peak=1.2
	m.notice_origin=u.last_focus
	m.notice_until=s.tick+14
	s.spacing.prepare(s)
	s.reflex.respond(s,u,m,0)
	assert(m.evade==S.Reflex.SEEK and m.seat==0 and b.taken.has(0))
	s.tick+=3
	s.reflex.prepare(s,u)
	assert(m.evade==S.Reflex.SEEK and S.Reflex.destination(s,m)==goal)
	b.reset_unit(u,s.tick)
	assert(m.seat<0 and not m.movement.long_dash and m.evade==S.Reflex.CLEAR)
	print("No sliding on a halt, short screened recovery beyond the marker ",team," PASS")

func bend(team:int,axis:Vector2):
	var s=fixture(team,1,true)
	var u=s.units[0]
	var b=s.behavior
	var m=u.people[0]
	u.mission.wing=-1
	u.mission.command.forward=axis
	u.mission.command.right=Vector2.DOWN
	u.path=PackedVector2Array([O+Vector2.UP*12.])
	m.at=O+Vector2.DOWN*3.
	m.prev=m.at
	var position=O+axis*14.+Vector2.DOWN*7.
	wall(s,position,axis)
	wall(s,O-axis*9.+Vector2.UP*9.,axis)
	b.corner.index_slots(b)
	assert(not s.Assault.corridor(u,position))
	assert(b.preview(s,u,m,m.at,false,false,B.REFUGE)==position)
	var peer=s.spawn(team,0,O+Vector2.DOWN*10.,1)
	s.groups[team].append(peer)
	assert(not b.preview(s,u,m,m.at,false,false,B.REFUGE).is_finite())
	peer.pos=O+Vector2.DOWN*25.
	assert(u.spread.alternative(s,u,m) and m.movement.inside_edge)
	assert(b.adjust(s,u,m,O,0)==position and m.seat==0)
	b.release(m)
	assert(not m.movement.inside_edge)
	print("Sideways route, frontal shelter and adjacent squad boundary ",team," PASS")

func personal_gap(team:int,axis:Vector2):
	var s=fixture(team,2,true)
	var u=s.units[0]
	var m=u.people[1]
	var b=s.behavior
	u.last_focus=O+axis*72.
	u.link.other=u.last_focus
	u.link.gap=65.
	var landing=O+axis*21.
	wall(s,landing,axis)
	b.corner.index_slots(b)
	# An unprotected long run is still disallowed. A man already
	# five metres ahead can reach the very same shelter in one leg.
	assert(not b.preview(s,u,m,m.at,false,false,B.REFUGE).is_finite())
	m.at+=axis*5.
	m.prev=m.at
	assert(b.preview(s,u,m,m.at,false,false,B.REFUGE)==landing)
	u.link.gap=50.
	assert(not b.preview(s,u,m,m.at,false,false,B.REFUGE).is_finite())
	u.link.gap=65.
	s.grid.set_point_solid(s.cell(m.at+axis*6.))
	assert(not b.preview(s,u,m,m.at,false,false,B.REFUGE).is_finite())
	s.grid.set_point_solid(s.cell(m.at+axis*6.),false)
	assert(u.spread.alternative(s,u,m))
	assert(b.spots[m.seat]==landing and b.taken.size()==1)
	assert(not b.preview(s,u,u.people[0],O,false,false,B.REFUGE).is_finite())
	print("Personal distance, contact halt, blocked approach and competing claim ",team," PASS")

func companion(team:int,axis:Vector2):
	var s=fixture(team,3,true)
	var b=s.behavior
	var u=s.units[0]
	var guard=u.people[0]
	var runner=u.people[1]
	u.last_focus=O+axis*90.
	u.aiming=1
	u.link.hold=true
	guard.at=O+Vector2.DOWN*4.
	guard.prev=guard.at
	guard.mark=99
	guard.aim_at=u.last_focus
	guard.fired_at=u.last_focus
	guard.lift=1.
	guard.fired=s.tick
	wall(s,O+axis*24.,axis)
	b.corner.index_slots(b)
	s.spacing.prepare(s)
	assert(u.spread.alternative(s,u,runner) and runner.movement.long_dash)
	var original=runner.seat
	guard.fired_at+=Vector2.DOWN*32.
	assert(not u.relay.cover_runner(s,u,[guard]))
	guard.fired_at=u.last_focus
	u.relay.update(s,u,true)
	assert(u.relay.linking and guard.relay_role==S.Relay.SUPPORT)
	assert(runner.relay_role==S.Relay.TRAVEL and runner.seat==original)
	assert(runner.relay_point==b.spots[original] and b.taken.size()==1)
	assert(u.people[2].relay_role==S.Relay.FREE)
	# A shooter reloading before departure cannot authorise the dash.
	guard.refill_left=3
	s.tick+=1
	u.relay.update(s,u,true)
	assert(not u.relay.active and runner.seat<0 and b.taken.is_empty())
	print("Cover the existing runner, matching sector and cancelled departure ",team," PASS")

func last_opening(team:int,axis:Vector2):
	var s=fixture(team,3,true)
	var b=s.behavior
	var u=s.units[0]
	var m=u.people[1]
	var gap=O+axis*6.
	var spare=O+axis*9.+Vector2.DOWN*5.
	wall(s,O,axis)
	wall(s,gap,axis)
	wall(s,spare,axis)
	b.corner.index_slots(b)
	b.occupy(m,0,O)
	m.settled=true
	u.people[0].at=gap+Vector2.UP*2.04
	u.people[2].at=gap+Vector2.DOWN*2.04
	s.spacing.prepare(s)
	for actor in [u.people[0],u.people[2]]:s.spacing.claim(team,actor.identity,actor.at)
	assert(s.Default.covered(s,m) and s.spacing.group_peer(s.spacing.goals[team],m.identity,gap)>=0)
	assert(b.preview(s,u,m,gap,true)==spare)
	b.taken[2]=true
	assert(not b.preview(s,u,m,gap,true).is_finite() and m.seat==0 and m.settled)
	b.release(m)
	b.taken[0]=true
	assert(b.choose(s,u,m,gap,true) and m.seat==1)
	print("Keep a good post and leave the last safe opening to an exposed man ",team," PASS")

func second_shelter(team:int,axis:Vector2):
	var s=fixture(team,3,true)
	var b=s.behavior
	var u=s.units[0]
	var m=u.people[0]
	var buddy=u.people[1]
	var guard=u.people[2]
	var size=Vector2(.7,2.45)
	guard.at=O-axis*4.-Vector2.DOWN*4.
	guard.prev=guard.at
	var near=O+axis*2.
	b.add_front(s,near,-axis,"掩体",Rect2(near+axis*1.2-size*.5,size),{})
	var next=O+axis*13.
	wall(s,next,axis)
	b.corner.index_slots(b)
	var face=b.windows[0].front
	b.occupy(buddy,face.slots[0],near-Vector2.DOWN*.61)
	buddy.at=b.spots[buddy.seat]
	buddy.prev=buddy.at
	buddy.settled=true
	m.near_from=u.last_focus
	s.spacing.prepare(s)
	assert(S.Reflex.seek(s,u,m) and m.parapet.temporary)
	m.at=b.spots[m.seat]
	m.prev=m.at
	m.settled=true
	m.barrier=1
	s.spacing.prepare(s)
	m.parapet.note_neighbour(s,u,m)
	s.tick+=35
	var obstacle=m.at.lerp(next,.5)
	s.grid.set_point_solid(s.cell(obstacle))
	s.sight.add(Rect2(obstacle-Vector2(.6,.75),Vector2(1.2,1.5)))
	assert(not s.sight.clear(m.at,next))
	assert(not b.preview(s,u,m,m.at,false,false,B.REFUGE).is_finite())
	guard.mark=99
	guard.lift=1.
	guard.aim_at=u.last_focus
	guard.fired_at=guard.aim_at
	guard.fired=s.tick
	assert(m.movement.backed(s,u,m,u.last_focus))
	assert(m.parapet.adjust(s,u,m,u.last_focus) and b.spots[m.seat]==next)
	assert(m.detour.size()>=2 and m.detour[-1]==next)
	assert(not m.parapet.temporary and buddy.settled and b.taken.has(buddy.seat))
	print("Covered detour from a crowded emergency stop ",team," PASS")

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
		dash(team,axis)
		transfer(team,axis)
		sector(team,axis)
		flank(team,axis)
		watch(team,axis)
		long_approach(team,axis)
		interrupt(team,axis)
		bend(team,axis)
		personal_gap(team,axis)
		companion(team,axis)
		last_opening(team,axis)
		second_shelter(team,axis)
	quit()
