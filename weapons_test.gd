extends SceneTree
## Real squad assignments, event clocks, audio assets and interruption checks.
const Sim=preload("res://src/simulation.gd")
const Org=Sim.Roster
const Gear=Sim.Gear
const Audio=preload("res://src/field_audio.gd")
const Ranks=preload("res://src/ranks.gd")

class Listener:
	var focus=Vector2.ZERO
	var actor
	var zoom=7.
	var yaw=.0

class LogMix extends "res://src/field_audio.gd":
	var played=[]
	func emit(fore,clip,_volume,_pitch,_pan,_reflection=false,_gun=-1,_period=.0,_step=0):
		if fore:played.append(clip.resource_path.get_file())
		return null

func _initialize():run.call_deferred()

func check_roster():
	var s=Sim.new()
	s.start()
	for side in 2:
		for lane in 3:
			var squad=s.groups[side][lane]
			var kits=squad.people.map(func(m):return m.kit)
			assert(squad.lead==0 and Org.ROLE[side][0]=="班长")
			if side==0:
				assert(kits[0]==Org.US_COMPACT and kits[1]==Org.SEMI and kits.count(Org.SEMI)==9)
				assert(kits[6]==Org.LIGHT and kits[4]==(Org.US_SUPPORT if lane==2 else Org.AUTO))
			else:
				assert(kits[0]==Org.COMPACT and kits[2]==Org.SUPPORT and kits.count(Org.LONG)==7)
		for m in s.groups[side][3].people:assert(m.kit==Org.BAG and m.ammo==0)
	assert(Gear.CAPACITY==[8,5,15,32,20,50,30,100,0])

static func duel(kit):
	var s=Sim.new()
	s.rng.seed=897
	s.behavior.bins.clear()
	for i in 2:
		var u=s.spawn(i,Org.INF,Vector2(-100.+84.*i,-96.),0)
		u.people.resize(1)
		u.auto=false
		u.waiting=i==1
		var m=u.people[0]
		m.at=u.pos
		m.prev=m.at
		m.slot=Vector2.ZERO
		m.grenades=0
		m.next_scan=0
		if i==0:Gear.equip(m,kit)
		else:m.hp=100.
	s.refresh_numbers()
	s.contact_system.prepare(s)
	return s

func check_cycle(k,bank):
	var s=duel(k)
	var v=Listener.new()
	var m=s.units[0].people[0]
	v.actor=m
	v.focus=m.at
	bank.stop()
	bank.played.clear()
	var n=0
	var start=.0
	var markers=[]
	var rate=[0.,0.,0.,500.,400.,1200.,600.,450.][k]
	for tick in 660:
		s.events.clear()
		s.step()
		for e in s.events:
			if e[0]=="reload":markers.append(e[5])
			if e[0]!="shot":continue
			n+=1
			assert(e[7]==k and e[13]==(n==Gear.CAPACITY[k]))
			var stamp=e[6]*Sim.STEP-e[12].lead
			if n==1:start=stamp
			if n<=Gear.TRAIN[k] and rate>0.:
				assert(is_equal_approx(stamp-start,(n-1)*60./rate))
			if n==3 and k==Org.SUPPORT:
				assert(is_equal_approx(Ranks.response_phase(m,s.tick,.15),.7))
				assert(is_equal_approx(Ranks.response_phase(m,s.tick,.65),.7))
		bank.render(v,s,true)
		for frame in 10:bank.advance((s.tick-1)*Sim.STEP+frame*.01+.00001,true)
		assert(bank.followed_pulses==n)
		assert(bank.played.count("enbloc.wav")==int(k==Org.SEMI and n==8))
		if n>0 and m.ammo==Gear.CAPACITY[k]:break
	assert(n==Gear.CAPACITY[k] and m.ammo==n and markers==[false,true])
	assert(bank.heard_cycles==(8 if k==Org.LONG else 0))
	for stage in 2:assert(bank.played.count("load_%d_%d.wav"%[k,stage])==1)
	assert(bank.played.filter(func(a):return a.begins_with("report_%d_"%k)).size()==n)
	print(Org.KIT[k]," rounds ",n," cues ",bank.played.size()," reload ",markers)

func run():
	check_roster()
	var mixer=LogMix.new()
	var holder=Node.new()
	root.add_child(holder)
	mixer.setup(holder)
	var samples={}
	for k in Org.BAG:
		for a in mixer.bank[k]+mixer.distant[k]+mixer.loading[k]:
			assert(a!=null and a.mix_rate==44100 and a.get_length()>.25)
			assert(not samples.has(hash(a.data)))
			samples[hash(a.data)]=true
		check_cycle(k,mixer)
	var m=Sim.Trooper.new()
	Gear.equip(m,Org.SUPPORT)
	m.refill_left=Gear.REFILL[m.kit]
	m.ammo=0
	var marks=[]
	for tick in 3:Gear.advance(m,tick,marks)
	m.wounded=1.
	for tick in range(3,30):Gear.advance(m,tick,marks)
	assert(marks.is_empty())
	m.wounded=.0
	Gear.advance(m,30,marks)
	assert(marks.size()==1 and marks[0][0]=="reload" and not marks[0][5])
	holder.free()
	print("Live loadouts, separate round timings, ammunition, distinct samples and reload cues PASS")
	quit()
