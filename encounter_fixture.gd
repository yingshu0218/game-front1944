extends RefCounted
## Regression fixture only. Both platoons approach from outside the village.
## Keeps coverage of long-range contacts and moving squads on both sides,
## with the same terrain, weapons, orders and simulation as the live map.
const STARTS=[Vector2(72,-18),Vector2(68,0),Vector2(72,18),Vector2(80,0)]
static func crossing(s,seed_value=194407):
	assert(s.units.is_empty())
	s.rng.seed=seed_value
	for team in 2:
		for slot in STARTS.size():
			var pos=STARTS[slot]
			if team==0:pos.x=-pos.x
			var u=s.spawn(team,s.Roster.AID if slot==3 else s.Roster.INF,pos,slot)
			s.groups[team].append(u)
			s.initial[team]+=u.people.size()
	s.refresh_numbers()
	for team in 2:
		s.set_objective(s.groups[team],s.POSTS[0],team)
		s.groups[team][3].decision=0
	s.contact_system.prepare(s)
	s.events.clear()
