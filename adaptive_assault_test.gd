extends SceneTree
## Headless terrain fixture. No scenario IDs, garrison sectors, special
## cover types or attack waypoints are supplied to the decision code.
const S=preload("res://src/simulation.gd")
const Command=S.Assault.Command
const GOAL=Vector2(34,30)

class Ground:
	const TITLE="试验地"
	const TARGET="区域"
	const SECTIONS=[]
	const ATTACK=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
	var trees=[]
	func ground(_p):return .0
	func terrain():
		return {"buildings":[],"turns":{},"trees":trees,"shelter":[]}

func fixture(axis:Vector2,team:int,sides:Array,gun_index:int,live=false):
	var ground=Ground.new()
	var right=Vector2(-axis.y,axis.x)
	for side in sides:
		for d in [-54.,-42.,-30.,-18.,-6.,6.]:
			ground.trees.append(GOAL+axis*d+right*side*29.)
		ground.trees.append(GOAL+axis*7.+right*side*19.)
	var s=S.new(815,ground)
	s.rng.seed=89517
	for i in 3:
		var u=s.spawn(team,S.Roster.INF,GOAL-axis*66.+right*(i-1)*16.,(i+1)%3)
		s.groups[team].append(u)
		for m in u.people:
			if S.Assault.gun(s,m):
				var kit=S.Roster.SUPPORT if team else S.Roster.US_SUPPORT
				S.Gear.equip(m,kit if i==gun_index else (S.Roster.LONG if team else S.Roster.AUTO))
	if live:
		var enemy=s.spawn(1-team,S.Roster.INF,GOAL,0)
		s.groups[1-team].append(enemy)
		assert(s.set_objective([enemy],GOAL,1-team,false,true)==1)
	s.refresh_numbers()
	s.initial=s.troops.duplicate()
	s.contact_system.prepare(s)
	var units=s.groups[team]
	assert(s.set_objective([units[2],units[0],units[1]],GOAL,team)==3)
	for i in 3:
		var u=units[i]
		var order=u.mission
		assert(order.post<0 and not order.direct and not order.defending)
		assert(order.command.forward.dot(axis)>.99)
		assert(order.command.guard==(i==gun_index))
		assert(not u.path.is_empty() and u.path[-1]==u.dest and order.contains(u.dest))
		for p in u.path:assert(s.valid(p))
		if order.wing:
			assert(order.wing in sides and order.command.bends.size()>1)
			for p in order.command.bends:
				assert((p-GOAL).dot(right)*order.wing>0.)
				assert(s.behavior.spots.has(p))
	return s

func rotation():
	for side in [0,1]:
		for axis in [Vector2.LEFT,Vector2.DOWN,Vector2.UP,Vector2.RIGHT,Vector2(1.,1.).normalized()]:
			var s=fixture(axis,side,[-1,1],1)
			var peers=s.groups[side]
			assert(peers[0].mission.wing==-1 and peers[2].mission.wing==1)
			var right=peers[0].mission.command.right
			var u=peers[0]
			assert(not s.Assault.corridor(u,u.pos+right*9.))
			assert(s.Assault.corridor(u,u.pos-right*9.))
			# An order marker or one casualty cannot trigger reinforcement.
			u.pos=GOAL
			assert(Command.foothold(s,u)==0)
			var a=u.people[0]
			var b=u.people[1]
			a.at=GOAL+axis*7.-right*19.
			b.at=a.at+axis*2.
			a.seat=0
			a.settled=true
			b.wounded=1.
			assert(Command.foothold(s,u)==0)
			b.wounded=0.
			assert(Command.foothold(s,u)==-1)
			S.Coordination.survey(s)
			Command.coordinate(s,peers)
			assert(peers[1].mission.command.opening==-1 and peers[2].mission.command.opening==-1)
			assert(peers[1].mission.command.follow==-1,"No relief route "+str(axis)+" for team "+str(side))
	print("Two factions, rotated and diagonal attacks, off-post reinforcement PASS")

