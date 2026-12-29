extends SceneTree
var Patrol=load(get_script().resource_path.get_base_dir().path_join("encounter_fixture.gd"))
const Sim=preload("res://src/simulation.gd")
const L=Sim.Contact.Landing
const FX=preload("res://src/fire_trails.gd")
var sounds=[0,0]

func _initialize():run.call_deferred()

func convergence():
	var s=Sim.new()
	var m=Sim.Trooper.new()
	m.identity=82
	m.kit=Sim.Roster.SUPPORT
	var rng=s.rng.state
	var a=Vector2(-55.,-96.)
	var b=Vector2(55.,-96.)
	var short=.0
	var far=.0
	var lit=0
	var left=0
	var right=0
	for series in 12:
		m.rest=70+series*30
		var samples=[]
		for i in Sim.Gear.TRAIN[m.kit]:
			m.series_step=i+1
			m.exchanges+=1
			s.tick=m.rest-18+i
			var draw=float(hash(Vector2i(series,i))&1023)/1024.
			var p=L.sample(s,a,b,0.,draw,m.identity,1.1,false,m)
			assert(p==L.sample(s,a,b,0.,draw,m.identity,1.1,false,m))
			assert(p.w==L.FLOOR)
			var q=Vector2(p.x,p.z)
			if q.y<b.y:left+=1
			else:right+=1
			if i:short+=q.distance_to(samples[i-1])/15.
			if i>=6:far+=q.distance_to(samples[i-6])/10.
			samples.append(q)
			var path=L.flight(s,m,Vector3(-54.,1.36,-96.),p)
			if path.tracer:lit+=1
	# 192 automatic rounds at one tracer in three.
	assert(lit==64 and left>40 and right>40)
	assert(short<far*.68 and s.rng.state==rng)
	print("12 bursts. Step gap %.2f, six-shot gap %.2f, tracers %d/192 PASS"%[short/12.,far/12.,lit])

func blocked():
	var s=Sim.new()
	var m=Sim.Trooper.new()
	m.kit=Sim.Roster.SEMI
	var muzzle=Vector3(0.,1.5,-96.)
	var target=Vector4(15.,.65,-96.,L.ACTOR)
	var a=L.flight(s,m,muzzle,target)
	assert(a.surface==L.ACTOR and a.at(1.).is_equal_approx(Vector3(15.,.65,-96.)))
	var rect=Rect2(11.,-97.,1.,2.)
	s.grenades.add(rect,3.,Sim.Grenades.TIMBER)
	s.grenades.add(Rect2(6.,-97.,.5,2.),2.9,Sim.Grenades.STONE)
	var b=L.flight(s,m,muzzle,target)
	assert(b.surface==L.WALL and b.material==Sim.Grenades.STONE)
	assert(is_equal_approx(b.end.x,6.) and b.normal==Vector3.LEFT)
	assert(b.at(1.).is_equal_approx(b.end))
	assert(not L.masked(s,muzzle,Vector2(15.,-96.)))
	assert(L.masked(s,muzzle+Vector3.RIGHT*4.,Vector2(15.,-96.)))
	print("Nearer surface cuts off an otherwise accepted hit. Occluded muzzle PASS")

func run():
	convergence()
	blocked()
	var s=Sim.new()
	Patrol.crossing(s)
	var fx=FX.new()
	root.add_child(fx)
	var anchor=Vector2(56.,6.)
	# Use the same projection and scene data as the live renderer without
	# loading the whole world twice or advancing the battle from a camera.
	var v=View.new()
	v.focus=anchor
	fx.passing.connect(func(_v,_t,_p,_q):sounds[0]+=1)
	fx.striking.connect(func(_v,_t,_p):sounds[1]+=1)
	var count=[0,0,0,0,0,0]
	var peak=0
	var listen_until=-1
	# Cover and the approach grade change which material a missed round
	# reaches first. Keep the full 16 s pass and wait for all six surfaces.
	for i in 360:
		s.step()
		if i==listen_until:v.focus=anchor
		for e in s.events:
			if e[0]!="shot":continue
			var p=e[12]
			assert(e[11].w==p.surface and e[5]==(p.surface==L.ACTOR))
			assert(p.end.is_equal_approx(Vector3(e[11].x,e[11].y,e[11].z)))
			assert(p.at(.0).is_equal_approx(p.muzzle) and p.at(1.).is_equal_approx(p.end))
			assert(p.up_to<=p.split and p.split<=1.)
			# Put the listener on a real passing round, then return to the
			# impact camera. No particular garden wall needs to be present.
			if listen_until<0 and p.muzzle.distance_to(p.end)>22.:
				var mid=p.at(.5)
				v.focus=Vector2(mid.x,mid.z)
				listen_until=i+8
			count[5 if e[5] else p.material]+=1
			fx.remember(e,true)
		s.events.clear()
		var rng=s.rng.state
		var t=s.tick*Sim.STEP
		v.lite=i%2==0
		fx.sync(v,t)
		peak=maxi(peak,fx.chips.visible_instance_count)
		var once=[fx.next_scar,sounds[0],sounds[1]]
		fx.sync(v,t)
		assert(once==[fx.next_scar,sounds[0],sounds[1]] and rng==s.rng.state)
		if i>=159 and count.min()>0:break
	assert(count.min()>0 and peak>0 and sounds.min()>0)
	fx.sync(v,s.tick*Sim.STEP+2.)
	assert(fx.active.is_empty() and fx.traces.visible_instance_count==0 and fx.clouds.visible_instance_count==0)
	fx.reset()
	assert(fx.scars.visible_instance_count==0 and fx.next_scar==0)
	print(s.tick," ticks. Earth/stone/wood/hedge/building/hit ",count," passes/impacts ",sounds," peak chips ",peak," reset PASS")
	fx.free()
	quit()

class View:
	var focus:Vector2
	var zoom=6.
	var season={"winter":true}
	var ranks={"subject":null}
	var lite=false
	func point(p:Vector2,h:float):return Vector3(p.x,h,p.y)
