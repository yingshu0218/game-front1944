extends RefCounted
## A leader states a task, not a list of destinations. Delivery, intention
## and response belong to the individual. Nothing here uses the camera or RNG.
enum { NONE, ADVANCE, EXPECT, DEFEND, CONTACT, COVER, BOUND, RELIEVE, ENTER, SECURE, RALLY, WATCH, MOVE }
enum Action { FREE, LISTEN, MOVE, PROTECT, COVER, SEEK, WORK, RELOAD, WAIT, OBSERVE, CATCH, ASSIST, REAR, RESPOND, CARRY, FALL_BACK, MAKE_ROOM, RECOVER }
const CAPTION=["","分散前进！","原地接应！","守住阵地！","有敌人，散开！","找掩体，掩护！","掩护，交替前进！","换组，跟上！","分批进入！","守住目标！","后撤重整！","就地警戒！","向指定地点前进！"]
const VERB=["自主行动","接收口令","跟进","避弹","掩护射击","转移隐蔽","救护中","装填","待机","警戒","跟进就位","掩护队友","后方待命","接近伤员","转运伤员","重整","让出通道","隐蔽休整"]
const DISPLAY=31
var issuer:=-1
var serial:=0
var kind:=NONE
var issued:=-100
var spoken:=""
var last_bound:=-1
var seen_contact:=-100

class Decision:
	var squad:=-1
	var leader:=-1
	var order:=0
	var heard:=-1
	var serial:=0
	var action:=0
	var sector:=.0
	var started:=-1
	var initiative:=.5
	var spacing:=.5
	var scout:=false
	var gun:=false

	func character(m,org):
		# Stable across new orders, joining another team and an officer loss.
		# Temperament and fitness come from this actor's seeded attributes.
		scout=m.duty=="侦察员"
		gun=m.kit in [org.AUTO,org.SUPPORT,org.US_SUPPORT]
		initiative=clampf(.49+(m.nerve-1.)*1.24+(m.stamina-1.)*.79,.04,.96)
		spacing=clampf(.5+(m.stamina-1.)*2.0-(m.nerve-1.)*.54,.08,.92)

	func forget():
		squad=-1
		leader=-1
		order=0
		heard=-1
		started=-1
		action=0
		serial=0
		sector=.0

	func choose(next:int,t:int):
		if next!=action:started=t
		action=next

	func delivery(s,m,officer)->int:
		if m==officer:return 0
		var gap=m.at.distance_to(officer.at)
		var through_wall=2 if gap>3. and not s.sight.clear(m.at,officer.at) else 0
		var stress=m.pressure.value*.034+maxf(.0,.85-m.energy)*3.+minf(1.,m.strain)
		var aware=m.aim_at.is_finite() or m.notice_until>s.tick
		var delay=.52+gap*.21+(1.-initiative)*2.7+stress+through_wall
		return clampi(roundi(delay)-int(scout)-int(aware),1,11)

	func accept(s,u,m,officer,call):
		squad=u.id
		leader=officer.identity
		serial=call.serial
		order=call.kind
		heard=s.tick+delivery(s,m,officer)
		# Assign a sector once, never sweep it back and forth when the
		# formation centre jitters. A real target always takes precedence.
		var flank=m.slot.y*(-1. if u.team==s.defender else 1.)
		sector=clampf(flank*.093,-.47,.47)*(.54 if gun else 1.)

	func under_fire(s,m)->bool:
		return m.pressure.pinned or m.avoiding() or m.stagger_until>s.tick or m.hesitate>s.tick or m.hide_until>s.tick

	func assess(s,u,m):
		if m.lost or m.wounded>0. or m.down>.1:
			choose(Action.FREE,s.tick)
		elif m.hand in [2,3]:
			choose(Action.CARRY,s.tick)
		elif m.yielding:
			choose(Action.MAKE_ROOM,s.tick)
		elif m.hand or m.job or m.helping:
			choose(Action.WORK,s.tick)
		elif under_fire(s,m):
			choose(Action.PROTECT,s.tick)
		elif u.waiting:
			choose(Action.WAIT,s.tick)
		elif u.retreat>0. or u.order in ["撤回","重整"]:
			choose(Action.FALL_BACK,s.tick)
		elif u.kind==s.Roster.AID:
			if m.aid_call>=0:choose(Action.RESPOND,s.tick)
			elif m.aid_post.is_finite() and m.at.distance_squared_to(m.aid_post)>.36:choose(Action.SEEK,s.tick)
			else:choose(Action.REAR,s.tick)
		elif m.spread_until>s.tick or (m.seat>=0 and not m.settled):
			choose(Action.SEEK,s.tick)
		elif m.refill_left>0 and not m.vault:
			choose(Action.RELOAD,s.tick)
		elif m.mind.resting(s,u,m):
			choose(Action.RECOVER,s.tick)
		elif m.sense.holding(s,u,m):
			choose(Action.ASSIST,s.tick)
		elif s.Relay.in_burst(s,m) or m.cast or m.cover_for>=0:
			choose(Action.COVER,s.tick)
		elif heard>s.tick:
			choose(Action.LISTEN,s.tick)
		elif m.relay_role==s.Relay.WAIT or (m.relay_role==s.Relay.TRAVEL and s.tick<m.relay_depart):
			choose(Action.WAIT,s.tick)
		elif m.relay_role==s.Relay.TRAVEL or m.vault:
			choose(Action.MOVE,s.tick)
		elif m.relay_role in [s.Relay.SUPPORT,s.Relay.SETTLE] or (m.settled and m.aim_at.is_finite()):
			choose(Action.COVER,s.tick)
		elif s.Tactics.lone_watch(s,u,m):
			choose(Action.OBSERVE,s.tick)
		elif u.mission and u.mission.catch_up and not u.mission.contains(m.at):
			choose(Action.CATCH,s.tick)
		elif order in [EXPECT,COVER,DEFEND,SECURE,WATCH,CONTACT] and (u.path.is_empty() or u.link.hold or m.settled):
			choose(Action.COVER if m.aim_at.is_finite() else Action.OBSERVE,s.tick)
		else:
			choose(Action.MOVE if not u.path.is_empty() else Action.OBSERVE,s.tick)

	# Evaluate volunteering for each bound before any actor has moved.
	# Preserve a live lane. A tired soldier can still move if he has a
	# sheltered destination, but will not volunteer for an exposed dash.
	func willing(s,m,protected_path:bool)->bool:
		if m.pressure.pinned or m.cast or m.refill_left or m.ammo<=0 or s.Relay.in_burst(s,m):return false
		if m.sense.buddy>=0 and m.sense.until>s.tick:return false
		if m.mind.intent==s.Mind.BREATHE and s.tick<m.mind.rest_until and m.settled:return false
		if under_fire(s,m) or m.hand or m.job or m.yielding:return false
		if m.pressure.value>=s.Suppression.ALERT and not protected_path and m.settled:return false
		if not protected_path and m.energy<.38 and not m.aim_at.is_finite():return false
		return true

	func bid(m)->float:
		if order==NONE:return .0
		var margin=m.mind.advance_bias*1.6+initiative-.5+(.53 if scout else .0)-(.87 if gun else .0)
		if m.ammo<=2:margin-=.49
		if m.pressure.value>.0:margin-=m.pressure.value*.022
		if order==ENTER and not gun:margin+=.42
		return margin

	func scatter_delay(s,m)->int:
		# Locally observed danger need not wait for a shouted warning.
		if m.notice_until>s.tick or m.pressure.last>=s.tick-2 or m.aim_at.is_finite():return 0
		return clampi(heard-s.tick,0,5)

	func depart(s,m)->int:
		var delay=1.+(1.-initiative)*2.7+maxf(.0,.89-m.energy)*3.
		delay+=m.pressure.value*.04+(.8 if gun else .0)-(.6 if scout else .0)
		return maxi(heard,s.tick+clampi(roundi(delay),1,8))

	func hold_step(s,u,m)->bool:
		if action==Action.RECOVER and m.mind.resting(s,u,m):return true
		if action==Action.ASSIST and m.seat>=0 and m.sense.holding(s,u,m):return true
		if squad!=u.id or serial!=u.orders.serial or m.vault or m.cast or m.avoiding() or m.job or m.hand or m.yielding:return false
		if m.spread_until>s.tick or m.relay_role!=s.Relay.FREE or m.edge or u.retreat>0.:return false
		if m.seat>=0 and not m.settled and s.Default.engaged(s,u):return false
		if action==Action.LISTEN:return not u.path.is_empty() and not m.aim_at.is_finite()
		if not m.settled or m.seat<0 or u.mission==null or u.mission.catch_up:return false
		return action==Action.PROTECT or (action==Action.RELOAD and u.contact and order!=ENTER)

