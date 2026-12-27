extends RefCounted
## A selection contains permanent actor IDs, never roster offsets. Validate
## the whole operation before moving anyone. A group owns only an order,
## an anchor and coordination state; it never spawns replacement actors.
enum { GROUP, SEPARATE, RETURN }
const Org=preload("res://src/roster.gd")

static func available(m):
	return not m.lost and m.wounded<=0. and m.job==0 and not m.hand and not m.vault and not m.on_bed and m.down<.01

static func check(s,team,ids,operation):
	if s.winner>=0 or team not in [0,1]:return "当前无法编组"
	if ids.is_empty():return "请先点选步兵"
	if operation not in [GROUP,SEPARATE,RETURN]:return "无效编组"
	if operation==GROUP and ids.size()>Org.LINE[team].size():
		return "每队最多 %d 人，请减少选择"%Org.LINE[team].size()
	var seen={}
	for id in ids:
		var u=s.contact_system.owners.get(id)
		if not u or u.team!=team or u.kind!=Org.INF or seen.has(id):return "请选择本方步兵"
		seen[id]=true
		if not available(s.contact_system.actors[id]):return "有队员暂时无法行动，请重新选择"
	return ""

static func create(s,team,party):
	var u=s.Unit.new()
	u.team=team
	u.kind=Org.INF
	u.id=s.serial
	s.serial+=1
	u.people=party
	u.lead=s.Coordination.commander(u)
	var first=party[maxi(0,u.lead)]
	var previous=s.contact_system.owners[first.identity]
	u.pos=s.nearest(first.at)
	u.last=u.pos
	u.dest=u.pos
	u.look=first.heading
	u.facing=first.heading
	u.lane=first.home
	u.platoon=previous.platoon
	u.morale=.0
	for m in party:u.morale+=s.contact_system.owners[m.identity].morale/party.size()
	u.alert=previous.alert
	u.shock=previous.shock
	u.last_shot=previous.last_shot
	u.detachment=1
	var used={}
	for other in s.groups[team]:used[other.detachment]=true
	while used.has(u.detachment):u.detachment+=1
	s.groups[team].append(u)
	s.units.append(u)
	return u

static func reset_links(s,u):
	u.element.reset()
	u.orders.clear(u)
	for m in u.people:
		m.sense.regroup()
		m.mind.reset()
	u.relay.reset(u,s.tick,4)
	u.signal_until=-1
	u.speaker=-1
	u.link=s.Coordination.Link.new()
	u.contact_hold=false
	u.spread.until=-1
	u.check_space=0
	u.aiming=0
	u.gather=0
	u.drift=.0
	for m in u.people:
		m.cover_for=-1
		m.cover_mark=-1
		m.cue_peer=-1
		m.cue_role=0
		m.spread_until=-1
		m.field_offset=Vector2.INF
		m.space_after=-1
		s.Relay.clear_member(m)

static func layout(s,u):
	# Only edit desired offsets. Positions and rendered interpolation
	# stay with each actor, even for a party drawn from separate squads.
	u.people.sort_custom(func(a,b):return a.identity<b.identity)
	var size=u.people.size()
	var cols=ceili(size*.5)
	for i in size:
		var m=u.people[i]
		if size==1:m.slot=Vector2.ZERO
		elif not u.detachment:m.slot=m.home_slot
		else:
			var n=cols if i<cols else size-cols
			var x=-1.15 if i<cols else 1.15
			m.slot=Vector2(x if u.team==0 else -x,(i%cols-.5*(n-1))*2.25)
	u.lead=s.Coordination.commander(u)

static func apply(s,team,ids,operation,point=Vector2.INF,defending=false):
	if check(s,team,ids,operation)!="":return []
	if point!=Vector2.INF and (not point.is_finite() or absf(point.x)>s.HALF.x or absf(point.y)>s.HALF.y):return []
	var parties=[]
	var everyone=[]
	var owners=s.contact_system.owners
	for id in ids:
		var m=s.contact_system.actors[id]
		if operation==RETURN and not owners[id].detachment:continue
		if operation==SEPARATE and owners[id].people.size()==1:continue
		everyone.append(m)
		if operation!=GROUP:parties.append([m])
	if everyone.is_empty():return []
	if operation==GROUP:
		var whole=owners[ids[0]]
		if ids.size()==whole.people.size() and everyone.all(func(m):return owners[m.identity]==whole):
			if point.is_finite():s.set_objective([whole],point,team,true,defending)
			return [whole]
		parties.append(everyone.duplicate())
	if s.opening:s.launch_attack()
	var affected=[]
	var result=[]
	var inherited={}
	var reactivated=[]
	for m in everyone:
		var u=owners[m.identity]
		if not affected.has(u):
			affected.append(u)
			reset_links(s,u)
		u.people.erase(m)
		s.behavior.release(m)
		s.Grenades.cancel(m,s.tick)
		s.Stride.reset(m,s.tick)
		s.contact_system.release(m,s.tick+1)
		m.detour.clear()
	# Vacated names may be reused, but a live party must never share a call sign.
	for source in affected:
		if source.detachment and source.people.is_empty():
			s.units.erase(source)
			s.groups[team].erase(source)
	for party in parties:
		var dest
		if operation==RETURN:
			var member=party[0]
			dest=s.groups[team][member.home]
			if dest not in affected:
				reset_links(s,dest)
				if dest.alive==0:reactivated.append(dest)
			dest.people.append(member)
		else:
			dest=create(s,team,party)
			inherited[dest]=owners[party[maxi(0,dest.lead)].identity].mission
		if dest not in result:result.append(dest)
		if dest not in affected:affected.append(dest)
	for u in affected:
		if u.people.is_empty():
			u.path.clear()
			continue
		layout(s,u)
	s.refresh_numbers()
	s.contact_system.prepare(s)
	for u in result:
		if point.is_finite():
			s.set_objective([u],point,team,true,defending)
		elif inherited.has(u) or u in reactivated:
			var order=inherited.get(u,u.mission)
			if u in reactivated:
				u.pos=s.nearest(u.visible_center(1.))
				u.last=u.pos
				s.clear_objective(u)
			if order:s.set_objective([u],order.center,team,order.direct,order.defending)
			else:s.stand_by(u,team)
	return result
