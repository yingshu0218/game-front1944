extends RefCounted
## A fresh contact breaks the moving formation once. Keep the objective
## and the places already occupied, including an active rescue or relay.
var last_contact=-100
var until=-1
var starts=0
var placed=0
var arrivals=0

func begin(s,u):
	if not u.mission or (u.mission.direct and u.alive<2) or not u.auto or u.kind!=0 or u.waiting or u.retreat>0. or u.dug or u.entrench>0. or u.stance==s.Pose.GROUND:
		until=-1
		return
	if not u.contact and u.shock<=s.tick:return
	var fresh=s.tick-last_contact>37
	last_contact=s.tick
	if not fresh or u.path.is_empty() or u.link.gap<16. or u.order in ["撤回","重整"]:return
	var forward=u.pos.direction_to(u.link.other) if u.link.other.is_finite() else Vector2.from_angle(u.look)
	var across=forward.orthogonal()
	var accepted=[]
	for i in u.people.size():
		var m=u.people[i]
		if m.seat>=0 or not s.Relay.available(m,s.tick) or m.relay_role!=s.Relay.FREE or m.evade!=s.Reflex.CLEAR or m.at.distance_squared_to(u.pos)>88.:continue
		# Someone already stationary and engaged keeps their current pose.
		if m.lift>.68 and m.stride<.16:continue
		var offset=(m.at-u.pos).dot(across)
		var dir=signf(offset) if absf(offset)>.6 else (1. if (i+u.id)%2 else -1.)
		var side=across*dir
		var q=m.at+side*(2.25+.65*float(i%3))
		s.behavior.choose(s,u,m,q,false,Vector2.INF,true)
		if m.seat>=0:
			q=s.behavior.spots[m.seat]
			placed+=1
		else:
			# With no reachable cover use a free, shorter lateral step.
			q=m.at
			for width in [3.4,2.5,1.65]:
				var candidate=m.at+side*width-forward*float(i%2)*.72
				if candidate.distance_squared_to(u.pos)>68. or not s.valid(candidate) or not s.valid(m.at.lerp(candidate,.5)) or not s.sight.clear(m.at,candidate):continue
				if u.mission.contains(u.pos) and not u.mission.contains(candidate):continue
				var busy=false
				for p in accepted:
					if candidate.distance_squared_to(p)<4.8:busy=true
				for peer in u.people:
					if peer!=m and peer.at.distance_squared_to(candidate)<2.15:busy=true
				if not busy:
					q=candidate
					break
		if q.distance_squared_to(m.at)<.15:continue
		m.spread_goal=q
		m.spread_at=s.tick+(i*3+u.id)%4
		m.spread_until=m.spread_at+clampi(ceili(m.at.distance_to(q)*3.4)+5,10,24)
		m.detour.clear()
		s.contact_system.release(m,s.tick+1)
		accepted.append(q)
	if accepted.size()>0:
		starts+=1
		until=s.tick+14
		u.relay.retry_at=maxi(u.relay.retry_at,until)

func moving(s,u,m):
	if m.spread_until<=s.tick:
		m.spread_until=-1
		return false
	if until<0 or not u.mission or not u.auto or u.retreat>0 or m.job or m.hand or m.avoiding() or m.down>.01 or m.yielding or m.hesitate>s.tick or m.stagger_until>s.tick:
		m.spread_until=-1
		return false
	if m.at.distance_squared_to(m.spread_goal)<.18:
		if m.seat>=0 and not m.settled:
			m.settled=true
			s.behavior.count_arrived+=1
			arrivals+=1
		m.spread_until=-1
		return false
	return true
