extends SceneTree
## The terrain is deliberately synthetic. Only one side of the reported
## contact has both a screening wall and a reachable second landing.
const S=preload("res://src/simulation.gd")
const Ground=preload("res://src/behavior.gd")
const O=Vector2(-12.,-54.)

class Field:
	const TITLE="试验地"
	const TARGET="区域"
	const SECTIONS=[]
	const ATTACK=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
	func ground(_p):return .0
	func terrain():return {"buildings":[],"turns":{},"trees":[],"shelter":[]}

func squad(team:int,axis:Vector2):
	var s=S.new(912,Field.new())
	s.rng.seed=321
	s.behavior=Ground.new()
	var u=s.spawn(team,S.Roster.INF,O,1)
	s.groups[team].append(u)
	u.people.resize(5)
	for i in u.people.size():
		var m=u.people[i]
		m.at=O+axis.orthogonal()*(i-2)*2.6
		m.prev=m.at
		S.Gear.equip(m,S.Roster.SEMI if team==0 else S.Roster.LONG)
	S.Gear.equip(u.people[4],S.Roster.US_SUPPORT if not team else S.Roster.SUPPORT)
	s.refresh_numbers()
	s.contact_system.prepare(s)
	assert(s.set_objective([u],O+axis*49.,team)==1)
	u.link.center=O
	u.link.other=O+axis*36.
	u.link.gap=36.
	u.link.blocked=true
	u.link.guns=1
	u.contact=true
	u.alert=200
	s.tick=100
	s.spacing.prepare(s)
	return s

func wall(s,p,front):
	s.behavior.add(s,p,"矮墙旁",{},-front,Rect2(p+front*1.25-Vector2(.4,2.),Vector2(.8,4.)))

func firing(s,u,m,axis):
	wall(s,m.at,axis)
	assert(s.behavior.choose(s,u,m,m.at))
	m.settled=true
	m.mark=98
	m.aim_at=u.link.other
	m.lift=1.
	m.fired=s.tick
	m.fired_at=m.aim_at
	m.motion.y=.8

func bends(team,axis,side):
	var s=squad(team,axis)
	var u=s.units[0]
	var plan=u.mission.plan_state
	var gun=u.people[4]
	var goal=u.dest
	var flank=u.mission.command.right*side
	firing(s,u,gun,axis)
	var p=O+axis*4.+flank*9.
	var q=O+axis*12.+flank*10.
	wall(s,p,axis)
	# A point behind the exposed side of the wall is never a second leg.
	wall(s,q,-axis)
	var peers=[u]
	assert(S.Assault.Routes.turn(s,u,peers,u.link.other,true).is_empty())
	wall(s,q,axis)
	var b=s.behavior
	b.corner.index_slots(b)
	assert(S.Assault.Routes.turn(s,u,peers,u.link.other,true)==PackedVector2Array([p,q]))
	b.taken[3]=777
	assert(S.Assault.Routes.turn(s,u,peers,u.link.other,true).is_empty())
	b.taken.erase(3)
	assert(plan.redirect(s,u,peers) and plan.turning())
	assert(plan.flank==side and plan.via==p and plan.next_cover==q and u.path[-1]==goal)
	assert(not u.link.breach and gun.mark==98 and plan.support_until>s.tick)
	# The marker moving is not a handoff.
	u.pos=p
	u.link.center=p
	s.tick+=1
	plan.observe(s,u)
	assert(plan.via==p and plan.exchanges==0)
	var scout=u.people[1]
	scout.at=p
	scout.prev=p
	b.occupy(scout,1,p,false)
	scout.settled=true
	s.tick+=1
	plan.observe(s,u)
	assert(plan.via==q and plan.exchanges==1 and not u.link.breach)
	assert(s.stand_by(u,team) and not u.mission and u.path.is_empty() and not S.Assault.posted(s,u,gun))
	print("Protected turn, occupied exit, handoff and cancel ",team," ",side," PASS")

func roles(team,axis):
	var s=squad(team,axis)
	var u=s.units[0]
	var gun=u.people[4]
	var rifle=u.people[1]
	firing(s,u,gun,axis)
	firing(s,u,rifle,axis)
	var job=u.mission.support
	job.assign_fire(s,u)
	assert(job.gunner==gun.identity and job.deputy<0)
	assert(job.posting(s,u,gun) and S.Assault.posted(s,u,gun))
	assert(not u.relay.select_movers(s,u,u.people,false).has(gun))
	gun.refill_left=11
	gun.ammo=0
	s.tick+=6
	job.assign_fire(s,u)
	assert(job.deputy==rifle.identity and job.posting(s,u,rifle))
	var plan=u.mission.plan_state
	plan.active=true
	plan.sector=u.link.other
	plan.last_push=s.tick
	plan.via=O+axis*6.
	rifle.fired_at=O+axis*30.+axis.orthogonal()*28.
	plan.supported(s,u)
	assert(plan.support_until<0 and plan.active)
	rifle.fired_at=u.link.other
	plan.supported(s,u)
	assert(plan.support_until>s.tick)
	s.tick+=6
	gun.refill_left=0
	gun.ammo=10
	gun.fired=s.tick
	job.assign_fire(s,u)
	assert(job.gunner==gun.identity and job.deputy<0)
	gun.pressure.pinned=true
	assert(not job.posting(s,u,gun))
	assert(s.set_objective([u],O,team,false,true)==1)
	assert(not S.Assault.posted(s,u,gun) and not S.Assault.posted(s,u,rifle))
	print("Gun, reload, off-sector shots, rifle relief and defence ",team," PASS")

func retarget(team,axis):
	var s=squad(team,axis)
	var u=s.units[0]
	var gun=u.people[4]
	firing(s,u,gun,axis)
	var job=u.mission.support
	job.assign_fire(s,u)
	var enemy=s.spawn(1-team,0,u.link.other,1)
	s.groups[1-team].append(enemy)
	enemy.people.resize(2)
	var target=enemy.people[0]
	var old=enemy.people[1]
	target.at=u.link.other
	old.at=target.at+axis.orthogonal()*21.
	s.refresh_numbers()
	s.contact_system.prepare(s)
	var observer=u.people[0]
	observer.rival=target.identity
	observer.rival_pos=target.at
	gun.mark=old.identity
	gun.aim_at=old.at
	gun.sequence_left=3
	var reach=S.Gear.effective_reach(gun)
	assert(job.reorient(s,u,gun,gun.at,reach)==-1 and gun.sequence_left==3)
	gun.sequence_left=0
	var origin=observer.at
	observer.at=gun.at.lerp(target.at,.48)
	assert(job.reorient(s,u,gun,gun.at,reach)==-1)
	observer.at=origin
	assert(job.reorient(s,u,gun,gun.at,reach)==target.identity)
	gun.mark=-1
	gun.watching=old.identity
	gun.rest=s.tick
	var ammo=gun.ammo
	s.contact_system.update_focus(s,u,gun,4,true,reach)
	assert(gun.mark==target.identity and gun.aim_at==target.at)
	assert(gun.ready>s.tick and gun.ammo==ammo)
	print("Target report, crossing buddy, burst boundary and fresh aim ",team," PASS")

func _initialize():
	for team in 2:
		var axis=Vector2.RIGHT if team==0 else Vector2.LEFT
		for side in [-1,1]:bends(team,axis,side)
		roles(team,axis)
		retarget(team,axis)
	quit()
