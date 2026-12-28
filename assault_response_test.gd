extends SceneTree
## Exercise orders on a flat, unmarked field. No prearranged assault sectors.
const S=preload("res://src/simulation.gd")
const Aid=S.Coordination.Support
const O=Vector2(-46.,-54.)
const GOAL=O+Vector2(50.,0.)
class Ground:
	const TITLE="试验地"
	const TARGET="区域"
	const SECTIONS=[]
	const ATTACK=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
	func ground(_p):return .0
	func terrain():return {"buildings":[],"turns":{},"trees":[],"shelter":[]}

func field(team):
	var s=S.new(912,Ground.new())
	s.rng.seed=11
	for i in 3:
		var p=O+Vector2(-5. if i else .0,[0.,-14.,14.][i])
		var u=s.spawn(team,S.Roster.INF,p,i)
		s.groups[team].append(u)
		u.people.resize(5)
		for j in 5:
			var m=u.people[j]
			m.at=p+Vector2(0.,j-2.)
			m.prev=m.at
			m.motion.y=1.
			m.ammo=0
		u.link.center=p
	var enemy=s.spawn(1-team,S.Roster.INF,O+Vector2(33.,0.),0)
	s.groups[1-team].append(enemy)
	enemy.people.resize(1)
	enemy.people[0].at=enemy.pos
	s.refresh_numbers()
	s.contact_system.prepare(s)
	var peers=s.groups[team]
	assert(s.set_objective(peers,GOAL,team)==3)
	var u=peers[0]
	u.contact=true
	u.link.other=enemy.pos
	u.link.gap=33.
	u.link.blocked=true
	u.link.hold=true
	u.link.blocked_at=0
	for m in u.people:
		m.rival=enemy.people[0].identity
		m.rival_pos=enemy.pos
	var gun=peers[1].people[4]
	S.Gear.equip(gun,S.Roster.SUPPORT if team else S.Roster.US_SUPPORT)
	peers[2].people[1].ammo=5
	return s

# A request only contains an approximate area. Give the test gunner a
# real sight picture in his own field of view before reporting a shot.
func confirm(s,guard,gun,area):
	gun.heading=gun.at.angle_to_point(area)
	var tag=s.contact_system.search_patch(s,guard,gun,gun.at,S.Gear.effective_reach(gun),area,10.)
	assert(tag>=0)
	return tag

func calls(team):
	var s=field(team)
	var peers=s.groups[team]
	var u=peers[0]
	var guard=peers[1]
	var spare=peers[2]
	var gun=guard.people[4]
	var request=u.mission.support
	var job=guard.mission.support
	s.tick=4
	Aid.review(s,peers)
	assert(job.receiver<0)
	s.tick=45
	u.people[u.lead].pressure.pinned=true
	Aid.review(s,peers)
	assert(job.receiver<0 and request.urgency==0.)
	u.people[u.lead].pressure.pinned=false
	s.tick=51
	Aid.review(s,peers)
	assert(job.receiver==u.id and request.urgency>0.)
	assert(guard.mission.command.anchor(s,guard))
	guard.link.hold=true
	gun.mark=confirm(s,guard,gun,request.focus)
	gun.lift=1.
	gun.fired=s.tick
	gun.fired_at=request.focus+Vector2(0.,35.)
	gun.aim_at=request.focus
	assert(Aid.cover(s,guard,peers))
	assert(u.link.covered_by<0 and request.supported<0)
	gun.fired_at=request.focus
	assert(Aid.cover(s,guard,peers))
	assert(u.link.covered_by==guard.id and request.supported==s.tick)
	gun.refill_left=20
	s.tick+=Aid.GRACE+1
	Aid.review(s,peers)
	assert(job.receiver<0 and spare.mission.support.receiver==u.id)
	assert(s.set_objective([u],GOAL,team,false,true)==1)
	Aid.review(s,peers)
	assert(spare.mission.support.receiver<0 and u.mission.defending)
	print("Held squad, leader, fire sector, reload, reassignment and manual override ",team," PASS")

func detour():
	var s=field(0)
	var peers=s.groups[0]
	var u=peers[0]
	var plan=u.mission.plan_state
	var req=u.mission.support
	var route=u.path.duplicate()
	u.link.blocked=false
	s.tick=12
	req.observe(s,u)
	u.link.center+=Vector2(0.,7.)
	plan.gained=80
	s.tick=96
	req.observe(s,u)
	assert(req.urgency>0. and plan.rating(s,u,peers)>-INF)
	assert(not plan.redirect(s,u,peers) and route==u.path)
	var b=s.behavior
	var p=O+Vector2(9.,-7.)
	b.add(s,p,"矮墙旁",{},Vector2.LEFT,Rect2(p+Vector2(.75,-2.),Vector2(.88,4.)))
	var friend=peers[1].people[4]
	friend.fired=s.tick
	friend.aim_at=req.focus
	friend.fired_at=req.focus
	friend.mark=confirm(s,peers[1],friend,req.focus)
	friend.lift=1.
	req.supported=s.tick
	assert(plan.redirect(s,u,peers))
	assert(plan.active and plan.via==p and route!=u.path and u.path[-1]==u.dest)
	for q in u.path:assert(s.valid(q))
	print("Lateral movement, no-cover fallback and screened change PASS")

func transfer():
	var s=field(0)
	var peers=s.groups[0]
	var u=peers[0]
	var guard=peers[1]
	var gun=guard.people[4]
	var cmd=u.mission.command
	var need=u.mission.support
	cmd.guard=true
	cmd.base=true
	s.tick=90
	Aid.review(s,peers)
	assert(need.urgency==0. and cmd.anchor(s,u))
	for i in [1,2]:u.people[i].wounded=1.
	s.refresh_numbers()
	s.tick=96
	Aid.review(s,peers)
	assert(need.exhausted and guard.mission.support.receiver==u.id)
	guard.link.hold=true
	assert(Aid.cover(s,guard,peers) and cmd.anchor(s,u))
	gun.aim_at=need.focus
	gun.fired_at=need.focus
	gun.fired=s.tick
	gun.mark=confirm(s,guard,gun,need.focus)
	gun.lift=1.
	assert(Aid.cover(s,guard,peers))
	assert(need.renewals==1 and not cmd.anchor(s,u))
	s.tick+=2
	Aid.cover(s,guard,peers)
	assert(need.renewals==1)
	var phase=u.mission.plan_state
	phase.active=true
	phase.last_push=s.tick
	s.tick=need.lift_until+1
	assert(need.relocating(s,u))
	cmd.opening=1
	assert(not need.relocating(s,u))
	cmd.opening=0
	s.tick=need.last_lift+Aid.PERIOD
	assert(not need.relocating(s,u) and cmd.anchor(s,u))
	print("A depleted base waits for relief fire and has a limited relocation window PASS")

func _initialize():
	calls(0)
	calls(1)
	transfer()
	detour()
	quit()
