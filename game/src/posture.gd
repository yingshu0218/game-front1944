extends RefCounted
const Injury=preload("res://src/injury.gd")
const Corner=preload("res://src/cover_corner.gd")
const Partner=preload("res://src/partner_motion.gd")
const Reflex=preload("res://src/near_miss.gd")
const Relay=preload("res://src/squad_relay.gd")
## Animation samples come from the same clock as movement. Camera distance
## only changes mesh density, never the pose or position of a character.
const Stride=preload("res://src/stride_action.gd")
const Response=preload("res://src/reaction_motion.gd")
const Footing=preload("res://src/footing.gd")
const Balance=preload("res://src/balance.gd")
const Inertia=preload("res://src/inertia.gd")
const Carry=preload("res://src/weapon_carry.gd")
const FREE=0
const LOW=1
const GROUND=2
const TALL=3
const STYLES=["自主","低姿","卧姿","直立"]

static func duty(u):
	return u.waiting or u.retreat>0. or u.entrench>0. or u.dug or u.order=="撤回" or u.order=="重整"

static func group_speed(u):
	if u.stance==FREE or u.stance==TALL or duty(u):return 1.
	return .247 if u.stance==GROUND else .60

static func travel(u,m):
	if m.hand>0 or m.yielding or duty(u):return 1.
	if u.stance==GROUND:return .253
	if u.stance==LOW:return minf(.61,lerpf(1.,.254,m.motion.y))
	if m.motion.y>.12:return lerpf(1.,.254,m.motion.y)
	return 1.

static func signal_stop(u,tick):
	# A nearby available leader signals first. If the leader is busy or
	# absent, the deputy or the next available member takes the gesture.
	u.speaker=-1
	u.signal_until=-1
	for rank in u.people.size():
		var k=(maxi(0,u.lead)+rank)%u.people.size()
		var m=u.people[k]
		if m.lost or m.wounded>0. or m.job!=0 or m.hand>0 or k<u.front:continue
		if m.at.distance_squared_to(u.pos)>100.:continue
		u.speaker=k
		u.signal_until=tick+16
		return

