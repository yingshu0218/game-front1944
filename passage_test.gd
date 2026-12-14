extends SceneTree
# Two groups approach from opposite ends of an empty lane. Compare all
# distinct pairs at four interpolation points in each fixed step.
const Match=preload("res://src/simulation.gd")
var s
var members=[]
var count=0
var closest=1.
var blocked=0
var near=0
var complete=0
var cut=0
func crossed(axis,sep):
	s=Match.new()
	s.start(2,300,0,7493)
	s.units.clear()
	for v in s.fleet.cars:
		if v.kind>=2:s.fleet.armor.take_out(s,v,true)
		else:v.auto=false
	s.editing=false
	members.clear()
	var origin=Vector2(-67.,31.)
	for j in 2:
		var path=Vector2.RIGHT.rotated(j*axis)
		var side=path.orthogonal()
		var a=origin-path*10.+side*sep
		var b=origin+path*10.+side*sep
		var u=s.spawn(0,j,a,1)
		u.auto=false
		u.path=PackedVector2Array([b])
		u.facing=path.angle()
		u.dest=b
		u.stance=3
		for i in u.people.size():
			var m=u.people[i]
			members.append(m)
			m.slot=Vector2(-(i/2)*1.6,(i%2-.5)*1.4)
			m.at=a+m.slot.rotated(u.facing)
			m.prev=m.at
			m.heading=u.facing
			m.face=u.facing
			assert(s.valid(m.at))
	var remote=s.spawn(1,2,Vector2(87,-66),1)
	remote.auto=false
	s.refresh_numbers()
	for step in 103:
		s.step()
		s.events.clear()
		var pts=PackedVector2Array()
		pts.resize(members.size())
		for index in 4:
			for i in members.size():
				var m=members[i]
				pts[i]=m.prev.lerp(m.at,(index+1)*.25)
				if index==3:
					assert(s.valid(m.at))
					if "passing" in m and m.passing>.21:near+=1
					if m.at.distance_squared_to(m.prev)>.68:cut+=1
				for j in i:
					var d=pts[i].distance_squared_to(pts[j])
					if d<.60*.60:count+=1
					if d<.32*.32:blocked+=1
					closest=minf(closest,d)
	for j in 2:
		var u=s.units[j]
		for m in u.people:
			if m.at.distance_to(u.dest+m.slot.rotated(u.facing))<.55:complete+=1
	print("crossing ",axis," distance between rows offset ",sep," reached ",complete," pairs < .60 ",count," pairs < .32 ",blocked," closest ",sqrt(closest)," sidesteps ",near," sudden jumps ",cut)
func _initialize():
	crossed(PI,0.)
	crossed(PI,.22)
	crossed(PI*.5,.0)
	var version=ProjectSettings.get_setting("application/config/version")
	print("crossings v",version," totals ",complete," ",count," ",blocked," ",sqrt(closest)," ",near)
	if version!="0.8.0":
		assert(complete==60 and blocked==0 and count<=30 and cut==0 and near>0)
		print("PASS crossings, arrivals, separation and smooth movement")
	quit()
