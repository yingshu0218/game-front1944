extends RefCounted
## Bake field boundaries, shale and storm-felled timber into the existing
## cover mesh. All dimensions are local to the physical face of the obstacle.
var out:SurfaceTool
var rng:RandomNumberGenerator
var foot:Vector3
var frame:Basis

func _init(surface:SurfaceTool,random:RandomNumberGenerator):
	out=surface
	rng=random

func face(a:Vector3,b:Vector3,c:Vector3,tint:Color,outward:Vector3):
	var n=(c-a).cross(b-a)
	if n.length_squared()<.0000000001:return
	var flip=n.dot(outward)<.0
	out.set_normal(frame*((-n if flip else n).normalized()))
	out.set_color(tint.srgb_to_linear().lerp(tint,.26))
	out.add_vertex(foot+frame*a)
	out.add_vertex(foot+frame*(c if flip else b))
	out.add_vertex(foot+frame*(b if flip else c))

# Fractured stones have a wider buried foot and an off-centre crown.
func slab(p:Vector3,size:Vector3,tint:Color,cut=false):
	var turn=rng.randf_range(-.08,.08) if cut else rng.randf_range(-.22,.22)
	var lower=PackedVector3Array()
	var upper=PackedVector3Array()
	var peak=p+Vector3(.09*size.x,size.y*.51,-.08*size.z)
	for i in 7:
		var a=i*TAU/7.+turn
		var x=cos(a)
		var z=sin(a)
		if cut:
			x=signf(x)*pow(absf(x),.24)
			z=signf(z)*pow(absf(z),.24)
		var r=Vector3(size.x*x,.0,size.z*z)*rng.randf_range(.46,.55)
		lower.append(p+r-Vector3.UP*size.y*.54)
		upper.append(p+r*(.95 if cut else rng.randf_range(.66,.95))+Vector3.UP*size.y*rng.randf_range(.29,.48))
	for i in 7:
		var j=(i+1)%7
		var shade=tint*rng.randf_range(.84,1.07)
		var normal=lower[i]+lower[j]-2.*p
		normal.y=.0
		face(lower[i],lower[j],upper[j],shade,normal)
		face(lower[i],upper[j],upper[i],shade*.93,normal)
		face(upper[i],upper[j],peak,tint*1.1,Vector3.UP)

func limb(a:Vector3,b:Vector3,start:float,end:float,bark:Color,sides=5):
	var axis=a.direction_to(b)
	var u=axis.cross(Vector3.RIGHT if absf(axis.x)<.8 else Vector3.UP).normalized()
	var v=axis.cross(u)
	for i in sides:
		var t=TAU*i/sides
		var x=u*cos(t)+v*sin(t)
		var y=u*cos(t+TAU/sides)+v*sin(t+TAU/sides)
		var tint=bark*(.84+.18*(x.y+y.y)*.5+.09*(i%3))
		face(a+x*start,a+y*start,b+y*end,tint,x+y)
		face(a+x*start,b+y*end,b+x*end,tint,x+y)
		if start>.045:face(a,a+x*start,a+y*start,Color("947356"),-axis)
		if end>.045:face(b,b+y*end,b+x*end,Color("b38b5f"),axis)

func boundary(w:float,l:float,h:float):
	# Rough coursing with through-stones and a broken line of coping stones.
	slab(Vector3(0.,-.09,0.),Vector3(w,.71,l),Color("5e5847"),true)
	for row in 4:
		var count=6+row%2
		var step=l/count
		for i in count:
			var y=.16+row*(h-.29)/3.
			var p=Vector3(rng.randf_range(-.066,.066),y,(i+.5)*step-l*.5)
			var c=Color("696152").lerp(Color("a89e87"),rng.randf())
			slab(p,Vector3(w*(.96-row*.048),.32,step*1.04),c,true)
	for end in [-1.,1.]:
		for i in 4:
			slab(Vector3(rng.randf_range(-.54,.54),.064,(l*.5+rng.randf_range(.0,.56))*end),Vector3(.33,.23,.36),Color("827664"))

