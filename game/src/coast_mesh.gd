extends "res://src/ridge_mesh.gd"
## Static scenery. Mesh construction and texture painting have their own
## random stream. No nodes or timers per board, obstacle, or tuft of grass.
const Beach=preload("res://src/coast.gd")
const Works=preload("res://src/fieldworks.gd")
const Field=preload("res://src/fieldworks_mesh.gd")
const HIGH=Beach.HEIGHT
const STONE=Color("908d7d")
const WOOD=Color("876442")
const RUST=Color("694835")

func finish(parent,title:String):
	var node=MeshInstance3D.new()
	node.name=title
	node.mesh=tool.commit()
	parent.add_child(node)
	tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)

func pillbox(r:Vector4):
	var p=Vector3(r.x,HIGH,r.y)
	var sill=Works.TOP-r.w
	for a in Beach.shell(r):
		piece(Vector3(a[0],HIGH+.88,a[1]),Vector3(a[2],2.12,a[3]),STONE)
	# The slit is genuinely hollow between the sill and the lintel.
	for pair in [[-.12,sill],[Beach.SLIT,Beach.CEILING]]:
		piece(p+Vector3.UP*(pair[0]+pair[1])*.5,Vector3(.96,pair[1]-pair[0],r.z),STONE)
	var rect=Beach.roof(r)
	piece(Vector3(rect.get_center().x,HIGH+(Beach.ROOF+Beach.CEILING)*.5,r.y),Vector3(rect.size.x,Beach.ROOF-Beach.CEILING,rect.size.y),STONE)
	piece(p+Vector3(-.72,2.53,0),Vector3(.22,.11,10.04),Color("737363"))
	piece(p+Vector3(-.52,1.59,0),Vector3(.23,.23,6.75),Color("5a594e"))
	piece(p+Vector3(-.5,.625,0),Vector3(.18,.15,6.46),Color("797568"))
	for side in [-1.,1.]:
		var q=p+Vector3(-.38,0.,side*3.91)
		piece(q+Vector3(0,.98,0),Vector3(.28,1.93,1.68),STONE*.82)
		piece(q+Vector3(.09,.91,.88*side),Vector3(.69,1.85,.58),STONE,-.49*side)
		for n in 7:
			piece(q+Vector3(-.153,.16+.251*n,0),Vector3(.022,.02,1.67),STONE*.62)
		# Exposed tie holes, worn concrete, a corner drain and a steel vent.
		for k in 31:
			var dot=q+Vector3(-.163,rng.randf_range(.19,1.83),rng.randf_range(-.74,.74))
			piece(dot,Vector3(.013,rng.randf_range(.027,.082),rng.randf_range(.04,.094)),Color("504d40"))
		for n in 4:
			var b=p+Vector3(1.+.855*n,1.24,4.78*side)
			piece(b,Vector3(.046,.057,.023),Color("3e3734"))
		var pipe=p+Vector3(3.35,Beach.ROOF+.135,side*3.48)
		piece(pipe,Vector3(.48,.31,.48),Color("433f35"))
		piece(pipe+Vector3.UP*.177,Vector3(.64,.079,.64),Color("777363"))
	for i in 74:
		var q=p+Vector3(rng.randf_range(-.46,4.35),Beach.ROOF+.042,rng.randf_range(-4.66,4.66))
		var tint=Color("77714d").lerp(Color("4f5839"),rng.randf())
		piece(q,Vector3(rng.randf_range(.21,.79),rng.randf_range(.07,.24),rng.randf_range(.32,1.15)),tint,rng.randf_range(-.66,.66))
	# Threaded camouflage mesh across alternate roof panels.
	for j in 9:
		for i in 5:
			var a=p+Vector3(-.37+.9*i,Beach.ROOF+.134+.086*sin(i*1.38+j*.66),-4.67+1.07*j)
			var b=a+Vector3(.96,-.09*sin(i),.15)
			var c=a+Vector3(-.16,.016,1.14)
			beam(a,b,.028,Color("403b26"))
			beam(a,c,.029,Color("443529"))
			if rng.randf()<.66:triangle(a,b,c,Color("586241")*rng.randf_range(.65,1.24))
	brush(Vector2(r.x+1.6,r.y-3.),Vector2(r.x+1.6,r.y+3.),4.2,Color(.97,.86,.26,.07))

