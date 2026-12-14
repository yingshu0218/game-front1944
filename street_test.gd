extends SceneTree
const Model=preload("res://src/simulation.gd")
const Street=preload("res://src/street.gd")
const Contact=Model.Contact
const Org=Model.Roster
func _initialize():
	assert(Street.CUTS.size()==Street.ANGLES.size() and Street.ANGLES[-1]==-1)
	var tempo={}
	var quality={}
	for i in Org.BAG:
		tempo[Contact.recovery(i)]=true
		quality[Contact.chance(i,.81)]=true
		assert(Contact.chance(i,.92)>Contact.chance(i,.52))
	assert(tempo.size()==Org.BAG and quality.size()==Org.BAG)
	var used={}
	for seed0 in [194407,441,1384,809,923,781]:
		var s=Model.new()
		s.start(Model.LAB,300,seed0%2,seed0)
		var d=Street.new()
		d.setup(s,seed0%2)
		assert(s.troops==[12,9] and s.units.size()==2)
		for v in s.fleet.cars:assert(not v.active)
		for i in Org.BAG:
			assert(d.count_for(i)>0)
			assert(d.choose(i) and d.actor().kit==Street.ORDER[i])
		assert(s.units[0].people[2].kit==Org.SEMI and s.units[1].people[3].kit==Org.LONG)
		assert(s.units[0].people[1].kit!=s.units[1].people[0].kit)
		assert(s.units[0].people[8].kit!=s.units[1].people[2].kit)
		var near=INF
		var first=-1
		var shots=[0,0]
		var span=[]
		var maximum=[0,0,0,0,0,0,0,0]
		var once={}
		for j in Street.LENGTH+3:
			d.direct(s)
			if seed0==809 and j==124:
				assert(d.steer(s,Vector2(33.,2.)) and d.point.x*(2*d.opening-1)>=Street.EDGE+2.)
			d.advance(s)
			assert(d.separation()>=Street.EDGE*2)
			if j in [40,90,160,250,460]:span.append(s.troops.duplicate())
			for ev in s.events:
				assert(ev[0]!="vehicle_shot")
				if ev[0]=="shot":
					shots[ev[3]]+=1
					if first<0:first=s.tick
					near=minf(near,ev[1].distance_to(ev[2]))
					maximum[ev[7]]=max(maximum[ev[7]],ev[8])
					used[ev[7]]=true
					once[ev[7]]=true
			s.events.clear()
			if d.victor>=0:break
		print("Street ",seed0," ticks ",s.tick," first=",first," min=",snappedf(near,.1)," events ",shots," active ",s.troops," result ",d.victor," props ",once.size()," snapshots ",span)
		if seed0==781:
			assert(d.first_down>=first and d.first_down<=74)
			for k in [3,4,5,6,7]:assert(maximum[k]==Contact.TRAIN[k] and maximum[k]>1)
		for j in 2:assert(d.notices[j]==s.injuries[j]+s.fallen[j]+s.rescued[j])
		assert(d.victor>=0 and first>=20 and near>=Street.EDGE*2 and near>48. and near<75. and shots.min()>0)
		var total=[0,0]
		var ok=[0,0]
		for u in d.squads:
			for m in u.people:
				total[u.team]+=m.exchanges
				ok[u.team]+=m.successes
		assert(total==shots and total==s.contact_system.rounds and ok==s.contact_system.hits)
	assert(used.size()==Org.BAG)
	print("STREET PASS")
	quit()
