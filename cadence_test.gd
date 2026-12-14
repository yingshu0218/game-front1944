extends SceneTree
const Match=preload("res://src/simulation.gd")
var s
var a
var b
var one
var two
func fixture(distance=75.,kind=0):
	s=Match.new()
	s.start(1,300,0,3193)
	s.units.clear()
	for v in s.fleet.cars:
		if v.kind>=2:s.fleet.armor.take_out(s,v,true)
		v.auto=false
	a=s.spawn(0,kind,Vector2(-40.,-95.),1)
	b=s.spawn(1,2,Vector2(-40.+distance,-95.),1)
	for u in s.units:
		u.auto=false
		for i in u.people.size():
			var m=u.people[i]
			m.at=u.pos
			m.prev=m.at
			m.slot=Vector2.ZERO
			m.lost=i!=0
			m.next_scan=0
	one=a.people[0]
	two=b.people[0]
	s.refresh_numbers()

func travel(u,p):
	u.pos=p
	u.dest=p
	for m in u.people:m.at=p

func advance(n):
	for i in n:s.step()

const C=Match.Contact
const R=Match.Roster

func begin_series(k):
	fixture(32.)
	one.kit=k
	one.recheck=100
	two.hp=20.
	for i in 18:
		s.step()
		if one.fired==s.tick:break
	assert(one.fired==s.tick and one.series_step==1 and one.kick==1.)
	assert(one.sequence_left==C.TRAIN[k]-1)
	assert(one.mark==b.id*R.BLOCK)
	assert(one.last_span>=C.PERSONAL_SPACE)

func _initialize():
	for k in [R.US_COMPACT,R.COMPACT,R.SUPPORT,R.US_SUPPORT,R.AUTO]:
		begin_series(k)
		var first=s.tick
		var goal=one.mark
		var pulses=0
		for i in range(C.TRAIN[k]*C.spacing(k)):
			if i>0:s.step()
			var expected=(s.tick-first)%C.spacing(k)==0
			var played=0
			for ev in s.events:
				if ev[0]!="shot":continue
				played+=1
				pulses+=1
				assert(ev[7]==k and ev[8]==pulses and ev[6]==s.tick)
				assert(ev[9]==a.id*R.BLOCK and ev[10]==goal)
				assert(one.series_step==pulses and one.kick==1.)
			s.events.clear()
			assert(played==int(expected))
			if not expected:assert(one.kick==0.)
		assert(pulses==C.TRAIN[k] and one.sequence_left==0 and one.exchanges==pulses)
		assert(s.contact_system.actions[0][k]==pulses and s.contact_system.hits[0]==one.successes)
		for cancel in 5:
			begin_series(k)
			s.events.clear()
			match cancel:
				0:s.sight.add(Rect2(-22.,-97.,2.,4.))
				1:s.apply_pressure(a,one,.66,false,.45,true)
				2:s.move([a],Vector2(-55.,-95.))
				3:travel(b,Vector2(-37.,-95.))
				4:two.wounded=16.
			advance(6)
			assert(one.exchanges==1 and one.sequence_left==0)
			for ev in s.events:assert(ev[0]!="shot")
	print("PASS all five continuous animations and counts, cancellation on obstruction, interruption, movement, proximity or unavailability")
	for k in [R.SEMI,R.LONG]:
		assert(C.is_rifle(k) and C.TRAIN[k]==1)
		fixture(34.)
		s.apply_pressure(a,one,C.effect(k,.82,.08),false,.42,true)
		assert(one.hp>0. and one.hp<.48 and one.stagger_until>s.tick and one.dip_until>s.tick)
		advance(6)
		assert(one.exchanges==0 and one.mark==C.NONE)
		fixture(34.)
		s.apply_pressure(a,one,C.effect(k,.93,.92),false,.42,true)
		assert(one.hp==0. and (one.wounded>0. or one.lost))
	fixture(4.)
	advance(33)
	assert(one.exchanges==0 and two.hp==1.)
	print("PASS impact, stagger, knockdown and minimum interaction distance")
	quit()