func trench_art(parent):
	var bags=Field.new().build(Beach,{},true)
	bags.position.y=HIGH
	bags.name="Fieldworks"
	parent.add_child(bags)
	# Lay boards once, even where two trench runs cross. Sheeting ends at
	# the boundary of the UNION, so all side passages stay open.
	var boards={}
	for rect:Rect2 in Beach.cuts:
		var along=Vector2.DOWN if rect.size.y>=rect.size.x else Vector2.RIGHT
		var normal=along.orthogonal()
		var center=rect.get_center()
		var length=rect.size.dot(along)
		var a=center-along*(length*.5-.52)
		var b=center+along*(length*.5-.52)
		var yaw=.0 if along==Vector2.DOWN else PI*.5
		brush(a,b,2.73,Color(.97,.67,.33,.14))
		var n=maxi(1,roundi((length-1.)/.335))
		for i in n:
			var q=a.lerp(b,(i+.5)/n)
			var key=Vector2i((q*2.).round())
			if boards.has(key) and boards[key]!=along:continue
			boards[key]=along
			piece(Vector3(q.x,HIGH-.513,q.y),Vector3(rng.randf_range(1.29,1.61),.037,.294),WOOD*rng.randf_range(.63,1.12),yaw+rng.randf_range(-.028,.028))
		var count=ceili(length/.7)
		for side in [-1.,1.]:
			for j in count:
				var q=center+along*((float(j)+.5)/count-.5)*length
				if Beach.trench(q+normal*side*(Beach.HALF+.048))<-.04:continue
				var pos=q+normal*side*1.13
				var span=length/count
				for k in 3:
					piece(Vector3(pos.x,HIGH-.43+.164*k,pos.y),Vector3(.132,.155,span+.014),WOOD*rng.randf_range(.65,1.14),yaw)
				if j%2==0:
					pos-=normal*.14*side
					piece(Vector3(pos.x,HIGH-.226,pos.y),Vector3(.14,.75,.14),Color("584735"))
	for r in Beach.SECTIONS:
		var box=Vector3(r.x+2.18,HIGH-.354,r.y+1.69)
		piece(box,Vector3(.4,.316,.71),Color("63583b"))
		for side in [-1.,1.]:
			piece(box+Vector3(0,.014,.236*side),Vector3(.42,.329,.049),Color("42392b"))

func block(row):
	var origin=Vector3(row[0],0.,row[1])
	var yaw=-row[4]
	var rot=Basis(Vector3.UP,yaw)
	var width=row[2]
	var length=row[3]
	piece(origin+Vector3.UP*.856,Vector3(width-.18,1.71,length),STONE*.86,yaw)
	for i in 4:
		var z=length*((i+.5)/4.-.5)
		piece(origin+rot*Vector3(.03,1.77,z),Vector3(width-.1,rng.randf_range(.23,.48),length*.25-.04),STONE*rng.randf_range(.78,1.09),yaw)
	for side in [-1.,1.]:
		for j in 5:
			var q=origin+rot*Vector3((width*.5-.12)*side,.79,length*(j*.227-.453))
			piece(q,Vector3(.27,1.57,.27),STONE*.73,yaw)
		for k in 11:
			var v=origin+rot*Vector3(rng.randf_range(-.47,.47)*width,.13,(length*.5+rng.randf_range(-.28,.47))*side)
			piece(v,Vector3(.46,rng.randf_range(.18,.61),.48),STONE*rng.randf_range(.68,1.14),yaw+rng.randf_range(-1.,1.))
	var d=Vector2.DOWN.rotated(-yaw)*length*.5
	brush(Vector2(row[0],row[1])-d,Vector2(row[0],row[1])+d,width*.88,Color(.59,.92,.24,.1))