static func sample(s,u,m,i):
	Partner.sample(s,u,m)
	m.previous_pose=m.motion
	m.previous_walk=m.walking
	m.previous_step=m.step_cycle
	var movement=m.at-m.prev
	var dist=minf(movement.length(),.62)
	var pace=dist*10.
	var turn=angle_difference(m.old_heading,m.heading)
	var dead=m.lost or m.wounded>0. or m.down>0.
	var on_task=m.hand>0 or s.tick<m.farewell_until or m.yielding or duty(u) or dead
	# Keep a signed shoulder turn while folding back against a corner.
	# Fade it independently from the lean so the feet finish the sidestep.
	m.was_shelter=m.shelter_pose
	var fold=.0
	if not on_task and m.edge!=Corner.FREE and m.edge!=Corner.LOOK:
		var amount=.54 if m.edge==Corner.OUT else .95
		fold=m.edge_view.cross(m.edge_axis)*amount
	m.shelter_pose.x=move_toward(m.shelter_pose.x,1. if m.barrier==1 and not on_task else .0,.32)
	m.shelter_pose.y=move_toward(m.shelter_pose.y,fold,.32)
	if m.pending_stance!=u.stance:
		m.pending_stance=u.stance
		m.react_at=s.tick+(u.id+3*i+int(m.nerve*7.))%5
	if s.tick>=m.react_at:m.preference=m.pending_stance
	var free=not on_task and m.preference==FREE
	var moving=pace>.21
	var leaning=free and moving and (u.contact or u.alert>s.tick) and (m.seat>=0 or m.strain>.18 or m.nerve<1.07)
	if free and m.hesitate>s.tick and not moving and (u.path.is_empty() or m.settled) and m.nerve<1.08 and m.strain>.69:
		m.dip_until=s.tick+18+(i*3+u.id)%17
	var exposed=free and not m.avoiding() and s.tick>=m.dip_after and not moving and not m.settled and m.seat<0 and m.seek_after>=0 and s.tick>=m.seek_after+3 and u.contact
	if exposed and (m.nerve<.94 or m.strain>.34 or (i+u.id)%4==0):
		m.dip_until=maxi(m.dip_until,s.tick+6)
	var open_ground=free and s.Default.exposed(s,u,m)
	if free and u.kind==s.Roster.AID and s.AidFollow.idle(u,m) and not moving and m.aid_post.is_finite() and m.seat<0:
		open_ground=m.at.distance_squared_to(m.aid_post)<.36
	m.sense.lane.update(s,u,m)
	var ready_low=open_ground and u.element.kneeling(s,m)
	if ready_low:open_ground=false
	var ground=open_ground or (not on_task and (m.preference==GROUND or (free and s.tick<m.dip_until and not moving)))
	# Stay on the elbows across a sight gap or a short shuffle. Measure
	# from the last actual stop so sustained travel can still stand up.
	if not moving and m.motion.y>.52:m.action.prone_from=m.at
	if free and m.seat<0 and m.motion.y>.52 and m.lift>.77 and m.action.keep_line(s,u,m):
		if m.at.distance_squared_to(m.action.prone_from)<.81:ground=true
	var low=not on_task and (m.preference==LOW or leaning or (free and not moving and m.settled and (u.shock>s.tick or m.strain>.2)))
	if ready_low or (free and m.spread_until>s.tick):low=true
	if free and m.pressure.value>=s.Suppression.ALERT:
		low=true
		if m.pressure.pinned and not moving and m.seat<0:ground=true
	var leaving=m.relay_role==Relay.TRAVEL and not Corner.waiting_aim(s,m) and not on_task
	if free and s.tick<m.spread_until and s.tick>=m.spread_at and not m.pressure.pinned:leaving=true
	if leaving:
		# Unfold before shifting the next foot. Keep a manual posture.
		if m.preference!=GROUND:ground=false
		if free:low=true
	if m.evade==Reflex.TUCK and free and moving:low=true
	var sit=m.crouch
	if not on_task:
		if m.preference==TALL:sit=0.
		if low:sit=.10 if moving else .91
		# Let a stop settle before committing to a kneel. One crowded
		# frame between two strides should not put a knee on the ground.
		if m.tracking_step and (moving or m.beat_until>s.tick):m.coast_ticks=6
		elif m.coast_ticks>0:m.coast_ticks-=1
		if m.coast_ticks>0 and not ground and not moving and m.preference!=TALL and m.brace<.1:
			sit=minf(sit,.135)
			low=low or m.motion.z>.3
		if leaving and m.preference!=GROUND:
			sit=minf(sit,.12)
		if m.relay_role in [Relay.SUPPORT,Relay.SETTLE] and m.relay_stop<2 and free:
			sit=minf(sit,.185)
	# The shoulders fold first. A fast duck can stop at the knees while
	# an exposed actor continues into the existing hand-supported fall.
	var reacting=not dead and not on_task and m.avoiding()
	if reacting and m.preference!=GROUND:
		ground=m.evade==Reflex.DROP and (s.tick>m.evade_at or m.motion.y>.4)
		if m.escape and m.escape.low:ground=true
		low=true
		if m.escape:sit=.96 if m.escape.sheltered or ground else (.19 if moving else .47)
		elif m.evade==Reflex.SEEK:sit=.14 if moving else .48
		elif m.evade==Reflex.RISE:sit=.58
		elif m.evade==Reflex.HIDE:sit=.92
		elif m.evade==Reflex.DUCK:sit=.54 if m.preference!=TALL else .22
		else:sit=.7
	# Lower the hips before shifting, then bring the shoulders up only
	# after the last support foot reaches the edge.
	if free and not reacting and (m.barrier or m.edge):
		ground=false
		low=true
		if m.parapet.sliding:
			sit=.56 if m.hide_until>s.tick else .44
		elif m.barrier==1:
			sit=lerpf(1.,m.action.cover_sit,smoothstep(.0,1.,m.rise))
			low=m.rise<.63
		elif m.barrier==2:
			sit=lerpf(.91,.22 if i%2 else .85,m.rise)
		elif m.edge in [Corner.OUT,Corner.BACK]:
			sit=.2 if moving else .57
		elif m.edge==Corner.LOOK:
			sit=.86 if i%3==0 else .18
			low=false
		else:sit=.95
	elif free and not reacting and m.seat>=0 and not m.settled and moving:
		low=true
		sit=.13
	if free and not reacting and not m.edge and not m.barrier and not m.vault:
		if m.movement.gait==m.movement.LOW_STEP and moving:
			low=true
			sit=maxf(sit,.224+.174*m.decision.spacing+.034*sin(m.gait*.23+.6*m.identity))
		elif m.movement.gait==m.movement.RUSH and moving:
			low=true
			sit=.11
	if m.cue_role==Partner.ACK and m.cue.w>.05 and not moving and free and not reacting:
		sit=maxf(sit,.54*m.cue.w)
	if not on_task and m.cover_radius>.0 and not s.behavior.fit_posture(s,m,ground):
		if m.preference==GROUND:
			# A direct order wins. Stop claiming the narrower standing spot.
			s.behavior.release(m)
		else:
			ground=false
			low=true
			sit=1.
	# The hands have found a clear line from the knee. Use the normal
	# hip and leg blend and leave the original gait and orders intact.
	var terrain=m.mind.terrain
	if free and not reacting and moving and terrain.sampled==s.tick and terrain.mode==terrain.BEND:
		sit=maxf(sit,.55+.12*m.strain)
		low=true
	if free and not reacting and (m.sense.lane.crawling(s,m) or (terrain.sampled==s.tick and terrain.mode==terrain.CRAWL)):
		ground=true
		low=true
	if free and m.sense.lane.raised(s.tick):
		ground=false
		low=true
		sit=1.
	if ground or m.motion.y>.08:sit=1.
	if dead:sit=0.
	# Keep the swing leg in motion across a single short path correction.
	var stride=clampf(pace/1.24,0.,1.)
	if not dead and not u.path.is_empty() and m.last_pace>.72 and pace<.19:
		stride=maxf(stride,m.walking.x*.84)
	if dead:stride=0.
	elif not moving and absf(turn)>.08:stride=minf(.61,absf(turn)*1.32)
	var blend=move_toward(m.walking.x,stride,.43 if moving else .328)
	# Preserve differences in stride above a jog. React to the first
	# accelerating step before the distance-driven clock can race ahead.
	var target_run=clampf((pace-1.54)/4.12,.0,1.)
	var run=move_toward(m.walking.y,target_run,.345 if target_run>m.walking.y else .255)
	var sidestep=0.
	if dist>.021 and not dead and m.hand!=2:
		sidestep=clampf(Vector2.from_angle(m.heading).cross(movement.normalized()),-1.,1.)
	var lower=.25 if reacting or open_ground else .17
	var crouch=move_toward(m.motion.x,sit,(lower if sit>m.motion.x else .21)*m.stamina)
	var descend=.205 if reacting or open_ground else .157
	var prone=move_toward(m.motion.y,1. if ground and crouch>.36 else 0.,(descend if ground else .183)*m.stamina)
	var stoop=move_toward(m.motion.z,1. if low else 0.,.241)
	if dead and (m.lost or m.wounded>0.):
		# Preserve crouch and ground contact as the starting pose of a fall.
		crouch=m.impact_pose.x
		prone=m.impact_pose.y
		# The next footfall never arrives. Keep the loaded stride and
		# forward lean until the knee buckles instead of returning to idle.
		var give=smoothstep(.095,.36,Response.visible_fall(m,m.down))
		blend=move_toward(m.walking.x,0.,.31*give)
		run=move_toward(m.walking.y,0.,.31*give)
		stoop=move_toward(m.motion.z,0.,.26*give)
		sidestep=lerpf(m.walking.z,.0,give)
	m.was_carry=m.carry_pose
	var hauling=m.hand==3 and not dead
	m.carry_pose.x=move_toward(m.carry_pose.x,1. if hauling else .0,.24)
	m.carry_pose.y=move_toward(m.carry_pose.y,1. if m.dragged else .0,.24)
	m.carry_pose.z=m.job_height if hauling or m.dragged else .0
	if m.hand in [2,3]:
		crouch=m.crouch
		prone=0.
		stoop=0.
	var direction=lerpf(m.motion.w,clampf(turn*2.34,-1.,1.),.55)
	m.old_guard=m.guard
	var brace_head=reacting and m.escape and (m.escape.sheltered or ground or s.tick+1>=m.escape.cover_at)
	m.guard=move_toward(m.guard,1. if brace_head else .0,.35 if brace_head else .27)
	m.previous_gesture=m.gesture
	var gesture=0.
	if not on_task and m.evade==Reflex.CLEAR and not ground and m.mark==-1 and m.watching==-1 and m.brace<.1 and m.lift<.1 and prone<.06:
		if m.cue_role!=0:gesture=.0
		elif i==u.speaker and s.tick<u.signal_until and (u.path.is_empty() or u.gather>s.tick):
			gesture=1.
		elif not moving and not u.contact and (s.tick+u.id*57+i*39)%148<13:
			gesture=-1.
	m.gesture=move_toward(m.gesture,gesture,.238 if gesture!=0. else .285)
	m.motion=Vector4(crouch,prone,stoop,direction)
	m.walking=Vector3(blend,run,lerpf(m.walking.z,sidestep,.67))
	# A foot stays planted during its support window. Local contact distance
	# uses the character's model scale. A tight pivot advances the feet, too.
	var span=Footing.stride_span(run,stoop)
	span=lerpf(Footing.compact_span(m,span),.887,prone)
	if not dead:
		m.step_cycle+=minf(4.28,TAU*(dist+absf(turn)*(.125 if not moving else .02)*(1.-prone))/(1.14*span))
	elif m.fall_start>=0 and m.down>m.old_pose.w:
		m.step_cycle+=Response.last_step(m,m.old_pose.w)

	Inertia.approach(m,pace,not dead and m.hand==0 and not m.vault and m.work_pose<.12)
	Balance.sample(m,pace,turn,not dead and m.hand!=2 and prone<.17 and crouch<.42)
	Balance.expression(s,u,m,i,on_task,ground)
	Stride.sample(u,m,pace,movement,s.tick)
	Response.sample(s,u,m,i,pace,dead)
	Inertia.sample(s,u,m,pace,turn,dead)
	Carry.sample(s,u,m,pace,dead)
	var last_plant=dead and m.fall_travel!=Vector2.ZERO and Response.visible_fall(m,m.down)<.20
	Footing.update(m,pace,turn,movement,span,(not dead or last_plant) and prone<.25 and crouch<.67,u.contact or u.alert>s.tick)
	Footing.brake(m,m.barrier==1 and not on_task and not ground and dist<.34)

