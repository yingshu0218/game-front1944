extends SceneTree
const Match=preload("res://src/simulation.gd")
func _initialize():
	for players in [300,400,500]:
		for mode in 3:
			var s=Match.new()
			s.start(mode,players,1,players+mode+11)
			var n=(players/2)-20 if mode==0 else players/2
			assert(s.troops==[n,n])
			if mode==0:
				assert(s.build(1,0,Vector2(103,23))=="")
				assert(s.build(1,1,Vector2(120,-30))=="")
				assert(s.site_error(1,Vector2(103,23))!="")
			if mode==2:s.editing=false
			var mx=0
			var overs=0
			var survivors=[0,0]
			var passengers=[0,0]
			for i in 6100:
				if mode==0 and i in [90,400]:assert(s.recruit(1,0)=="")
				if mode==0 and i%80==0:
					for v in s.fleet.armor.roster:
						if v.team==1 and not v.active:s.fleet.armor.replace_car(s,v)
				if mode==1 and i==150:assert(s.boost([s.units[len(s.units)-1]])=="")
				s.step()
				if i==1200:survivors=[s.fleet.armor.ready_count(0),s.fleet.armor.ready_count(1)]
				s.events.clear()
				assert(s.fleet.cars.size()==12)
				for idx in 12:
					var v=s.fleet.cars[idx]
					if not v.active:continue
					if v.kind>=2:
						assert(v.hp>0. and v.hp<=s.fleet.Armor.INTEGRITY[v.kind])
					assert(s.valid(v.pos) and s.valid(v.body))
					for second in range(idx+1,12):
						if s.fleet.cars[second].active and s.fleet.separate(v,s.fleet.cars[second]).length()>.12:overs+=1
					if v.loaded():
						assert(v.kind==0 and v.unit.team==v.team and v.unit in s.units)
						assert(v.unit.pos==v.pos)
						passengers[v.team]+=1
				if i%5==0:
					var peak=0
					for j in 2:
						var active=s.troops[j]+s.injuries[j]
						assert(active<=s.max_people)
						assert(s.reserve(j)>=0)
						assert(s.fleet.treated[j]<=s.rescued[j])
						var heads=0
						for u in s.units:
							if u.team!=j:continue
							if u.aboard:assert(s.fleet.car(j,0).unit==u and u.hurt==0)
							heads+=u.total()
						assert(heads==active)
						peak+=active
					mx=max(mx,peak)
				if s.winner>=0:break
			assert(s.winner>=0)
			assert(s.fleet.trips.min()>=1 and passengers.min()>0)
			assert(s.fleet.armor.contests.min()>0)
			print("  alive@120s=",survivors," clashes=",s.fleet.armor.contests," losses=",s.fleet.armor.losses," replacements=",s.fleet.armor.reinforcements)
			print("  trips=",s.fleet.trips," carried=",s.fleet.carried," treated=",s.fleet.treated," shifts=",s.shifts," overlaps=",overs)
			print("PASS cap=",players," mode=",mode," duration=",s.age," peak=",mx," winner=",s.winner," points=",s.score)
	print("ALL NINE COMPLETE")
	quit()