func craft(at:Vector3,length:float,width:float,yaw:float,wreck:bool):
	var rot=Basis(Vector3.UP,yaw)
	var steel=Color("6c7874") if not wreck else Color("68645a")
	var shade=Color("3d4140")
	var top=1.41 if not wreck else 1.86
	var long=length*.5
	piece(at+Vector3.UP*.136,Vector3(length,.295,width),shade,yaw)
	piece(at+Vector3.UP*.29,Vector3(length-.3,.062,width-.42),steel,yaw)
	for side in [-1.,1.]:
		var q=at+rot*Vector3(0,0,side*(width*.5-.115))
		piece(q+Vector3.UP*(top*.5),Vector3(length,top,.23),steel,yaw)
		piece(q+Vector3.UP*top,Vector3(length+.03,.096,.319),shade,yaw)
		for n in 12:
			var rib=q+rot*Vector3((n/11.-.5)*(length-.24),top*.5,side*.119)
			piece(rib,Vector3(.092,top,.088),steel*.81,yaw)
		for n in 6:
			var rib=q+rot*Vector3(rng.randf_range(-.48,.47)*length,.88,side*.13)
			piece(rib,Vector3(.143,rng.randf_range(.19,.81),.016),RUST,yaw)
		var rope=q+Vector3.UP*top
		beam(rope+rot*Vector3(long-2.,0,0),rope+rot*Vector3(long+1.82,.21-top,0),.043,shade)
	piece(at+rot*Vector3(-long+.12,.735,0),Vector3(.24,1.47,width),steel,yaw)
	piece(at+rot*Vector3(-long+1.3,1.,.12),Vector3(2.5,1.86,width-.58),shade,yaw)
	piece(at+rot*Vector3(-long+1.47,1.912,.12),Vector3(2.56,.099,width-.58),steel,yaw)
	for j in 12:
		var v=at+rot*Vector3(long+j*.19,.232-.016*j,0.)
		piece(v,Vector3(.207,.09,width-.18),steel*(.84+.21*(j%2)),yaw)
		if j%3==0:piece(v+Vector3.UP*.052,Vector3(.061,.03,width-.29),shade,yaw)
	if wreck:
		piece(at+rot*Vector3(long-.12,.83,0),Vector3(.29,1.68,width),steel,yaw)
		for j in 9:
			var v=at+rot*Vector3(rng.randf_range(-1.42,1.42),.46,rng.randf_range(-1.1,1.1))
			piece(v,Vector3(1.86,.42,.56),RUST*rng.randf_range(.44,1.),yaw+rng.randf_range(-.7,.7))
	brush(Vector2(at.x,at.z),Vector2(at.x,at.z),width*1.4,Color(.22,.89,.91,.074))


func obstacle(site:Vector3i,initial):
	var p=Vector3(site.x,0.,site.y)
	if initial:brush(Vector2(site.x,site.y-1.72),Vector2(site.x,site.y+1.72),1.11,Color(.65,.84,.39,.12))
	if site.z==3:
		# Tripod stakes, lower stringers and stranded strands of wire.
		var top=[]
		for z in [-1.68,.08,1.74]:
			var foot=p+Vector3(-.42,-.15,z)
			var peak=p+Vector3(.22,rng.randf_range(1.02,1.31),z+rng.randf_range(-.12,.12))
			beam(foot,peak,.185,WOOD*rng.randf_range(.76,1.14))
			beam(p+Vector3(.49,-.13,z+.13),peak-Vector3.UP*.23,.127,WOOD*.81)
			piece(peak,Vector3(.23,.097,.231),RUST)
			top.append(peak)
		for i in 2:
			beam(top[i]-Vector3.UP*.27,top[i+1]-Vector3.UP*.27,.106,WOOD*.77)
			for drop in [.14,.52]:
				var a=top[i]-Vector3.UP*drop
				var b=top[i+1]-Vector3.UP*drop
				var mid=a.lerp(b,.5)-Vector3.UP*.121
				beam(a,mid,.024,RUST*.62)
				beam(mid,b,.024,RUST*.62)
		return
	if site.z==0:
		for j in 4:
			var v=p+Vector3(0,.0,j-1.5)
			piece(v+Vector3.UP*.381,Vector3(1.08,.76,.99),STONE*rng.randf_range(.73,1.03))
			piece(v+Vector3.UP*.861,Vector3(.87,.244,.96),STONE*.78)
			piece(v+Vector3.UP*1.088,Vector3(.68,.22,.88),STONE)
		return
	# Paired iron crosses and the heavy sill behind them fit one indexed
	# roadside footprint. Gaps between the obstacles remain navigable.
	for j in [-1.,1.]:
		var q=p+Vector3(0,.492,j*1.01)
		for dir in [Vector3(.27,.66,.76),Vector3(-.29,.7,-.72),Vector3(.8,.16,-.1)]:
			var steel=RUST.lerp(Color("2d3533"),rng.randf()*.82)
			beam(q-dir,q+dir,.153,steel)
			for shift in [-.084,.084]:
				beam(q-dir+Vector3(shift,.065,0.),q+dir+Vector3(shift,.065,0.),.053,steel*1.32)
		piece(q,Vector3(.33,.34,.34),Color("353938"),j*.22)
	for i in 5:
		piece(p+Vector3(.23,.109+.206*i,0.),Vector3(.255,.196,4.13),WOOD*rng.randf_range(.54,.93))
	for side in [-1.,1.]:
		piece(p+Vector3(.405,.541,1.27*side),Vector3(.14,1.084,.23),WOOD*.63)

