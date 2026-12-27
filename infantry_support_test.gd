extends SceneTree
## A relief call passes a sector. A shot, a firing lane and permission to
## move are three separate checks and must remain local to each actor.
const S=preload("res://src/simulation.gd")
const HUD=preload("res://src/hud.gd")
const M=S.Tactics
const P=Vector2(-64.,-90.)
const FIRST=P+Vector2(49.,-4.)
const SECOND=P+Vector2(55.,12.)

func post(s,m):
	var b=s.behavior
	var i=b.spots.size()
	b.add(s,m.at,"石墙旁",{},Vector2.LEFT,Rect2(m.at+Vector2(1.,-1.8),Vector2(.6,3.6)))
	b.occupy(m,i,m.at)
	m.settled=true

func field(team):
	var s=S.new(S.RIDGE)
	s.rng.seed=41
	var u=s.spawn(team,S.Roster.INF,P,0)
	s.groups[team].append(u)
	u.people.resize(4)
	for i in 4:
		var m=u.people[i]
		m.at=P+Vector2.DOWN*4.*i
		m.prev=m.at
		m.heading=.0
	var enemy=s.spawn(1-team,S.Roster.INF,SECOND,0)
	s.groups[1-team].append(enemy)
	enemy.people.resize(1)
	enemy.people[0].at=SECOND
	enemy.people[0].prev=SECOND
	s.refresh_numbers()
	s.contact_system.prepare(s)
	assert(s.set_objective([u],P+Vector2.RIGHT*74.,team)==1)
	s.tick=90
	u.contact=true
	u.alert=170
	u.last_focus=SECOND
	u.link.center=u.pos
	for i in 3:post(s,u.people[i])
	return s

func handoff(team):
	var s=field(team)
	var u=s.groups[team][0]
	var enemy=s.groups[1-team][0].people[0]
	var a=u.people[0]
	var b=u.people[1]
	var c=u.people[2]
	var rng=s.rng.state
	a.sense.remember(FIRST,s.tick)
	b.sense.remember(SECOND,s.tick)
	b.ammo=1
	b.fired=s.tick-1
	assert(M.request(s,b)==M.CHANGING and not b.refill_left)
	M.pair(s,u,[b],{})
	assert(a.sense.buddy==b.identity and c.sense.buddy<0)
	assert(a.sense.sector==M.patch(FIRST) and a.sense.respond_at>s.tick)
	assert(s.contact_system.take_over(s,u,a,a.at,100.)<0)
	assert(HUD.handoff(s,u).is_empty())
	b.refill_left=15
	while s.tick<a.sense.respond_at:
		s.tick+=1
		b.sense.remember(SECOND+Vector2.RIGHT*16.,s.tick)
		M.pair(s,u,[b],{})
	a.decision.assess(s,u,a)
	assert(a.sense.sector==M.patch(SECOND) and a.sense.sector!=SECOND)
	assert(a.sense.source==FIRST and a.sense.private_track<0)
	assert(a.mark<0 and not a.aim_at.is_finite() and a.sense.task==M.CHANGING)
	assert(HUD.handoff(s,u).contains(S.Roster.call_sign(b)))
	assert(s.contact_system.take_over(s,u,a,a.at,100.)==enemy.identity)
	assert(s.contact_system.take_over(s,u,a,a.at,12.)<0)
	c.at=P.lerp(SECOND,.33)
	assert(s.contact_system.take_over(s,u,a,a.at,100.)<0)
	c.at=c.prev
	a.cover_for=b.identity
	assert(s.contact_system.take_over(s,u,a,a.at,100.)<0)
	a.cover_for=-1
	s.sight.add(Rect2(P.lerp(SECOND,.5)-Vector2.ONE,Vector2(2.,2.)),.0)
	assert(s.contact_system.take_over(s,u,a,a.at,100.)<0)
	a.refill_left=6
	M.pair(s,u,[b],{})
	assert(a.sense.buddy<0 and a.sense.respond_at<0 and not a.sense.relief_area.is_finite())
	assert(s.rng.state==rng)
	print(team," · advance reload call, delayed sector, personal sight, safe lane and release PASS")

func choose_guard(team):
	var s=field(team)
	var u=s.groups[team][0]
	var a=u.people[0]
	var b=u.people[1]
	var c=u.people[2]
	for guard in [a,c]:
		guard.aim_at=SECOND
		guard.lift=1.
		guard.sense.remember(SECOND,s.tick)
		guard.watching=s.groups[1-team][0].people[0].identity
	b.refill_left=16
	a.rest=s.tick+14
	c.rest=s.tick
	M.pair(s,u,[b],{})
	assert(c.sense.buddy==b.identity and a.sense.buddy<0)
	c.ammo=1
	c.fired=s.tick
	a.rest=s.tick
	s.tick+=1
	M.pair(s,u,[b],{})
	assert(c.sense.buddy<0 and a.sense.buddy==b.identity)
	assert(c.ammo==1 and b.refill_left==16)
	print(team," · prefer a ready guard and release a nearly empty one PASS")

