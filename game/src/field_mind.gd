extends RefCounted
## One mind per soldier. Tactical orders are constraints. Evidence, preferences,
## and the time of the next voluntary decision belong to this individual.
enum { IDLE, SEARCH, PRESS_ON, HOLD, BREATHE, SHELTER, STANDBY, AID, AVOID }
const Roster=preload("res://src/roster.gd")
const RANGE=16.
const EARSHOT=46.
var exchange=preload("res://src/post_relief.gd").new()
var terrain=preload("res://src/terrain_choice.gd").new()
var intent:=IDLE
var changed:=-100
var review:=-1
var rest_until:=-1
var rested:=-1
var advance_bias:=.0
var guard_bias:=.0
var hazard:=.0
var covered_by_peer:=false
var assessed:=-1
var last_order:=-1
var sound:=Vector2.INF
var sound_until:=-1
var warning:=Vector2.INF
var warning_until:=-1
var attention_until:=-1
var nearby_help:=false

func reset():
	exchange.clear()
	terrain.clear()
	intent=IDLE
	changed=-100
	review=-1
	rest_until=-1
	rested=-1
	advance_bias=.0
	guard_bias=.0
	hazard=.0
	covered_by_peer=false
	nearby_help=false
	assessed=-1
	last_order=-1
	sound=Vector2.INF
	sound_until=-1
	warning=Vector2.INF
	warning_until=-1
	attention_until=-1

# Test actual facing before target identity can influence selection. A short
# peripheral band covers chance encounters. A sound only turns the observer.
# Independent from ballistics. A moving rifleman has less time to
# recognise a distant contact. A steady observer can see beyond the
# reach of a short weapon, but cannot shoot beyond its actual range.
static func radius(m)->float:
	var travel=clampf(m.stride,.0,1.)
	var base=116. if m.kit==Roster.BAG else (176. if m.decision.scout or m.decision.gun else 158.)
	var steady=maxf(m.lift,1. if m.settled else m.motion.y)
	var reach=base+minf(1.,steady)*28.-travel*42.-m.pressure.value*.39
	if m.refill_left>0 or m.job or m.avoiding():reach-=30.
	if m.pressure.pinned:reach=minf(42.,reach)
	return clampf(reach,22.,204.)

static func cone(m,nearby:bool)->float:
	return (.03 if nearby else (.32 if m.lift>.76 else .15))+(.17 if m.pressure.pinned else .0)

static func in_view(m,origin:Vector2,p:Vector2,reach:float=-1.)->bool:
	if not p.is_finite():return false
	var delta=p-origin
	var d=delta.length_squared()
	if d<=8.*8.:return true
	var front=Vector2.from_angle(m.heading).dot(delta)
	if front<=.0:return false
	if reach<.0:reach=radius(m)
	var spread=cone(m,d<25.*25.)
	return d<=reach*reach and front*front>=d*spread*spread

# Cone and range are still useful on their own. For an actual sighting
# the observer's own lip must also clear the ray, even at arm's length.
static func can_look(s,m,origin:Vector2,p:Vector2,reach:float=-1.)->bool:
	if not in_view(m,origin,p,reach):return false
	return s.behavior.Corner.blind_post(m)<0 or not s.behavior.Corner.screened(s,m,p)

# Use a snapshot from the previous simulation tick. Quantise to a bearing
# without retaining the origin, enemy identity, or a reference to the source.
func hear(s,m,shots):
	if s.tick>=sound_until:sound=Vector2.INF
	if sound.is_finite() or m.aim_at.is_finite() or shots.is_empty():return
	var best=EARSHOT*EARSHOT
	var at=Vector2.INF
	for p in shots:
		var d=m.at.distance_squared_to(p)
		if d>=best or d<.01:continue
		if d>18.*18. and not s.sight.clear(m.at,p):continue
		at=p
		best=d
	if not at.is_finite():return
	var angle=snappedf(m.at.angle_to_point(at),TAU/12.)
	sound=m.at+Vector2.from_angle(angle)*30.
	sound_until=s.tick+12+m.identity%5