# Low-poly chalk outcrops: uneven sloping faces, a pale fracture band
# and a darker crown. Bury the bottom ring in the slope, not on top of it.
func rock(origin:Vector3,width:float,depth:float,rise:float,tint:Color,yaw:float):
	var phase=rng.randf_range(-.17,.17)
	var rot=Basis(Vector3.UP,yaw)
	var last=[]
	for row in 4:
		var ring=[]
		var h=[-1.28,.19,.61,.93][row]
		var end=[1.04,1.,.88,.66][row]
		for i in 8:
			var theta=(float(i)+.5)*PI*.25+phase
			var x=signf(cos(theta))*sqrt(absf(cos(theta)))*width
			var z=signf(sin(theta))*sqrt(absf(sin(theta)))*depth
			var v=Vector3(x*end,rise*(h+rng.randf_range(-.081,.061)),z*end)
			v.x+=width*row*.027
			ring.append(origin+rot*v)
		if row>0:
			for i in 8:
				var shade=tint*[.0,.76,1.06,.91][row]*rng.randf_range(.85,1.06)
				triangle(last[i-1],ring[i-1],ring[i],shade)
				triangle(last[i-1],ring[i],last[i],shade*.931)
		last=ring
	for i in 8:
		triangle(last[i-1],last[i],origin+Vector3.UP*rise,tint*rng.randf_range(.83,1.03))

func spur(row):
	var yaw=-row[4]
	var at=Vector3(row[0],0.,row[1])
	var base=Basis(Vector3.UP,yaw)
	var tint=Color("928066")
	rock(at,row[2]*.54,row[3]*.53,4.27,tint,yaw)
	for i in 17:
		var theta=TAU*i/17.
		var unit=Vector3(cos(theta),0,sin(theta))
		var pos=at+base*(unit*Vector3(row[2]*.45,0,row[3]*.46))
		rock(pos,.54,.71,rng.randf_range(.35,1.78),tint*rng.randf_range(.83,1.09),yaw+theta)
	var d=Vector2.DOWN.rotated(-yaw)*row[3]*.5
	brush(Vector2(row[0],row[1])-d,Vector2(row[0],row[1])+d,row[2]*.93,Color(.42,.88,.24,.058))

func bluff():
	# Follow the high contour with bands of exposed chalk, broken at the
	# actual ramps. A pair of worn ruts makes each pass visible from above.
	for i in Beach.LANES.size():
		var start=Vector2(Beach.FOOT,Beach.lane_z(i,Beach.FOOT))
		var end=Vector2(Beach.CREST,Beach.lane_z(i,Beach.CREST))
		brush(start-Vector2(3,0),end+Vector2(2,0),3.94,Color(.99,.23,.05,.018))
		for j in [-1.,1.]:
			var off=Vector2.DOWN*j*1.17
			brush(start+off,end+off,.64,Color(1.,.69,.22,.14))
			for k in 13:
				var t=k/12.
				var pos=start.lerp(end,t)+Vector2(0,j*3.29)
				var q=Vector3(pos.x,Beach.grade(pos),pos.y)
				piece(q+Vector3.UP*.117,Vector3(.136,.66,.136),WOOD*.75)
				if k==0:continue
				var prev=start.lerp(end,(k-1.)/12.)+Vector2(0,j*3.29)
				beam(q+Vector3.UP*.341,Vector3(prev.x,Beach.grade(prev)+.341,prev.y),.06,WOOD)
	for k in 412:
		var pos=Vector2(rng.randf_range(-22.7,-12.5),rng.randf_range(-69.,69.))
		var gap=absf(pos.y-Beach.lane_z(0 if pos.y< -17. else (2 if pos.y>17. else 1),pos.x))
		if gap<5.01:continue
		var surface=Beach.grade(pos)
		var center=Vector3(pos.x,surface-.09,pos.y)
		var tint=Color("877657").lerp(Color("c4b494"),rng.randf())
		if surface>4.1:tint=tint.lerp(Color("747245"),.75)
		var extent=rng.randf_range(.54,1.67)
		rock(center,extent*.47,extent,extent*.59,tint,rng.randf_range(-.35,.35))
	# Jagged strips follow the actual cliff face between the access cuts.
	for j in 111:
		var pos=Vector2(-16.39+sin(j*.51)*.86,-69.+1.26*j)
		if absf(pos.y-Beach.lane_z(0 if pos.y< -17. else (2 if pos.y>17. else 1),pos.x))<5.61:continue
		var y=Beach.grade(pos)
		var chalk=Color("b7a885").lerp(Color("827660"),rng.randf()*.65)
		rock(Vector3(pos.x,y-.28,pos.y),1.11,rng.randf_range(1.07,1.98),1.44,chalk,rng.randf_range(-.26,.26))