func clear(u):
	issuer=-1
	kind=NONE
	spoken=""
	issued=-100
	last_bound=-1
	seen_contact=-100
	for m in u.people:
		m.decision.forget()
		m.mind.terrain.cancel(m)
		m.mind.exchange.cancel(m)
		m.sense.clear_lane()

func speaker(s,u):
	if u.kind!=s.Roster.INF or not u.auto or u.waiting or u.aboard or u.alive<2 or u.lead<0 or u.lead>=u.people.size():return null
	var m=u.people[u.lead]
	if not s.Coordination.standing(m) or m.job or m.hand or m.helping:return null
	return m

func issue(s,u,officer,next:int):
	var relief=issuer>=0 and issuer!=officer.identity
	issuer=officer.identity
	kind=next
	issued=s.tick
	serial+=1
	spoken=CAPTION[kind]
	if kind==DEFEND and u.mission and u.mission.contains(u.pos):
		spoken="守住这里！"
		if u.mission.guard_name!="":spoken="守住"+u.mission.guard_name+"！"
	if kind==EXPECT:
		if u.link.blocked:spoken="保持距离！"
		elif u.link.regroup_until>s.tick:spoken="接应后队！"
		elif u.link.covering>=0:spoken="掩护友班！"
	if kind==COVER and u.link.covering>=0:spoken="掩护友班！"
	if kind==CONTACT and u.mission and u.mission.defending:spoken="注意来敌，守住！"
	if kind==ADVANCE and u.mission and u.mission.post>=0:spoken="向"+s.site.TARGET+"推进！"
	if kind==ENTER and u.link.breach:spoken="跟我突入！"
	if s.Assault.fire_base(s,u):
		if kind in [ADVANCE,BOUND] and s.Assault.wing(u):
			spoken="从左侧迂回！" if u.mission.wing<0 else "从右侧迂回！"
			if u.mission.plan_state.turned:spoken="向目标靠拢！"
		if kind==COVER and s.Assault.providing(s,u):spoken="机枪压制，掩护！"
	if u.mission and u.mission.plan_state.active and kind in [ADVANCE,BOUND,RELIEVE]:
		var task=u.mission.plan_state
		spoken=["","换路，绕过去！","接应友班！","跟上，逐段推进！"][task.mode]
		if task.turning():spoken="掩护，左侧推进！" if task.flank<0 else "掩护，右侧推进！"
	if s.Assault.applies(s,u):
		var command=u.mission.command
		if kind in [COVER,EXPECT] and command.anchor(s,u):
			if s.Assault.providing(s,u):spoken="机枪压制，掩护友班！"
			elif u.link.guns:spoken="步枪接替掩护！"
		if kind in [COVER,EXPECT] and u.mission.support.providing(s,u):
			for peer in s.groups[u.team]:
				if peer.id==u.mission.support.receiver:spoken="掩护"+s.Roster.title(peer)+"！"
		if kind in [ADVANCE,BOUND,RELIEVE]:
			if command.opening and (not u.mission.wing or u.mission.plan_state.turned):spoken="突破口，跟上！"
			elif u.mission.support.relocating(s,u):spoken="换位，找掩护！"
			elif command.follow and not u.mission.plan_state.active:spoken="接应左翼！" if command.follow<0 else "接应右翼！"
	if relief:spoken="我接替，"+spoken
	if kind in [BOUND,RELIEVE]:last_bound=u.relay.steps
	for m in u.people:
		if not s.Coordination.standing(m):
			m.decision.forget()
			continue
		# Local calls cannot warn a separated member through a house.
		# Long-lived attack and defence objectives remain his mission.
		if kind in [CONTACT,COVER,RELIEVE,BOUND,EXPECT] and m!=officer and (m.at.distance_squared_to(officer.at)>24.*24. or not s.sight.clear(m.at,officer.at)):continue
		m.decision.accept(s,u,m,officer,self)
		# A new goal supersedes the old departure. The local reflex has
		# priority even while a distant soldier is listening.
		if kind in [ADVANCE,MOVE,DEFEND] and not u.path.is_empty() and m.relay_role==s.Relay.FREE:
			m.start_at=m.decision.heard