func bank(w:float,l:float):
	# A low earth bank with pollarded stems and interwoven hawthorn.
	var wood=Color("51412e")
	for i in 6:
		var z=(i+.5)*l/6.-l*.5
		slab(Vector3(0.,.12,z),Vector3(w,1.02,1.58),Color("62563c")*rng.randf_range(.73,1.1),true)
		var root=Vector3(rng.randf_range(-.15,.15),.23,z)
		var top=root+Vector3(rng.randf_range(-.15,.15),rng.randf_range(.85,1.25),rng.randf_range(-.14,.14))
		limb(root,top,.099,.048,wood)
		for j in 4:
			var a=root.lerp(top,rng.randf_range(.26,.78))
			var end=a+Vector3(rng.randf_range(-.44,.44),rng.randf_range(.21,.58),rng.randf_range(-.66,.66))
			limb(a,end,.045,.013,wood,4)
			limb(a.lerp(end,.61),end+Vector3(.11,.07,.29),.018,.004,wood,3)
	for j in 5:
		var a=Vector3(.22 if j%2 else -.22,.51+.093*j,-l*.49)
		limb(a,a+Vector3(.05,rng.randf_range(-.11,.13),l*.98),.087,.046,wood*1.19)

func windfall(l:float):
	var bark=Color("574131")
	var side=1. if rng.randf()<.5 else -1.
	# Two fallen trunks and a lodged section with a torn, exposed root fan.
	for j in 3:
		var a=Vector3([-.36,.3,.17][j],.14+.385*(j/2),side*(-l*.5+.055*j))
		var b=Vector3([-.17,.32,-.27][j],.23+.49*(j/2),side*(l*.5-.14*j))
		limb(a,b,.35-.025*j,.238,bark*rng.randf_range(.74,1.24),9)
		for k in 5:
			var p=a.lerp(b,rng.randf_range(.08,.9))
			var dir=Vector3(1. if k%2 else -1.,rng.randf_range(.23,.87),rng.randf_range(-.54,.62))
			limb(p,p+dir*.51,.095,.033,bark)
		if j==0:
			for k in 6:
				var tip=a+Vector3(.68*cos(k*1.04),rng.randf_range(.37,1.08),rng.randf_range(-.23,.29))
				limb(a,tip,.144,.043,bark*.77)
				limb(tip.lerp(a,.46),tip+Vector3(.37,-.14,.12),.063,.012,bark*.69)

func outcrop(w:float,l:float,h:float):
	# Overlapping tilted beds rather than a stack of identical cubes.
	var stone=Color("514e41").lerp(Color("747064"),rng.randf())
	slab(Vector3(.0,.08,.0),Vector3(w,1.25,l),stone*.73,true)
	for j in 4:
		var z=(j-1.5)*l*.22
		var size=1.-.24*absf(j-1.5)-rng.randf_range(.0,.22)
		var y=h*size
		var c=stone.lerp(Color("80765c"),rng.randf()*.4)
		slab(Vector3(.0,.47,z),Vector3(w*.97,y*1.12,l*.48),c)
		slab(Vector3(rng.randf_range(-.24,.22),.38+y*.54,z+.11),Vector3(w*size,.38,l*.42),c*.94)
	for j in 10:
		var z=rng.randf_range(-l*.54,l*.54)
		var p=Vector3(.78 if j%2 else -.71,.057,z)
		slab(p,Vector3(.44,rng.randf_range(.17,.46),.47),stone*.8)

func build(kind:int,at:Vector3,size:Vector2,height:float):
	frame=Basis(Vector3.UP,PI*.5 if size.x>size.y else .0)
	foot=at
	var w=minf(size.x,size.y)
	var l=maxf(size.x,size.y)
	match kind:
		4:boundary(w,l,height)
		5,8:bank(w,l)
		6,9:windfall(l)
		7:outcrop(w,l,height)


