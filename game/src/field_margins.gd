extends RefCounted
## Worn turf, hedgerow shadows and wheel ruts on the western approaches.
## Texture axes run from (-352,-80) to (-32,80). No physics or RNG state.
const SCALE=4.
const ORIGIN=Vector2(-352,-80)
const ORCHARD=[
	[-291,-34,1.],[-287,-16,.9],[-283,-13,.9],[-285,42,1.],[-273,9,.8],
	[-268,11,1.],[-262,-31,.8],[-265,-36,1.],[-252,10,.87],[-254,25,.85],
	[-237,-30,1.],[-228,-15,.93],[-216,-10,.8],[-217,20,1.],[-212,21,.95],
	[-199,-3,.91],[-194,8,.88],[-191,25,1.],[-171,17,.86],[-168,20,1.],
	[-159,-25,1.],[-153,27,.8],[-152,30,.87]]
const LINES=[
	[[-300,-50],[-292,-39],[-289,-29],[-287,-16],[-282,-12],[-273,-11]],
	[[-294,50],[-285,36],[-284,25],[-284,15]],
	[[-280,6],[-269,10],[-265,21],[-258,22],[-251,20],[-253,10]],
	[[-286,-31],[-262,-31],[-260,-23],[-263,-7]],
	[[-250,-25],[-231,-27],[-227,-21],[-224,-8],[-201,-12]],
	[[-231,39],[-229,31],[-219,20],[-195,22],[-196,10],[-190,10]],
	[[-181,-36],[-163,-35],[-160,-16],[-158,-8]],
	[[-190,24],[-171,17],[-164,26],[-151,27],[-140,33]],
	[[-170,4],[-167,11],[-168,21]],[[-145,12],[-137,17]],
	[[-93,12],[-93,23],[-96,32]],[[-87,-22],[-88,-14],[-74,-10]]]
const CART=[
	[[-362,1],[-328,2.5],[-296,.4],[-275,-1],[-248,1],[-217,.2],[-204,.1]],
	[[-266,0],[-257,-5],[-254,-12],[-244,-18],[-242,-30],[-240,-53],[-234,-78]],
	[[-230,1],[-235,9],[-236,22],[-225,30],[-208,26],[-201,30],[-200,48]],
	[[-191,-22],[-186,-12],[-178,-7],[-176,1]]]
var mask=Image.create_empty(1280,640,false,Image.FORMAT_RGBA8)

func line(a:Vector2,b:Vector2,radius:float,ink:Color):
	a=(a-ORIGIN)*SCALE
	b=(b-ORIGIN)*SCALE
	var r=radius*SCALE
	var lo=Vector2i((a.min(b)-Vector2.ONE*r).floor().max(Vector2.ZERO))
	var hi=Vector2i((a.max(b)+Vector2.ONE*r).ceil().min(Vector2(1279,639)))
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			var p=Vector2(x+.5,y+.5)
			var d=p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,a,b))
			if d>r*r:continue
			var v=ink*(1.-smoothstep(.05,1.,d/(r*r)))
			var prev=mask.get_pixel(x,y)
			mask.set_pixel(x,y,Color(maxf(v.r,prev.r),maxf(v.g,prev.g),maxf(v.b,prev.b),maxf(v.a,prev.a)))

func trail(points:Array,cart:bool):
	for j in range(1,points.size()):
		var a=Vector2(points[j-1][0],points[j-1][1])
		var b=Vector2(points[j][0],points[j][1])
		if cart:
			var before=points[maxi(0,j-2)]
			var after=points[mini(points.size()-1,j+1)]
			var n=maxi(2,ceili(a.distance_to(b)*.33))
			var prev=a
			for i in range(1,n+1):
				var p=a.cubic_interpolate(b,Vector2(before[0],before[1]),Vector2(after[0],after[1]),float(i)/n)
				var side=prev.direction_to(p).orthogonal()*.81
				line(prev,p,2.1,Color(.12,.07,.12,.0))
				for d in [-1.,1.]:line(prev+side*d,p+side*d,.45,Color(.0,.18,.74,.0))
				prev=p
		else:
			line(a,b,2.36,Color(.46,.13,.0,.72))
			line(a,b,.65,Color(.75,.23,.0,.86))

func bake(s)->ImageTexture:
	mask.fill(Color(.0,.0,.0,.0))
	if s.scenario==s.VILLAGE:
		for path in LINES:trail(path,false)
		for path in CART:trail(path,true)
		for item in ORCHARD:
			var at=Vector2(item[0],item[1])
			var top=at+Vector2(-3.6,-5.5)*item[2]
			line(at,at,2.5,Color(.91,.78,.0,.8))
			line(at,top,.42,Color(.0,.88,.0,.0))
			line(top.lerp(at,.23),top,2.4,Color(.0,.41,.0,.0))
			for i in 5:
				var edge=top+Vector2.from_angle(i*2.39)*2.5
				line(at.lerp(top,.51),edge,.26,Color(.0,.54,.0,.0))
	elif s.scenario==s.PINE:
		trail(s.site.TRACK,true)
	else:
		for path in [[[-294,3],[-263,-1],[-248,-7],[-225,1],[-203,3]],[[-212,3],[-193,-3],[-175,5],[-148,8],[-130,-1],[-104,6],[-94,6]]]:
			trail(path,true)
	for site in s.roadside:
		if site.x>=-70:continue
		var span=s.Road.SPANS[site.z]
		var half=(Vector2.RIGHT if span.x>span.y else Vector2.DOWN)*(maxf(span.x,span.y)*.5-.26)
		var c=Vector2(site.x,site.y)
		var shade=Vector2(-.87,-1.35)*s.Road.HEIGHTS[site.z]
		line(c-half,c+half,2.28,Color(.96,.52,.0,.65))
		line(c-half,c+half,.97,Color(.9,.94,.0,.87))
		line(c-half+shade,c+half+shade,1.08,Color(.0,.54,.0,.0))
	mask.generate_mipmaps()
	return ImageTexture.create_from_image(mask)