static func label(u,m,t=-1):
	if m.down<.994 and (m.lost or m.wounded>0.) and m.collapse==Response.Shape.REACH and Response.limp(m):
		return "失力前扑"
	if m.lost:return "阵亡" if m.down>.994 else Response.LABEL[m.collapse]
	if m.dragged:return "由队友拖行"
	if m.hand==3:return "后退拖行" if m.job_height>.86 else "扶住伤员"
	if m.on_bed:return "担架转运"
	if m.wounded>0. and m.down>=.994 and t>=0 and t<m.blackout_end:return "失去意识"
	if m.wounded>0.:return Response.LABEL[m.collapse] if m.down<.994 else Injury.label(m)
	if m.down>.02:return "起身"
	if m.hand==2:return "抬送伤员" if m.crouch<.08 else "抬放担架"
	if m.work_pose>.27:return "构筑" if m.work_kind==2 else "照护同伴"
	if m.yielding:return "让路"
	if m.vault:return "翻越围墙"
	if m.escape:
		if m.escape.sheltered:return "伏低避爆"
		return "卧倒护头" if m.evade==Reflex.DROP else "躲避手榴弹"
	if m.evade!=Reflex.CLEAR:return Reflex.LABEL[m.evade]
	if m.cast!=null:return "投掷手榴弹"
	if m.refilling:return "掩体后换弹" if m.barrier and m.rise<.53 else "换弹中"
	if m.parapet.sliding:return "贴掩体侧移"
	if m.barrier and t>=0 and t<m.parapet.alternate_until:return "交替警戒"
	if m.barrier and m.parapet.probing:return "低姿探视" if m.rise>Corner.EYE_LINE else "贴掩体抬头"
	if m.barrier and t>=0 and t<m.parapet.pause_until:return "收身等候"
	var step=m.movement.approach
	if step.choice==step.SHIFT:return "换位找射界"
	if step.choice==step.ENTER:
		if step.start<0:return "观察入口"
		return "突入目标区" if u.link.breach else "跟进占位"
	if step.choice==step.COVER and m.movement.called==t:return "请求掩护"
	if m.cover_for>=0 and m.aim_at.is_finite():return "掩护投弹"
	if m.movement.checking and m.movement.called==t and m.settled:return "等候掩护"
	if m.movement.assisting>=0 and m.movement.assisting in [m.mark,m.watching] and t>=0 and t-m.movement.help_tick<19:
		return "接替掩护"
	if m.seat>=0 and not m.settled and m.spread_until<=0:return "赶往掩体"
	if m.bolt>=2 and m.bolt<12 and m.lift>.8:return "拉栓复进"
	if m.action.mode and m.lift>.67 and (m.action.held or m.aim_at.is_finite() or m.kick>.0):
		if m.action.mode==m.action.BOTH and m.wall_step.x>.75:
			return "单膝跪射" if m.action.firing else "单膝跪姿"
		if m.barrier==2 and m.action.mode!=m.action.TREE:return "树侧"+m.action.label()
		return m.action.label()
	if m.spread_until>0 and m.walking.x>.28:return "散开找掩体"
	if m.cue.y>.22:return "示意交接"
	if m.cue.z>.12:return "点头接应"
	if m.edge==Corner.LOOK and m.lift>.76:
		if m.kick>.0:return "墙角探射"
		return "探身掩护" if m.relay_role==Relay.SUPPORT else "探身瞄准"
	if m.edge!=Corner.FREE:return Corner.LABEL[m.edge]
	if m.barrier:
		if m.rise<.43:return "缩回树后" if m.barrier==2 else "伏低隐蔽"
		if m.rise<.98:return "收身避让" if m.rise<m.was_rise else "抬身观察"
		if m.lift>.78:
			if m.barrier==2:return "树侧射击" if m.kick>.0 else "树侧探身"
			if m.kick>.0:return "越过掩体射击"
			return "依托掩护" if m.relay_role==Relay.SUPPORT else "抬身瞄准"
	if m.walking.x>.35 and m.motion.y<.08:
		if m.movement.gait==m.movement.RUSH:return "冲向掩体" if m.seat>=0 else "穿越空地"
		if m.movement.gait==m.movement.LOW_STEP:return "低姿接近"
	if m.seat>=0 and not m.settled and m.walking.x>.2:return "低身靠近掩体"
	if m.relay_role!=Relay.FREE:return Relay.label(m)
	if m.move_style>0 and m.lift>.7 and (m.mark!=-1 or m.watching!=-1):return Stride.NAMES[m.move_style]
	if m.protect>.17 and m.walking.x>.24:return "跛行"
	if m.protect>.22:return "护住伤处"
	if m.motion.y>.025 and absf(m.previous_pose.y-m.motion.y)>.01:
		return "手臂撑地" if m.previous_pose.y>m.motion.y else "屈身卧倒"
	if m.impulse.y>.48 and m.motion.y<.14:return "收步停稳"
	if m.impulse.x>.38 and m.motion.y<.14:return "前倾起步"
	if m.gesture>.46:return "抬手示意"
	if m.accents.y>.24:return "点头回应"
	if m.accents.z>.48 and m.brace<.1:return "侧身避让"
	if m.accents.w>.61 and m.accents.z<.1:return "看向队友"
	if m.pivot and m.settle>.8:return "换脚转身"
	if m.gesture<-.46:return "整理肩带"
	var move=m.walking.x>.35
	if m.motion.y>.78:
		if not move and m.lift>.91 and (m.watching!=-1 or m.mark!=-1):return "卧姿瞄准"
		return "匍匐" if move else "卧姿"
	if m.motion.y>.04:return "卧倒" if m.motion.y>m.previous_pose.y else "撑地起身"
	if m.brace>.1:return "俯身暂避"
	if not move and m.motion.x>.08 and absf(m.motion.x-m.previous_pose.x)>.04:
		return "单膝跪下" if m.motion.x>m.previous_pose.x else "蹬地起身"
	if not move and m.lift>.91 and (m.watching!=-1 or m.mark!=-1):
		return "跪姿瞄准" if m.motion.x>.51 else "站姿瞄准"
	if not move and m.motion.x>.51:return "单膝跪姿"
	if move and m.motion.z>.53:return "低姿移动"
	if absf(m.walking.z)>.57 and move:return "侧步"
	if absf(m.motion.w)>.41:return "转身"
	if move and m.lift<.18 and m.kit<Carry.Roster.BAG:
		var holding=Carry.label(m)
		if not holding.is_empty():return holding
	if move:return "跑步" if m.walking.y>.52 else "行走"
	if m.settled:return "隐蔽"
	return "观察" if u.contact else "待命"