# A shout to disperse communicates a broad sector. The actual speaker
# must be nearby. A standing unit alert without a named spotter comes
# from the leader and supplies the formation's watch direction only.
static func call_bearing(s,u,m)->Vector2:
	if u.alert<=s.tick or not u.last_focus.is_finite() or u.waiting or u.aboard:return Vector2.INF
	if m.sense.focus(s.tick).is_finite() or m.aim_at.is_finite() or m.rival>=0:return Vector2.INF
	# A named spotter speaks only through the local delayed message.
	if u.last_caller>=0 or u.lead<0 or u.lead>=u.people.size():return Vector2.INF
	var caller=u.people[u.lead]
	var angle=caller.heading
	if not s.Coordination.standing(caller) or caller.pressure.pinned:return Vector2.INF
	if m.at.distance_squared_to(caller.at)>s.Tactics.REPORT_RANGE**2 or not s.sight.clear(m.at,caller.at):return Vector2.INF
	# A general order gives orientation. Visible covering fire can narrow
	# the range to one broad band for choosing shelter, never for aiming.
	var direction=Vector2.from_angle(snappedf(angle,TAU/8.))
	for guard in u.people:
		if guard==m or guard.fired<0 or s.tick-guard.fired>12 or not guard.fired_at.is_finite():continue
		if guard.pressure.pinned or guard.refill_left or not s.Coordination.standing(guard):continue
		if m.at.distance_squared_to(guard.at)>RANGE*RANGE or not s.sight.observed(m.at,guard.at):continue
		if direction.dot(m.at.direction_to(guard.fired_at))<.91:continue
		return m.at+direction*maxf(16.,snappedf(m.at.distance_to(guard.fired_at),16.))
	return m.at+direction*(s.Coordination.RELEASE+RANGE)

func warning_from(s,u,m):
	if s.tick<warning_until:return
	warning=call_bearing(s,u,m)
	if warning.is_finite():warning_until=mini(u.alert,s.tick+9)

func bearing(m,t:int)->Vector2:
	var observed=m.sense.focus(t)
	if observed.is_finite():return observed
	if t<sound_until:return sound
	return warning if t<warning_until else Vector2.INF

func aware(m,t:int)->bool:
	return m.aim_at.is_finite() or t<m.notice_until or t<attention_until or bearing(m,t).is_finite()

func commit(next:int,t:int):
	if intent!=next:changed=t
	intent=next

# Actual return fire and unaided comrades matter only within sight. Soldiers
# cannot read remote allies' comfort, targets or remaining rounds.
func check_neighbours(s,u,m,focus:Vector2):
	covered_by_peer=false
	nearby_help=false
	for other in u.people:
		if other==m or not s.Coordination.standing(other):continue
		var assisting=other.refill_left>0 or other.job or other.pressure.pinned or other.relay_role==s.Relay.TRAVEL
		var firing=other.fired>=0 and s.tick-other.fired<=14 and not other.refill_left and not other.pressure.pinned and not other.avoiding()
		if not assisting and not firing:continue
		if m.at.distance_squared_to(other.at)>RANGE*RANGE or not s.sight.observed(m.at,other.at):continue
		if assisting:nearby_help=true
		if firing and other.fired_at.is_finite() and (not focus.is_finite() or m.at.direction_to(other.fired_at).dot(m.at.direction_to(focus))>.72):
			covered_by_peer=true
		if nearby_help and covered_by_peer:return

func can_pause(s,u,m)->bool:
	if u.waiting or u.retreat>0. or not u.auto or u.aboard or u.kind!=s.Roster.INF:return false
	if m.job or m.hand or m.helping or m.yielding or m.vault or m.cast or m.refill_left or m.avoiding() or m.pressure.pinned:return false
	if m.relay_role!=s.Relay.FREE or m.cover_for>=0 or m.spread_until>s.tick or m.edge or s.Relay.in_burst(s,m):return false
	if u.mission and (u.mission.direct or u.mission.catch_up or u.link.breach):return false
	if not s.Default.covered(s,m) or m.at.distance_squared_to(m.prev)>.002:return false
	var focus=s.behavior.cover_focus(s,u,m)
	if focus.is_finite() and not s.behavior.faces(m,focus):return false
	return not m.rival_pos.is_finite() or m.at.distance_squared_to(m.rival_pos)>19.*19.

