extends RefCounted
## Animation only. These four weights are sampled on the soldier's fixed
## clock, even off camera. No targeting, movement or firing state is written.
const Roster=preload("res://src/roster.gd")
const Relay=preload("res://src/squad_relay.gd")
const Reflex=preload("res://src/near_miss.gd")
const Corner=preload("res://src/cover_corner.gd")
enum { PORT, READY, RUSH, TRAIL }
# Animation families, not weapon designations. Both rigs receive this same
# table in Roster.KIT order. Actual grip sockets and operation stay per model.
enum Family { LONG_RIFLE, SHORT_RIFLE, LIGHT_MG, HEAVY_MG, SMG, UNARMED }
const BY_KIT=[
	Family.LONG_RIFLE, Family.LONG_RIFLE, Family.SHORT_RIFLE, Family.SMG,
	Family.LIGHT_MG, Family.HEAVY_MG, Family.SMG, Family.HEAVY_MG, Family.UNARMED
]
const PORT_LABEL=["斜持步枪","收枪快步","双手低托","抱枪前行","贴胸持枪",""]

static func trail_runner(m)->bool:
	# A stable preference follows the person through regrouping. Long
	# rifles can be carried at the balance, automatics need both hands.
	return BY_KIT[m.kit]==Family.LONG_RIFLE and (m.identity*5+3)%11<5

static func approaching(s,m,pace:float)->bool:
	# Read only the destination that movement has already committed to.
	# The lookahead follows speed and stays valid while the last foot lands.
	var point=Vector2.INF
	if not m.settled and m.seat>=0 and m.seat<s.behavior.spots.size():
		point=s.behavior.spots[m.seat]
	elif m.relay_role==Relay.TRAVEL:point=m.relay_point
	elif s.tick<m.spread_until:point=m.spread_goal
	if not point.is_finite():return false
	var reach=clampf(maxf(pace,m.entry_speed)*.62+1.,1.45,3.8)
	return m.at.distance_squared_to(point)<reach*reach and (point-m.at).dot(m.at-m.prev)>=-.02

static func choose(s,u,m,pace:float)->int:
	# A general alarm can change the carry without identifying a target.
	var alert=m.mind.aware(m,s.tick) or (u.contact and u.last_caller<0) or (m.decision.order in [s.Orders.CONTACT,s.Orders.COVER] and m.decision.heard<=s.tick and u.alert>s.tick)
	var target=m.mark>=0 or m.watching>=0 or m.tracking_step
	var close=m.movement.approach
	var entering=close.choice==close.ENTER and close.start>=0
	var danger=m.evade in [Reflex.TUCK,Reflex.SEEK] or m.pressure.value>=s.Suppression.ALERT
	var crossing=m.spread_until>s.tick or m.relay_role==Relay.TRAVEL or (m.seat>=0 and not m.settled)
	var tight=m.passing>.23 or m.parapet.sliding or m.edge!=Corner.FREE
	# Protect the muzzle while squeezing through a gap or changing cover.
	# Once there is room, approach the last steps with the weapon forward.
	if tight or danger:return RUSH
	if s.opening and u.kind==Roster.INF and m.movement.gait==m.movement.LOW_STEP:
		# The leading file scouts ahead. The others bring the muzzle down
		# into a ready carry at different points as the files fan out.
		if m.decision.gun:return PORT
		if m.decision.scout or m.number==u.lead:return READY
		if s.opening.remaining<4.+8.*m.decision.initiative:return READY
		return PORT if trail_runner(m) else RUSH
	if entering or ((alert or crossing) and (approaching(s,m,pace) or (m.impulse.y>.45 and pace<2.1))):return READY
	if crossing and pace>2.65:return RUSH
	if target or m.relay_role==Relay.SUPPORT:return READY
	if m.carry_choice==READY and s.tick<m.carry_until:return READY
	if m.carry_choice==RUSH and s.tick<m.carry_until and pace>1.55:return RUSH
	if alert or crossing:
		return RUSH if pace>3.64 or m.motion.z>.53 else READY
	if m.motion.z>.43 or m.motion.x>.28:return RUSH
	if trail_runner(m) and m.load_pose.w>.63 and absf(m.impulse.z)<.44 and absf(m.walking.z)<.39:
		if pace>(1.31 if m.carry_choice==TRAIL else 1.67):return TRAIL
	return PORT

static func sample(s,u,m,pace:float,dead:bool):
	m.previous_hold=m.weapon_hold
	var occupied=dead or BY_KIT[m.kit]==Family.UNARMED or m.hand!=0 or m.work_pose>.02 or m.vault!=null
	occupied=occupied or m.cast!=null or m.threw+s.Grenades.RECOVER>s.tick or m.bolt>=0 or m.refilling
	occupied=occupied or m.gesture!=.0 or m.cue.y>.0 or m.guard>.01 or m.brace>.04
	if occupied or m.motion.y>.03 or m.at.distance_squared_to(m.prev)>.49:
		m.carry_choice=-1
		m.carry_until=-1
		# During a braking dip keep both grips until the soldier needs
		# a hand on the ground. Never delay a vault, wound or reload.
		if not occupied and m.motion.y>.03 and m.motion.y<.34 and m.impulse.y>.28 and m.entry_speed>2.1:
			m.weapon_hold=m.previous_hold*.74
		else:m.weapon_hold=Vector4.ZERO
		return
	var desired=Vector4.ZERO
	var braking=m.impulse.y>.22 and (u.contact or m.mark>=0 or m.watching>=0)
	if pace>.21 or braking:
		var state=choose(s,u,m,pace)
		if state!=m.carry_choice:
			m.carry_choice=state
			m.carry_until=s.tick+3
		desired[state]=1. if braking else smoothstep(.2,1.15,pace)
	elif m.walking.x<.1:
		m.carry_choice=-1
		m.carry_until=-1
	# Keep the old grip across a single collision correction. Ease the
	# supporting hand back first if a fresh threat breaks a trail carry.
	var factor=.46 if pace>.21 or braking else .31
	if m.weapon_hold.w>.01 and desired.w==.0:factor=.38
	m.weapon_hold=m.weapon_hold.lerp(desired,factor)
	if m.weapon_hold.distance_squared_to(desired)<.00016:m.weapon_hold=desired

static func label(m)->String:
	if m.weapon_hold.w>.58:return "单手提枪"
	if m.weapon_hold.z>.58:return "收枪跃进" if m.walking.y>.3 else "收枪通过"
	if m.weapon_hold.y>.58:return "持枪警戒"
	if m.weapon_hold.x>.58:return PORT_LABEL[BY_KIT[m.kit]]
	return ""