func plan(s,u):
	var officer=speaker(s,u)
	if not officer:
		if issuer>=0:clear(u)
		return
	var t=s.tick
	var alerted=s.Default.engaged(s,u)
	var first=alerted and t-seen_contact>37
	if alerted:seen_contact=t
	var goal=u.mission
	var next=NONE
	if u.retreat>0. or u.order in ["撤回","重整"]:next=RALLY
	elif goal and u.link.breach:next=ENTER
	elif first:next=CONTACT
	elif goal and goal.defending:next=DEFEND
	elif goal and goal.entered and not goal.direct:next=SECURE
	elif goal and goal.catch_up:next=ENTER
	elif goal and goal.direct:next=MOVE
	elif u.link.hold:next=COVER if u.contact else EXPECT
	elif u.relay.active:next=RELIEVE if u.relay.handoffs>0 and u.relay.started else BOUND
	elif goal:next=ADVANCE
	elif u.order=="自主警戒":next=WATCH
	elif alerted:next=COVER
	else:return
	# Hold short-lived announcements long enough to read. Danger, a new
	# mission and a successor take precedence over routine transitions.
	var immediate=officer.identity!=issuer or first or next in [RALLY,ENTER] and kind!=next
	if not immediate:
		if t-issued<DISPLAY:return
		if next==kind:return
	if officer.vault or officer.down>.01 or officer.stagger_until>t or officer.avoiding():return
	issue(s,u,officer,next)

func handoff(s,u):
	if not u.relay.active or u.relay.linking or not u.relay.started or last_bound==u.relay.steps:return
	var officer=speaker(s,u)
	if not officer or officer.vault or officer.avoiding() or officer.stagger_until>s.tick:return
	if kind in [ENTER,RALLY] or (kind==CONTACT and s.tick-issued<14):return
	if s.tick-issued<16 and kind in [BOUND,RELIEVE]:return
	issue(s,u,officer,RELIEVE if u.relay.handoffs else BOUND)
	for m in u.people:
		if m.relay_role==s.Relay.TRAVEL and m.relay_depart>=s.tick:m.relay_depart=maxi(m.relay_depart,m.decision.heard)

func visible(s,u)->bool:
	if spoken=="" or s.tick-issued>=DISPLAY or s.tick<issued:return false
	var officer=speaker(s,u)
	return officer!=null and officer.identity==issuer and officer.down<.01