func resting(s,u,m)->bool:
	return intent==BREATHE and s.tick<rest_until and can_pause(s,u,m)

func think(s,u,m):
	var t=s.tick
	assessed=t
	warning_from(s,u,m)
	var focus=bearing(m,t)
	if focus.is_finite() or m.aim_at.is_finite() or m.notice_until>t:attention_until=t+9
	var orders=m.decision
	# A personal emergency, an explicit order, or leaving shelter cancels
	# deliberation immediately. Never spend the rest interval in the open.
	if orders.under_fire(s,m) or m.job or m.hand or u.waiting or u.retreat>0.:
		commit(AID if m.job or m.hand else (AVOID if orders.under_fire(s,m) else IDLE),t)
		review=t+1
		rest_until=-1
		advance_bias=.0
		guard_bias=.0
		return
	var new_order=last_order!=orders.serial
	last_order=orders.serial
	if intent==BREATHE:
		if not new_order and resting(s,u,m):return
		rest_until=-1
		review=t
	var exposed=m.seat<0 and aware(m,t)
	if not new_order and t<review and not (exposed and intent!=SHELTER and u.kind==s.Roster.INF):return
	review=t+2+(m.identity+(t >> 2))%3
	var fatigue=1.-m.energy
	var stress=m.pressure.value*.01
	var recent=1. if t-m.movement.impact_tick<13 or m.notice_until>t else .0
	var loss=1. if t-m.movement.loss_tick<26 else .0
	hazard=clampf(stress+.24*recent+.18*loss+.2*fatigue+.24*(1.-m.hp),.0,1.)
	if u.kind==s.Roster.AID:
		commit(AID if m.aid_call>=0 else (SHELTER if exposed else STANDBY),t)
		return
	check_neighbours(s,u,m,focus)
	if exposed and m.sense.searching(t):terrain.observe(s,u,m)
	var load=float(m.ammo)/maxi(1,s.Gear.CAPACITY[m.kit])
	var low=1.-smoothstep(.0,.32,load)
	var advance=.28+orders.initiative*.5+float(orders.scout)*.19+float(covered_by_peer)*.45
	advance+=.18*float(s.Default.attacking(u))-.47*hazard-.23*low-.22*float(orders.gun)
	var support=.25+.42*float(nearby_help)+.33*float(orders.gun)+.18*float(m.aim_at.is_finite())-.35*low-.32*hazard
	var recover=.9*hazard+.45*fatigue+.14*recent-.15*float(nearby_help)
	advance_bias=clampf(advance-support,-1.,1.)
	guard_bias=clampf(support-recover,-1.,1.)
	if exposed or (m.seat>=0 and not m.settled):
		commit(SHELTER,t)
		return
	if t>=rested and recover>maxf(.58,maxf(advance,support)) and can_pause(s,u,m) and not m.aim_at.is_finite() and t-m.fired>12:
		rest_until=t+6+roundi(hazard*6.)+m.identity%3
		rested=rest_until+32+m.identity%10
		commit(BREATHE,t)
		return
	# Bias the current option slightly to prevent rapid reversals.
	if intent==HOLD:support+=.13
	elif intent==PRESS_ON:advance+=.13
	if s.Default.attacking(u) and not u.link.hold and not u.path.is_empty() and (advance>support or not focus.is_finite()):
		commit(PRESS_ON,t)
	elif m.aim_at.is_finite() or (nearby_help and focus.is_finite()):commit(HOLD,t)
	else:commit(SEARCH,t)

