extends SceneTree
const Sim=preload("res://src/simulation.gd")
const R=Sim.Relay

# Production starts only. No special paths, scripted orders or camera logic.
func run(mode:int,count:int,seed0:int,duration:int):
	var s=Sim.new()
	s.start(mode,count,0,seed0)
	s.editing=false
	var moved={}
	var planted={}
	var took_over={}
	var left_post={}
	var handoffs={}
	var changes=[0,0]
	var overlap=[0,0]
	var shots=0
	var mobile=0
	var by_id={}
	var staggered=0
	for t in duration:
		s.step()
		by_id.clear()
		for u in s.units:
			by_id[u.id]=u
			var r=u.relay
			var n=r.handoffs-handoffs.get(u.id,0)
			assert(n==0 or n==1)
			changes[u.team]+=n
			handoffs[u.id]=r.handoffs
			if not r.active:continue
			assert(not u.aboard and not u.waiting and u.kind!=Sim.Roster.AID)
			var stepping=false
			var holding=false
			var supporting=0
			var incoming=0
			var leaving=false
			for m in u.people:
				if m.relay_role==R.FREE:continue
				assert(R.available(m,s.tick))
				var displacement=m.at.distance_squared_to(m.prev)
				if m.relay_role==R.SUPPORT:
					supporting+=1
					assert(m.relay_side!=r.moving_side)
					if displacement<.0016 and R.ready(m):
						planted[m]=true
						if moved.has(m):took_over[m]=true
						if m.fired==s.tick:holding=true
				else:
					assert(m.relay_side==r.moving_side)
					incoming+=1
					if m.relay_role in [R.WAIT,R.TRAVEL]:assert(m.fired!=s.tick)
					if m.relay_role==R.TRAVEL:
						if m.relay_depart>s.tick:leaving=true
						elif displacement>.004225:
							stepping=true
							moved[m]=true
							if planted.has(m):left_post[m]=true
			assert(supporting==r.support_count and incoming==r.forward_count)
			assert(supporting>0 and incoming>0 and r.settled_count<=incoming)
			if holding and stepping:overlap[u.team]+=1
			if stepping and leaving:staggered+=1
		# Include events even if the actor was incapacitated later this tick.
		var rolling={}
		for event in s.events:
			if event[0]!="shot":continue
			var tag=int(event[9])
			var parent=by_id[tag/Sim.Roster.BLOCK]
			var actor=parent.people[tag%Sim.Roster.BLOCK]
			shots+=1
			if actor.at.distance_squared_to(actor.prev)>.004225:
				assert(not rolling.has(parent))
				rolling[parent]=true
				mobile+=1
		s.events.clear()
	print("Mode ",mode," ",count," actors ",s.tick," ticks, handoffs ",changes," supporting while others move ",overlap," movers taking over ",took_over.size()," holders moving ",left_post.size()," moving events ",mobile,"/",shots," staggered ",staggered)
	assert(changes.min()>5 and overlap.min()>10 and staggered>10)
	assert(took_over.size()>15 and left_post.size()>15)
	assert(shots>50 and mobile*4<shots)

func interrupts():
	var s=Sim.new()
	s.start(Sim.FIELD,500,0,194407)
	var u=s.units[1]
	for i in 130:
		s.step()
		s.events.clear()
		if u.relay.started:break
	assert(u.relay.active)
	# Losing a whole group cannot count as a successful handoff.
	var before=u.relay.handoffs
	for m in u.people:
		if m.relay_role==R.SUPPORT:m.hesitate=s.tick+6
	u.relay.finish(u,s.tick)
	assert(not u.relay.active and u.relay.handoffs==before)
	for i in 56:
		s.step()
		s.events.clear()
		if u.relay.started:break
	assert(u.relay.active)
	# A blocked group may retry but cannot transfer on a timer.
	u.relay.since=s.tick-50
	u.relay.remaining=1.
	var timeouts=u.relay.escapes
	before=u.relay.handoffs
	u.relay.update(s,u,false)
	assert(not u.relay.active and u.relay.escapes==timeouts+1 and before==u.relay.handoffs)
	for i in 69:
		s.step()
		s.events.clear()
		if u.relay.started:break
	assert(u.relay.active)
	s.command([u],"hold")
	assert(not u.relay.active and u.path.is_empty())
	for m in u.people:assert(m.relay_role==R.FREE and m.relay_side==-1 and not m.relay_point.is_finite())
	print("Loss, blocked destination, regroup and hold PASS")

func _initialize():
	interrupts()
	run(Sim.FIELD,500,194407,230)
	run(Sim.BASE,300,194407,310)
	run(Sim.LAB,400,442,245)
	print("Squad cooperation PASS")
	quit()
