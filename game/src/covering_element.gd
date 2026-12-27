extends RefCounted
## The same people may be offered runs by several independent decisions.
## Count reservations when they are made, including delayed departures.
## Keep IDs only. Nothing here discovers or passes on a target.
var active=false
var movers={}
var guards={}
var braced={}
var landed={}
var capacity=0
var departures=0
var backed_runs=0
var shelter_runs=0
var takeovers=0
var screened={}

func reset():
	active=false
	movers.clear()
	guards.clear()
	screened.clear()
	braced.clear()
	landed.clear()

func engaged(s,u)->bool:
	return u.alive>=3 and u.stance==s.Pose.FREE and s.Default.attacking(u) and not u.link.breach and not u.mission.catch_up and s.Default.engaged(s,u)

func eligible(s,u,m)->bool:
	return active and m.preference==s.Pose.FREE and not (m.job or m.hand or m.escape or m.vault or m.yielding or m.helping) and (s.Default.warned(s,u,m) or s.tick-m.movement.alerted<14)

func prepare(s,u):
	if not engaged(s,u):
		if active:reset()
		return
	active=true
	capacity=clampi(u.alive/3,1,4)
	screened.clear()
	var running={}
	var candidates=[]
	for m in u.people:
		if not s.Coordination.standing(m) or m.job or m.hand:continue
		# A runner's place is occupied through his entire leg, including
		# corners, reserved cover and the last steps after a handoff.
		var travelling=m.spread_until>s.tick or s.Default.seeking(m) or m.relay_role==s.Relay.TRAVEL
		if travelling or (movers.get(m.identity,-1)>s.tick and not m.settled and m.at.distance_squared_to(m.prev)>.01):
			running[m.identity]=s.tick+2 if travelling else movers[m.identity]
			continue
		if movers.has(m.identity):
			# Give the new position time to acquire a target before
			# another movement request can pull its occupant away.
			landed[m.identity]=s.tick+9+m.number%5
			if not m.settled:braced[m.identity]=s.tick+12+m.number%7
		if not eligible(s,u,m) or m.pressure.pinned or m.refill_left or not m.ammo or m.cast or m.avoiding():continue
		var score=s.Relay.fire_value(s,m)
		if m.decision.gun:score+=5.
		if s.Default.covered(s,m):
			score+=7.
			if landed.get(m.identity,-1)>s.tick:score+=4.
		if m.fired>=s.tick-9:score+=4.
		if guards.has(m.identity):score+=2.
		if m.rival>=0:score+=1.5
		if m.relay_role==s.Relay.WAIT:score-=3.
		candidates.append([score,m.identity])
	movers=running
	var prior=guards
	guards={}
	candidates.sort_custom(func(a,b):return a[0]>b[0] if a[0]!=b[0] else a[1]<b[1])
	for i in mini(candidates.size(),clampi(u.alive/4,1,3)):
		var id=candidates[i][1]
		if not prior.is_empty() and not prior.has(id):takeovers+=1
		guards[id]=true
	# Men about to move can take a knee briefly and shoot. An actor
	# already prone stays down until his own run actually begins.
	var waiting=0
	for item in candidates:
		var id=item[1]
		var m=s.contact_system.actors.get(id)
		if not m or m.seat>=0 or m.motion.y>.24 or m.decision.gun or m.pressure.value>=s.Suppression.ALERT:continue
		if not braced.has(id):braced[id]=s.tick+12+roundi(12.*m.decision.initiative)
		if not guards.has(id):waiting+=1
		if waiting>=2:break

func kneeling(s,m)->bool:
	return active and braced.get(m.identity,-1)>s.tick and not movers.has(m.identity) and m.seat<0 and not m.avoiding() and m.motion.y<.31 and not m.pressure.pinned and m.pressure.value<s.Suppression.ALERT and m.near_peak<.6 and m.hide_until<=s.tick

# A guard can take a nearer firing position. He cannot leave a real
# parapet for an open lane just because his formation marker moved.
func posted(s,u,m)->bool:
	return eligible(s,u,m) and guards.has(m.identity) and m.settled and m.seat>=0 and m.at.distance_squared_to(u.pos)<s.behavior.KEEP_COVER**2

func supported(s,u,m)->bool:
	if screened.has(m.identity):return screened[m.identity]
	var focus=s.behavior.cover_focus(s,u,m)
	var ok=false
	if focus.is_finite():
		for buddy in u.people:
			if buddy==m or movers.has(buddy.identity) or buddy.pressure.pinned:continue
			if buddy.fired<s.tick-10 or not s.Coordination.standing(buddy):continue
			if buddy.movement.backs(s,u,buddy,focus):
				# Pin the actual shooter to this handoff for the rest of
				# the turn, even if his update comes after the runner.
				guards[buddy.identity]=true
				ok=true
				break
		if not ok and s.support:ok=s.support.covers(s,u.team,m.at,focus)
		if not ok and u.link.covered_by>=0:
			for ally in s.groups[u.team]:
				if ally.id!=u.link.covered_by or ally.link.covering!=u.id or not ally.link.hold:continue
				for buddy in ally.people:
					if buddy.fired>=s.tick-10 and buddy.movement.backs(s,ally,buddy,focus):
						ok=true
						break
	screened[m.identity]=ok
	return ok

func room(s,u,m)->bool:
	if not eligible(s,u,m) or movers.has(m.identity):return true
	return not posted(s,u,m) and movers.size()<capacity and (not m.settled or landed.get(m.identity,-1)<=s.tick)

# Reserve an actual post or one exposed bound. The first pair can
# break to nearby shelter before anyone has a clear shot. In open
# ground a new bound waits for real fire in the soldier's own sector.
func depart(s,u,m,shelter:bool,emergency=false)->bool:
	if not eligible(s,u,m) or movers.has(m.identity):return true
	if not room(s,u,m):return false
	var guard=guards.has(m.identity)
	if guard and (not shelter or m.settled or s.Relay.in_burst(s,m) or m.fired>=s.tick-5):return false
	var cover=supported(s,u,m)
	if not cover:
		if not shelter and not emergency:return false
		if movers.size()>=mini(2,capacity):return false
	if not shelter and not emergency and (m.decision.gun or m.pressure.pinned):return false
	movers[m.identity]=s.tick+4
	departures+=1
	if shelter:shelter_runs+=1
	elif cover:backed_runs+=1
	return true
