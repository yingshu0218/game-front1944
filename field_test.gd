extends SceneTree
const Match=preload("res://src/simulation.gd")
var s
var lead
var med
var patient

func fixture(with_med=true):
	s=Match.new()
	s.start(2,500,0,194407)
	s.units.clear()
	for v in s.fleet.cars:
		if v.kind>=2:s.fleet.armor.take_out(s,v,true)
		else:v.auto=false
	s.editing=false
	lead=s.spawn(0,0,Vector2(-54.,4.),0)
	if with_med:med=s.spawn(0,2,Vector2(-65.,4.),0)
	s.spawn(1,2,Vector2(70.,-30.),1)
	for u in s.units:u.auto=false
	patient=lead.people[2]
	patient.at=Vector2(-56.,4.)
	patient.prev=patient.at
	patient.wounded=16.
	patient.hp=0.
	s.refresh_numbers()

func validate():
	var people={}
	for j in s.relief.jobs:
		assert(not people.has(j.patient))
		assert(j.patient.job==j.id)
		people[j.patient]=j.id
		for m in j.crew:
			assert(not people.has(m) and m.job==j.id)
			assert(m.mark==-1 and m.seat==-1)
			people[m]=j.id
	var slots={}
	for u in s.units:
		for m in u.people:
			assert(people.get(m,0)==m.job)
			if m.seat>=0:
				assert(not slots.has(m.seat))
				slots[m.seat]=true
	assert(slots.size()==s.behavior.taken.size())

func tick(n):
	for i in n:
		s.step()
		s.events.clear()
		validate()

func pickup():
	for i in 65:
		tick(1)
		if not s.relief.jobs.is_empty():
			var j=s.relief.jobs[0]
			if j.bed and j.phase==2:
				assert(j.crew.size()==2 and j.patient==patient and j.patient.on_bed)
				return j
	assert(false,"missing pickup")

func _initialize():
	fixture()
	var j=pickup()
	var origin=patient.at
	for i in 14:
		tick(1)
		assert(patient.at.distance_to(patient.prev)<.24)
		for m in j.crew:assert(m.at.distance_to(m.job_spot)<.1)
	tick(114)
	assert(s.relief.lifts[0]==1 and s.relief.deliveries[0]==1 and s.relief.saves[0]==1)
	assert(s.relief.yields>0 and s.rescued[0]==1 and not patient.lost and patient.down==0.)
	assert(patient.job==0 and patient.at.distance_to(lead.pos)<6. and s.relief.jobs.is_empty())
	print("Delivery, recovery, yielding and unique jobs PASS")
	fixture()
	j=pickup()
	tick(6)
	var person=j.crew[0]
	person.wounded=16.
	person.hp=0.
	s.refresh_numbers()
	tick(12)
	assert(s.relief.relays[0]==1 and not patient.on_bed and j.crew.size()==1)
	assert(not j.crew.has(person) and j.crew[0].job==j.id)
	tick(65)
	assert(not patient.lost and patient.wounded<=0. and patient.job==0)
	print("Missing carrier, transition to local assistance PASS")
	fixture()
	j=pickup()
	tick(5)
	var vehicle=s.fleet.car(0,0)
	vehicle.body=j.center+j.axis*4.
	vehicle.pos=vehicle.body
	var previous=patient.at
	tick(21)
	assert(not j.delivered and not patient.on_bed and s.relief.deliveries[0]==0)
	assert(previous.distance_to(patient.at)<1.9)
	print("Road obstruction and safe set-down PASS")
	fixture()
	j=pickup()
	s.move([med],Vector2(-76.,5.))
	assert(med.medwork==0 and patient.job==0 and not patient.on_bed)
	tick(11)
	assert(not med.path.is_empty() and med.medwork==0)
	print("Player recall PASS")
	fixture(false)
	tick(17)
	assert(patient.attended and patient.job!=0 and not patient.assigned_medic)
	tick(100)
	assert(patient.wounded==0. and not patient.lost and s.relief.deliveries[0]==0)
	print("Local help PASS")
	fixture(false)
	s.units.erase(lead)
	lead=s.spawn(0,0,Vector2(-52.,-38.),0)
	lead.auto=false
	s.refresh_numbers()
	s.behavior.shock(s,lead,lead.pos,1.)
	tick(2)
	assert(lead.regaining>0 and s.behavior.count_ducks>0)
	tick(29)
	assert(lead.sheltered>0 and s.behavior.count_arrived>0)
	tick(19)
	assert(s.behavior.taken.is_empty() and lead.sheltered==0)
	lead.alert=s.tick+65
	tick(25)
	assert(lead.sheltered>0)
	s.move([lead],Vector2(-68.,-39.))
	tick(5)
	assert(s.behavior.taken.is_empty() and lead.sheltered==0)
	print("Pressure, independent movement, unique cover slots, release PASS")
	lead.auto=true
	lead.next_wait=s.tick
	s.tick+=posmod(lead.id-s.tick,4)
	for i in 6:lead.people[i].at=lead.pos+Vector2(-10.,i*.5)
	assert(s.behavior.pace(s,lead)<.2 and lead.gather>s.tick)
	s.tick+=16
	assert(s.behavior.pace(s,lead)>.4)
	print("Bounded wait for stragglers PASS")
	print("FIELD PASS")
	quit()