func orchard(map):
	var margins=preload("res://src/field_margins.gd")
	frame=Basis.IDENTITY
	for t in margins.ORCHARD:
		rng.seed=34361+int(t[0])*12+int(t[1])
		var at=Vector2(t[0],t[1])
		foot=Vector3(at.x,map.grade(at),at.y)
		var bark=Color("423728").lerp(Color("726250"),rng.randf())
		var knot=Vector3(rng.randf_range(-.31,.32),rng.randf_range(1.6,2.47),rng.randf_range(-.19,.22))
		limb(Vector3.DOWN*.28,knot,.33,.195,bark,7)
		for i in 6:
			var angle=i*2.39+rng.randf_range(-.21,.21)
			var dir=Vector3(cos(angle),.0,sin(angle))
			limb(knot*.25,dir*.69-Vector3.UP*.14,.145,.065,bark)
			var a=knot*(.74+.053*i)
			var elbow=a+dir*rng.randf_range(.71,1.26)+Vector3.UP*rng.randf_range(.61,1.22)
			limb(a,elbow,.124,.074,bark)
			for j in 3:
				var d=dir.rotated(Vector3.UP,j*.91-.87)
				var tip=elbow+d*rng.randf_range(.34,1.23)+Vector3.UP*rng.randf_range(.45,1.46)
				limb(elbow,tip,.063,.021,bark,4)
				var split=elbow.lerp(tip,.57)
				limb(split,tip+dir.rotated(Vector3.UP,1.33)*.47,.034,.008,bark,3)
				limb(tip,tip+Vector3.UP*.56+d*.23,.021,.006,bark,3)
	# Coarse grasses trace old boundary ditches between solid sections.
	for path in margins.LINES:
		for j in range(1,path.size()):
			var a=Vector2(path[j-1][0],path[j-1][1])
			var b=Vector2(path[j][0],path[j][1])
			for i in int(a.distance_to(b)*1.62):
				var p=a.lerp(b,rng.randf())+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(.02,.92)
				tuft(map,p,rng.randf_range(.14,.57),false)

func tuft(map,p:Vector2,scale:float,wild:bool):
	var c=Color("51442e").lerp(Color("887554"),rng.randf())
	if wild:c=Color("393b1d").lerp(Color("5a542f"),rng.randf())
	foot=Vector3(p.x,map.ground(p)-.03,p.y)
	for i in 8:
		var dir=Vector3(cos(i*2.39),.0,sin(i*2.39))
		var end=dir*rng.randf_range(.36,1.31)*scale+Vector3.UP*scale*rng.randf_range(.45,1.15)
		var w=Vector3(dir.z,.0,-dir.x)*.17*scale
		face(-w,w,end,c,dir)
		face(-w,w,end,c*.91,-dir)

func fringe(map,site:Vector3i,span:Vector2,wild:bool):
	rng.seed=126761+site.x*171+site.y
	frame=Basis.IDENTITY
	var c=Vector2(site.x,site.y)
	var axis=Vector2.DOWN if span.y>span.x else Vector2.RIGHT
	var side=axis.orthogonal()
	var half=maxf(span.x,span.y)*.5
	for i in 18:
		var p=c+axis*rng.randf_range(-half-.9,half+.9)+side*rng.randf_range(.5,1.24)*(-1. if i%2 else 1.)
		tuft(map,p,rng.randf_range(.19,.59),wild)
	if site.z in [6,7,9]:
		# Flakes and splinters taper out at ground level around the solid core.
		for i in 23:
			var p=c+axis*rng.randf_range(-half-1.9,half+1.9)+side*rng.randf_range(-2.,2.)
			foot=Vector3(p.x,map.ground(p),p.y)
			if site.z==7:
				var w=rng.randf_range(.1,.57)
				slab(Vector3.ZERO,Vector3(w,w*.51,w*1.35),Color("615946")*rng.randf_range(.65,1.25))
			else:
				var offset=Vector3(rng.randf_range(-.36,.38),.06,rng.randf_range(-.57,.57))
				limb(Vector3.UP*.023,offset,.052,.026,Color("503b24"),4)
