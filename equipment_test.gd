extends SceneTree
const Sim=preload("res://src/simulation.gd")
const Gear=Sim.Gear
const Org=Sim.Roster

func _initialize():
	var s=Sim.new()
	s.start()
	var sizes={}
	var speeds={}
	var contours={}
	var loaded={}
	var last={}
	var shots={}
	var refills={}
	var stopped=0
	for k in Org.BAG:
		sizes[Gear.CAPACITY[k]]=true
		speeds[Gear.rate(k,Sim.STEP)]=true
		assert(Gear.CAPACITY[k]>0 and Gear.REFILL[k]>0)
		var art=load("res://assets/company/card_%d.res"%k).get_image().get_data()
		contours[hash(art)]=true
		for lod in 2:assert(load("res://assets/company/prop_%d.res"%(k+8*lod)).get_surface_count()==1)
		var m=Sim.Trooper.new()
		Gear.equip(m,k)
		for count in Gear.CAPACITY[k]:Gear.spend(m)
		m.wounded=1.
		for t in 12:Gear.advance(m,t)
		assert(m.ammo==0 and not m.refilling and m.refill_left==Gear.REFILL[k])
		m.wounded=.0
		for t in Gear.REFILL[k]:
			assert(m.ammo==0)
			Gear.advance(m,t+12)
		assert(m.ammo==Gear.CAPACITY[k] and m.refill_left==0)
	assert(sizes.size()==8 and speeds.size()==8 and contours.size()==8)
	for u in s.units:
		for m in u.people:
			assert(m.ammo==Gear.CAPACITY[m.kit] and (u.kind==Org.AID)==(m.kit==Org.BAG))
			loaded[m.identity]=m.ammo
	for t in 2400:
		s.step()
		var fired={}
		for e in s.events:
			if e[0]!="shot":continue
			var k=e[7]
			var id=e[9]
			var m=s.contact_system.actors[id]
			assert(m.kit==k and k!=Org.BAG and loaded[id]>0 and not m.refilling)
			if fired.has(id):
				assert(k==Org.SUPPORT and e[8]%2==1 and fired[id]==1)
			assert(loaded[id]>fired.get(id,0))
			if e[8]>1:
				assert(last.has(id) and e[6]-last[id]>=Gear.interval(k,e[8]-1))
			last[id]=e[6]
			fired[id]=fired.get(id,0)+1
			shots[k]=shots.get(k,0)+1
		for u in s.units:
			for m in u.people:
				var old=loaded[m.identity]
				if m.ammo>old:
					assert(old==0 and m.ammo==Gear.CAPACITY[m.kit] and not fired.has(m.identity))
					refills[m.kit]=refills.get(m.kit,0)+1
				else:assert(old-m.ammo==fired.get(m.identity,0))
				if m.refill_left>0 and not fired.has(m.identity):
					assert(m.ammo==0 and m.sequence_left==0)
					stopped+=1
				loaded[m.identity]=m.ammo
		s.events.clear()
		if s.winner>=0:break
	print("Live kits ",shots,". Completed refills ",refills,". Empty actor ticks ",stopped)
	assert(shots.size()==Org.BAG and refills.size()>=4 and stopped>0)
	print("Distinct graphics, match timing, stock, pauses and recovery PASS")
	quit()