func obstacles():
	for side in [-1,1]:
		var one=fixture(Vector2.UP,0,[side],1)
		assert(one.groups[0][1+side].mission.wing==side)
		assert(one.groups[0][1-side].mission.wing==0)
	var bare=fixture(Vector2.LEFT,1,[],1)
	for u in bare.groups[1]:assert(u.mission.wing==0 and u.mission.command.bends.is_empty())
	var s=fixture(Vector2.RIGHT,0,[-1,1],1)
	var peers=s.groups[0]
	var wing=peers[0]
	var cut=s.cell(wing.path[wing.path.size()/2])
	s.grid.set_point_solid(cut,true)
	s.tick=60
	S.Coordination.survey(s)
	Command.coordinate(s,peers)
	assert(wing.mission.needs_route)
	wing.mission.plan(s,wing)
	assert(wing.mission.wing==0 and not wing.path.is_empty())
	for p in wing.path:assert(s.cell(p)!=cut)
	assert(s.set_objective([wing],Vector2(26,40),0,true)==1)
	assert(not Command.valid(s,wing) and not wing.mission.wing and wing.dest==Vector2(26,40))
	assert(s.set_objective([wing],GOAL,0,false,true)==1)
	assert(wing.mission.defending and not Command.valid(s,wing))
	print("One open side, bare ground, blocked route and player override PASS")

func weapons():
	var s=fixture(Vector2.RIGHT,0,[-1,1],0)
	var peers=s.groups[0]
	var guard=peers[0]
	for m in guard.people:
		if S.Assault.gun(s,m):m.wounded=1.
	s.refresh_numbers()
	s.tick=63
	S.Coordination.survey(s)
	Command.coordinate(s,peers)
	assert(not guard.mission.command.guard)
	assert(peers[1].mission.command.guard!=peers[2].mission.command.guard)
	print("Redistribution after loss of attached gun PASS")

func isolated():
	var s=fixture(Vector2.UP,1,[1],1)
	var peers=s.groups[1]
	var solo=peers[1]
	# Two player overrides leave a single squad facing the obstacle.
	assert(s.set_objective([peers[0]],GOAL,1,false,true)==1)
	assert(s.set_objective([peers[2]],GOAL,1,true)==1)
	s.tick=70
	solo.link.blocked=true
	solo.link.blocked_at=1
	Command.coordinate(s,peers)
	assert(not solo.mission.command.guard and solo.mission.wing==1)
	assert(peers[0].mission.defending and peers[2].mission.direct)
	assert(not peers[0].mission.wing and not peers[2].mission.wing)
	var cmd=solo.mission.command
	cmd.answer(s,solo,peers[0],-1)
	s.tick+=Command.REPORT_LIFE+1
	cmd.answer(s,solo,peers[2],1)
	Command.coordinate(s,peers)
	assert(not cmd.opening)
	print("Single squad reconsiders a stalled route. Manual orders and reports PASS")

func live_contact():
	var s=fixture(Vector2.UP,1,[-1,1],1,true)
	var advance=0
	var shots=0
	var shelter=0
	var transfer=0
	for i in 180:
		s.step()
		for u in s.groups[1]:
			for m in u.people:
				if m.relay_role==S.Relay.TRAVEL and m.at.distance_to(m.prev)>.04:advance+=1
				if m.seat>=0 and m.settled:shelter+=1
				if m.fired==s.tick and m.kit==S.Roster.SUPPORT:shots+=1
		s.events.clear()
	for u in s.groups[1]:transfer+=u.relay.handoffs
	print("Non-post automatic fight. Moving samples ",advance," MG 42 firing steps ",shots," sheltered samples ",shelter," handoffs ",transfer)
	assert(advance>0 and shots>0 and shelter>0)
	print("New terrain automatic contact PASS")

func _initialize():
	rotation()
	obstacles()
	weapons()
	isolated()
	live_contact()
	quit()