func explanation(s,u,m)->String:
	if m.wounded>0. or m.lost or m.down>.1:return ""
	if m.sense.blocked==s.tick:return "友军挡住射线，暂缓开火"
	if u.waiting:return "等待行动命令"
	if u.retreat>0.:return "撤离险地，与队友会合"
	if m.job or m.hand:
		for task in s.relief.jobs:
			if task.id==m.job:return task.title()
		return "伤员需要转运" if m.hand in [2,3] else "正在协助救护"
	if m.parapet.sidestep:return "原位置连续中弹，贴掩体换位"
	if m.pressure.pinned:return "受到压制，等火力减弱"
	if m.pressure.swept(s,m):return "掩体连续中弹，压低身体"
	if s.Tactics.running_low(s,m):return "弹药将尽，准备换弹"
	if m.avoiding() or m.notice_until>s.tick:return "附近有来弹"
	if m.turn.shielding==s.tick:return "在墙后给战友留出探身空间"
	if m.turn.post>=0 and not m.refill_left and not m.aim_at.is_finite():
		if not m.settled:return "转角有盲区，贴墙靠近"
		if m.edge==s.behavior.Corner.BACK:return "退回墙后，避开火线"
		if m.edge==s.behavior.Corner.LOOK:return "探身观察转角另一侧"
		return "倚墙警戒，准备探身"
	if m.sense.buddy>=0 and m.decision.action==s.Orders.Action.ASSIST:
		if m.sense.task==s.Tactics.CHANGING:return "掩护战友换弹，接管射界"
		if m.sense.task==s.Tactics.PINNED:return "战友受压制，接替警戒"
		if m.sense.task==s.Tactics.CROSSING:return "战友正在换位，掩护通路"
		if m.sense.task==s.Tactics.RESCUE:return "有人正在救护，掩护伤员"
	if m.refill_left>0:return "正在装填弹药"
	if exchange.crossing(s,m):
		var helper=s.contact_system.actors.get(exchange.partner)
		if helper and helper.mind.exchange.taking_over==m.identity:
			if exchange.replacements>0:return "有人接替掩护，继续换位"
			return "战友留守警戒，按计划前进" if exchange.attached else "战友已接应，换到下一处掩体"
		return "接应中断，就近进入掩体" if m.at.distance_squared_to(exchange.goal)<9. else "接应中断，快速通过暴露地段"
	if s.tick<exchange.settle_until and not m.aim_at.is_finite():return "借坡沿遮挡，跪姿观察"
	if exchange.shielding(s,u,m) and not m.aim_at.is_finite():
		return "接替警戒，掩护战友换位" if exchange.taking_over>=0 else "看见战友前出，抬枪警戒"
	var movement=terrain.explanation(s,m)
	if not movement.is_empty():return movement
	if m.barrier and s.tick<m.parapet.alternate_until:return "邻兵正在探视，错开观察时机"
	if m.barrier and m.parapet.probing:return "等火力间隙，低姿确认来向" if m.parapet.caution else "先探头观察，确认前方动静"
	if m.mind.resting(s,u,m):return "借掩体缓一口气"
	if m.sense.obstructed(s,m) and not m.aim_at.is_finite():return "射线持续受阻，寻找新射界"
	if m.aim_at.is_finite():return "压制最后目击位置" if m.pressing else "已看清目标，保持瞄准"
	if intent==SHELTER and m.seat>=0 and not m.settled:return "已选好掩体，正在接近"
	if covered_by_peer and intent==PRESS_ON:return "已有战友开火掩护"
	if m.sense.searching(s.tick):
		if m.relay_role==s.Relay.TRAVEL:return "战友警戒，向下一处掩体搜索"
		if m.relay_role==s.Relay.SUPPORT:return "留在掩体观察，掩护战友搜索"
		if m.sense.evidence(s.tick)==s.Tactics.REPORT:return "收到方位通报，搜索可疑区域"
		return "目标消失，观察最后目击区域"
	if m.sense.source.is_finite():return "目视发现，观察目标动向"
	if s.tick<m.sense.heard_until or s.tick<warning_until:return "收到附近战友警报"
	if s.tick<sound_until:return "听见枪声，搜索来向"
	if u.kind==s.Roster.AID:return "接到伤员求助" if m.aid_call>=0 else "跟随步兵，留在后方"
	if u.link.hold and m.settled:return "保持间距，观察前方"
	if intent==PRESS_ON:return "按进攻命令寻找下一处掩体"
	return "警戒，搜索可疑动静"