func finish_burst(team):
	var s=field(team)
	var u=s.groups[team][0]
	u.mission.defending=true
	var gun=u.people[0]
	var caller=u.people[1]
	var foe=s.groups[1-team][0].people[0]
	gun.kit=S.Roster.SUPPORT if team else S.Roster.US_SUPPORT
	gun.ammo=25
	gun.mark=foe.identity
	gun.aim_at=FIRST
	gun.fired_at=FIRST
	gun.fired=s.tick-1
	gun.observed_at=gun.fired
	gun.sense.remember(FIRST,gun.fired,foe.identity)
	gun.sequence_left=3
	gun.until=s.tick+5
	gun.rest=s.tick+10
	caller.refill_left=15
	M.pair(s,u,[caller],{})
	assert(gun.sense.holding(s,u,gun))
	# The current burst stays on the shooter's own last sighting when
	# the target moves behind a screen. The screen itself stops tracking.
	s.sight.add(Rect2(SECOND-Vector2(3.,1.),Vector2(2.,2.)),.0)
	s.contact_system.update_focus(s,u,gun,0,true,150.)
	assert(gun.pressing and gun.aim_at==FIRST and gun.observed_at==s.tick-1)
	assert(gun.sequence_left==3 and gun.ammo==25 and gun.sense.source==FIRST)
	gun.sequence_left=0
	s.contact_system.update_focus(s,u,gun,0,true,150.)
	assert(not gun.pressing and gun.mark<0 and not gun.aim_at.is_finite())
	print(team," · finish an existing burst on a known spot, no tracking or restart PASS")

func watch(team):
	var s=field(team)
	var u=s.groups[team][0]
	var a=u.people[0]
	var b=u.people[1]
	var c=u.people[2]
	var aim=P+Vector2.RIGHT*56.
	a.shoulder_until=s.tick+18
	a.lift=1.
	a.fired=s.tick-1
	a.fired_at=aim
	a.fired_from=Vector3(P.x+1.,s.site.ground(P)+1.4,P.y)
	var ammo=a.ammo
	assert(not a.aim_at.is_finite() and not s.Coordination.provides_fire(s,u,a))
	assert(a.movement.holds_lane(s,u,a,aim))
	assert(b.movement.opening(s,u,b,aim))
	assert(not s.behavior.can_cross(s,u,b,aim))
	assert(s.behavior.can_cross(s,u,b,aim,true))
	c.movement.long_dash=true
	c.settled=false
	assert(not s.behavior.can_cross(s,u,b,aim,true))
	c.movement.long_dash=false
	c.settled=true
	a.refill_left=4
	assert(not b.movement.opening(s,u,b,aim))
	a.refill_left=0
	a.hide_until=s.tick+3
	assert(not b.movement.opening(s,u,b,aim))
	a.hide_until=-1
	c.at=P.lerp(aim,.2)
	assert(not b.movement.opening(s,u,b,aim))
	c.at=c.prev
	assert(not b.movement.opening(s,u,b,aim+Vector2.DOWN*15.))
	s.tick+=8
	assert(not b.movement.opening(s,u,b,aim))
	assert(not a.aim_at.is_finite() and a.ammo==ammo and a.mark<0)
	print(team," · one covered departure, lost contact, reload, duck, crossed lane and expiry PASS")

func impacts():
	var s=S.new(S.RIDGE)
	s.start()
	var u=s.groups[1][0]
	var m=u.people[2]
	var w=s.walls.by_slot[m.seat]
	var a=m.at+Vector2.LEFT*40.
	var b=Vector2(w.at.x-w.width,m.at.y)
	var y=w.base+w.height(b)-.1
	var p=m.pressure
	var hp=m.hp
	var rng=s.rng.state
	assert(p.on_parapet(s,m,a,b,y))
	assert(not p.on_parapet(s,m,a,b,y+1.))
	assert(not p.on_parapet(s,m,a,b+w.along*1.8,y))
	assert(not p.on_parapet(s,m,m.at+Vector2.RIGHT*20.,b,y))
	s.reflex.notice(s,a,b,0,true,y)
	assert(p.run==1 and not p.swept(s,m) and p.value<S.Suppression.ALERT)
	s.tick+=12
	s.reflex.notice(s,a,b,0,true,y)
	assert(p.run==1)
	for i in 9:s.reflex.notice(s,a,b,0,true,y)
	assert(p.swept(s,m) and p.gained<=S.Suppression.MAX_IMPULSE and not p.pinned)
	m.rise=1.
	for i in 4:
		s.tick+=1
		s.reflex.notice(s,a,b,0,true,y)
		s.reflex.prepare(s,u)
		s.behavior.Corner.low_pose(s,u,m,2)
	assert(p.pinned and m.hide_until>s.tick and m.rise==.0)
	assert(m.hp==hp and s.rng.state==rng)
	for peer in u.people:
		if peer.at.distance_to(b)>s.Reflex.NEAR:assert(not peer.pressure.swept(s,peer))
	for i in 8:
		s.tick+=1
		p.recover(s,u,m)
	assert(p.pinned)
	for i in 50:
		s.tick+=1
		p.recover(s,u,m)
	assert(not p.pinned and not p.swept(s,m) and p.value==.0)
	print("Same section and direction, no false hit, bounded pressure and recovery PASS")

func _initialize():
	impacts()
	for side in 2:
		handoff(side)
		choose_guard(side)
		finish_burst(side)
		watch(side)
	quit()