func dunes():
	# Wind-swept patches, not a uniformly green carpet on wet sand.
	for i in 530:
		var pos=Vector2(rng.randf_range(-35.,33.),rng.randf_range(-57.,57.))
		if pos.x< -27. and rng.randf()<.68:continue
		for j in 10:
			var v=pos+Vector2(rng.randf_range(-1.3,1.3),rng.randf_range(-2.3,2.3))
			if (v.x>Beach.FOOT and v.x<Beach.CREST and Beach.lane(v)>=0) or Beach.trench(v)<-.03:continue
			var root=Vector3(v.x,Beach.ground(v),v.y)
			var tint=Color("7c783e").lerp(Color("b7a453"),rng.randf())
			for k in 3:
				var d=Vector3(.064,0,0).rotated(Vector3.UP,rng.randf()*TAU)
				var tip=root+Vector3(rng.randf_range(.035,.205),rng.randf_range(.129,.424),rng.randf_range(-.13,.13))
				triangle(root-d,root+d,tip,tint*rng.randf_range(.64,1.02))
	for i in 820:
		var p=Vector2(rng.randf_range(Beach.SEA_LIMIT+14.,-29.),rng.randf_range(-57.,57.))
		if i%2:p.x=Beach.SEA_LIMIT+26.+4.7*sin(.153*p.y)+rng.randfn(.0,1.16)
		p.x+=Beach.inlet(p.y)*(1.-smoothstep(-96.,-30.,p.x))
		var at=Vector3(p.x,Beach.ground(p),p.y)
		var width=rng.randf_range(.027,.14)
		var length=rng.randf_range(.064,.291)
		if i%13==0:length*=5.1
		piece(at,Vector3(width,.63*width,length),Color("7a664c")*rng.randf_range(.41,1.38),rng.randf_range(-.68,.68))

func barriers(broken,initial=false):
	for site in Beach.BREAKERS:
		rng.seed=440606+site.x*263+site.y
		if not broken.has(Vector2(site.x,site.y)):
			obstacle(site,initial)
			continue
		for i in 12:
			var q=Vector3(site.x+rng.randf_range(-.82,.82),.08,site.y+rng.randf_range(-2.1,2.1))
			piece(q,Vector3(.135,.15,.89),RUST,i*.76)

func populate(parent,s):
	rng.seed=440606
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	soil.fill(Color(0.,0.,0.,0.))
	for i in Beach.BUNKERS:pillbox(Beach.SECTIONS[i])
	for item in Beach.SEAWALL:block(item)
	for item in Beach.SPURS:spur(item)
	finish(parent,"Breakwater")
	trench_art(parent)
	finish(parent,"TrenchBoards")
	bluff()
	finish(parent,"CliffFace")
	barriers({},true)
	finish(parent,"SeaObstacles")
	for i in Beach.WRECKS.size():
		var row=Beach.WRECKS[i]
		craft(Vector3(row[0],0,row[1]),row[2],row[3],-Beach.YAW[i],true)
	for i in 3:
		var z=Beach.BOAT_LANES[i]
		craft(Vector3(Beach.SEA_LIMIT-7.5-i*.41+Beach.inlet(z),0,z),12.9,4.25,[.09,-.12,.16][i],false)
	for row in Beach.CRATERS+Beach.OUTER:
		var c=Vector2(row.x,row.y)
		brush(c,c,row.z*1.38,Color(.67,.51,.84,1.))
		for j in 22:
			var edge=c+Vector2.from_angle(TAU*j/22.)*row.z*rng.randf_range(.78,1.19)
			piece(Vector3(edge.x,Beach.ground(edge),edge.y),Vector3(.21,.094,.19),Color("775941")*rng.randf_range(.58,1.21),rng.randf()*PI)
	finish(parent,"Shoreline")
	dunes()
	finish(parent,"DuneGrass")
	soil.generate_mipmaps()
