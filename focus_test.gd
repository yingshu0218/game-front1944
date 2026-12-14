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
	two.hp=20.
	# Isolate stationary animation. A separate test below lets the actor change spots.
	one.recheck=100
	for i in 18:
		s.step()
		if one.fired==s.tick:break
	assert(one.fired==s.tick and one.series_step==1 and one.kick==1.)
	assert(one.sequence_left==C.TRAIN[k]-1)
	assert(one.mark==b.id*R.BLOCK)
	assert(one.last_span>=C.PERSONAL_SPACE)


const Ranks=preload("res://src/ranks.gd")
func waiting_for_next():
	begin_series(R.SEMI)
	advance(5)
	assert(one.mark==C.NONE and one.watching==b.id*R.BLOCK and one.lift==1.)
	assert(one.rest>s.tick+2)
	s.events.clear()

func _initialize():
	assert(C.CYCLE[R.SEMI]+C.JITTER[R.SEMI]<C.CYCLE[R.LONG]-C.JITTER[R.LONG])
	for k in R.BAG:
		begin_series(k)
		var focus=one.mark
		# The final event must finish its animation before the next cycle.
		var second=maxi(one.rest,s.tick+C.spacing(k)*(C.TRAIN[k]-1)+4)
		var poses=0
		while s.tick<second:
			var start=one.fired
			s.events.clear()
			s.step()
			assert(one.old_lift>.97 and one.lift>.97 and one.gesture==0.)
			assert(one.mark==focus or one.watching==focus)
			assert(one.aim_at.is_equal_approx(two.at))
			assert(one.old_heading==one.heading or absf(angle_difference(one.old_heading,one.heading))<.2)
			if one.watching!=C.NONE:
				assert(one.mark==C.NONE and one.sequence_left==0 and one.fired==start)
				poses+=1
				for e in s.events:assert(e[0]!="shot")
			if one.fired==s.tick:
				assert(Ranks.response_phase(one,s.tick,.0)>Ranks.response_phase(one,s.tick,.6))
		assert(one.fired==second and one.series_step==1 and one.exchanges==C.TRAIN[k]+1)
		assert(poses>0 or C.TRAIN[k]>1)
	print("PASS all 8 animation profiles maintain focus across quiet frames. No extra entry delay or duplicate events.")
	waiting_for_next()
	one.recheck=s.tick
	advance(2)
	assert(one.seat>=0 and one.stride>0. and one.watching==C.NONE)
	for kind in 6:
		waiting_for_next()
		var before=one.exchanges
		match kind:
			0:s.sight.add(Rect2(-22.,-97.,2.,4.))
			1:s.apply_pressure(a,one,.66,false,.45,true)
			2:s.move([a],Vector2(-55.,-95.))
			3:travel(b,Vector2(-37.,-95.))
			4:
				# Keep the world clock running after the original actor leaves.
				var peer=s.spawn(1,R.AID,Vector2(103.,-85.),0)
				peer.auto=false
				two.wounded=16.
				s.refresh_numbers()
			5:s.command([a],"dig")
		s.step()
		assert(one.watching==C.NONE and one.mark==C.NONE and one.lift<1.)
		advance(7)
		assert(one.exchanges==before and not one.aim_at.is_finite() and one.lift==0.)
		for ev in s.events:assert(ev[0]!="shot")
	print("PASS focus ends on obstruction, injury, movement, proximity, unavailable actor or task")
	for i in 16:
		var mesh=load("res://assets/company/prop_%d.res"%i)
		var arrays=mesh.surface_get_arrays(0)
		var flashes=0
		for j in arrays[Mesh.ARRAY_VERTEX].size():
			if roundi(arrays[Mesh.ARRAY_TEX_UV2][j].x)!=24:continue
			assert(roundi(arrays[Mesh.ARRAY_TEX_UV][j].x)==7 and arrays[Mesh.ARRAY_TEX_UV2][j].y>0.)
			flashes+=1
		assert(flashes>=6)
	print("PASS animation anchors present in all 16 near and far meshes")
	quit()
