extends RefCounted
## A short, individual interruption of the current order. Only live,
## locally perceptible objects are sampled. Do not follow a thrower's aim.
var actor:int
var born:int
var go:int
var cover_at:int
var low:bool
var sheltered:bool
var goal:Vector2

static func exposed(s,g,m)->float:
	var d=m.at.distance_squared_to(g.flat())
	if d>42. or g.position.y>s.field_level(g.flat())+1.75:return .0
	var through=s.grenades.transmission(s,g,m)
	if through==.0:return .0
	return through*(1.-d/55.)

# Keep a chosen exit through the bounce. Reconsider if a different danger
# cuts across it, or if the object comes around the end of our wall.
static func danger(s,m):
	var best=null
	var priority=.0
	for g in s.grenades.live:
		if not g.warned:continue
		var weight=exposed(s,g,m)
		if m.escape and m.escape.born==g.born and m.escape.actor==g.actor:weight*=1.24
		if weight>priority:
			best=g
			priority=weight
	return best

static func route(s,u,m,g,low:bool)->Vector2:
	if u.dug or not u.auto or (u.mission and u.mission.direct and u.alive<=1):return m.at
	var limited=u.mission and u.mission.restrict_position(u,m)
	# Use the observed short drift on the ground, clipped at cover.
	# Neither the final impact point nor the intended target is known.
	var risk=g.flat()
	var drift=Vector2(g.velocity.x,g.velocity.z).limit_length(6.)*.29
	var ahead=g.position+Vector3(drift.x,.0,drift.y)
	if s.grenades.obstruction(g.position,ahead)==null:risk+=drift
	var away=risk.direction_to(m.at)
	if away==Vector2.ZERO:away=-Vector2.from_angle(m.heading)
	var preferred=-1. if m.identity%2 else 1.
	var length=1.12 if low else 2.92
	var best=m.at
	var score=.0
	var from=Vector3(m.at.x,s.field_level(m.at)+.48,m.at.y)
	var gap=m.at.distance_to(risk)
	for i in 9:
		var side=preferred if i%2 else -preferred
		var dir=away.rotated(.39*ceili(i*.5)*side)
		for scale in [1.,.57]:
			var p=m.at+dir*length*scale
			if limited and not u.mission.contains(p):continue
			if not s.valid(p) or not s.valid(m.at.lerp(p,.5)):continue
			# Test actual wall and post geometry as well as the navigation grid.
			var end=Vector3(p.x,s.field_level(p)+.48,p.y)
			if s.grenades.obstruction(from,end)!=null:continue
			if m.rival_pos.is_finite() and s.Coordination.limit_step(s,u,m,p).distance_squared_to(p)>.04:continue
			var room=s.spacing.room(u.team,m.identity,p)
			if room<1.44:continue
			# Yield once when choosing the endpoint, not on alternating
			# steps during the dive. Active carriers retain their task.
			var safe=true
			for lane in s.relief.lanes:
				if p.distance_squared_to(s.Relief.lane_axis(lane,p))<2.43:
					safe=false
					break
			if not safe:continue
			for other in s.grenades.live:
				if other==g or not other.warned or exposed(s,other,m)<=.0:continue
				if p.distance_to(other.flat())+.19<m.at.distance_to(other.flat()):
					safe=false
					break
			if not safe:continue
			var gain=p.distance_to(risk)-gap
			var screen=s.grenades.obstruction(g.position,end)
			if screen and screen[2]!=s.Grenades.LEAVES:gain+=2.05
			var value=gain+.063*minf(10.,room)-.19*absf(dir.angle_to(away))
			if value>score:
				score=value
				best=p
	return best

static func begin(s,u,m,g,shield:bool):
	var t=s.tick
	var a=new()
	a.born=g.born
	a.actor=g.actor
	a.low=m.motion.y>.46 or u.stance==s.Pose.GROUND
	a.sheltered=shield
	a.go=t+(m.identity*7+u.id+g.born)%3
	a.cover_at=a.go+(2 if a.low else 3+m.identity%2)
	# No active burst, delayed throw or travelling relay can overlap the
	# response. No ammunition is spent before a successful release.
	s.Grenades.cancel(m,t)
	s.contact_system.release(m,t+2)
	s.Relay.clear_member(m)
	m.on_route=false
	m.tracking_step=false
	m.beat_until=-1
	m.move_style=0
	m.shift_goal=Vector2.INF
	m.coast_ticks=0
	m.detour.clear()
	m.spread_until=-1
	m.shoulder_until=-1
	m.escape=a
	m.evade_side=-1. if Vector2.from_angle(m.heading).cross(g.flat()-m.at)>0. else 1.
	m.flinch=maxf(m.flinch,.65)
	s.reflex.start(m,s.Reflex.DUCK,t,g.due-t+3+m.identity%4)
	a.goal=m.at if shield else route(s,u,m,g,a.low)
	if a.goal==m.at:a.cover_at=t
	if not shield and m.seat>=0:s.behavior.release(m)
	m.hide_until=maxi(m.hide_until,m.evade_until)
	if m.seat>=0:m.seat_until=maxi(m.seat_until,m.evade_until+12)
	else:s.spacing.claim(u.team,m.identity,a.goal)

static func update(s,u,m)->bool:
	var g=danger(s,m)
	var a=m.escape
	if g:
		var shield=s.grenades.transmission(s,g,m)<.5
		var crosses=a and a.goal.distance_to(g.flat())+.19<m.at.distance_to(g.flat())
		if not a or (a.sheltered and not shield) or (crosses and (a.actor!=g.actor or a.born!=g.born)):
			begin(s,u,m,g,shield)
			a=m.escape
		m.evade_until=maxi(m.evade_until,g.due+3)
		# A ricochet can cut off a route. Stop low instead of pivoting
		# back and forth every frame while tracking the moving object.
		if a.goal.distance_to(g.flat())+.19<m.at.distance_to(g.flat()):
			a.goal=m.at
			a.cover_at=s.tick
	if not a:return false
	m.near_peak=.0
	m.near_load=maxf(.0,m.near_load-.12)
	if s.tick>=m.evade_until:
		m.escape=null
		m.evade=s.Reflex.CLEAR
		m.evade_next=s.tick+6
		m.recheck=s.tick
		if not a.sheltered:m.dip_until=maxi(m.dip_until,s.tick+6)
		return false
	if not a.sheltered and (a.low or s.tick>=a.cover_at or s.tick>=a.go and m.at.distance_squared_to(a.goal)<.12):
		m.evade=s.Reflex.DROP
	return true

func destination(s,m)->Vector2:
	if sheltered or s.tick<go or s.tick>=cover_at+4:return m.at
	return goal
