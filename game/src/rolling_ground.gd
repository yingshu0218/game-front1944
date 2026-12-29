extends RefCounted
## Stable, two-metre survey shared by movement, the terrain mesh, spotters and fire.
## Heights are relative to the old road bed. Trenches and craters are local cuts.
const WEST=-348.
const EAST=-60.
const SOUTH=84.
const COLUMNS=145
const ROWS=85
const Holes=preload("res://src/shellholes.gd")
var heights=PackedFloat32Array()
var upper=PackedFloat32Array()
var peak:=.0

# Each stroke describes a shoulder or hollow in local axes. End the shoulders
# with zero slope. Level the existing farmyards without moving any buildings.
func _init(strokes:Array,yards:Array=[]):
	heights.resize(COLUMNS*ROWS)
	upper.resize(heights.size())
	for row in strokes:
		var a=Vector2.from_angle(row[4])/row[2]
		var b=Vector2.from_angle(row[4]).orthogonal()/row[3]
		var extent=maxf(row[2],row[3])
		for j in range(maxi(1,floori((row[1]-extent+SOUTH)*.5)),mini(ROWS-1,ceili((row[1]+extent+SOUTH)*.5))):
			for i in range(maxi(1,floori((row[0]-extent-WEST)*.5)),mini(COLUMNS-1,ceili((row[0]+extent-WEST)*.5))):
				var d=Vector2(WEST+i*2.-row[0],j*2.-SOUTH-row[1])
				var r=1.-Vector2(a.dot(d),b.dot(d)).length_squared()
				if r>.0:heights[i+j*COLUMNS]+=row[5]*r*r
	for j in ROWS:
		for i in COLUMNS:
			var key=i+j*COLUMNS
			var p=Vector2(WEST+i*2.,j*2.-SOUTH)
			var fade=smoothstep(.0,16.,minf(SOUTH-absf(p.y),minf(p.x-WEST,EAST-p.x)))
			for box:Rect2 in yards:
				fade*=smoothstep(0.,12.,p.distance_to(p.clamp(box.position,box.end)))
			heights[key]*=fade
			peak=maxf(peak,heights[key])
	# Separable dilation. At the centre of an eight-metre ray segment the
	# nearest sample plus three cells covers all four interpolants at either end.
	var across=heights.duplicate()
	for j in ROWS:
		for i in COLUMNS:
			var key=i+j*COLUMNS
			for x in range(maxi(0,i-3),mini(COLUMNS,i+4)):
				across[key]=maxf(across[key],heights[x+j*COLUMNS])
	for j in ROWS:
		for i in COLUMNS:
			var key=i+j*COLUMNS
			for z in range(maxi(0,j-3),mini(ROWS,j+4)):
				upper[key]=maxf(upper[key],across[i+z*COLUMNS])

func grade(p:Vector2)->float:
	if p.x<=WEST or p.x>=EAST or absf(p.y)>=SOUTH:return .0
	var x=(p.x-WEST)*.5
	var z=(p.y+SOUTH)*.5
	var i=mini(int(x),COLUMNS-2)
	var j=mini(int(z),ROWS-2)
	var idx=i+j*COLUMNS
	return lerpf(lerpf(heights[idx],heights[idx+1],x-i),lerpf(heights[idx+COLUMNS],heights[idx+COLUMNS+1],x-i),z-j)

func ceiling(p:Vector2)->float:
	var x=clampi(roundi((p.x-WEST)*.5),0,COLUMNS-1)
	var z=clampi(roundi((p.y+SOUTH)*.5),0,ROWS-1)
	return upper[x+z*COLUMNS]

# Crests can hide the next fold. The same fractional stop feeds the fog fan.
func horizon(a:Vector2,b:Vector2,eye:float,head:float)->float:
	if minf(eye,head)>peak or minf(a.x,b.x)>=EAST or maxf(a.x,b.x)<=WEST:return 1.
	var n=maxi(1,ceili(a.distance_to(b)*.125))
	var rise=(head-eye)/n
	var step=(b-a)/n
	for j in n:
		var h=eye+rise*j
		var p=a+step*j
		if ceiling(p+.5*step)<minf(h,h+rise):continue
		for i in 5:
			var t=i*.2
			if grade(p+step*t)>h+rise*t:return (j+t)/n
	return 1.

func impact(a:Vector3,b:Vector3,profile:Callable,lip:float):
	if minf(a.y,b.y)>peak+lip:return null
	if minf(a.x,b.x)>=EAST or maxf(a.x,b.x)<=WEST:
		if minf(a.y,b.y)>=lip:return null
		return Holes.earth_hit(a,b,profile,lip)
	var count=maxi(1,ceili(a.distance_to(b)*.125))
	var step=(b-a)/count
	for i in count:
		var start=a+step*i
		var end=start+step
		var mid=(start+end)*.5
		var cap=ceiling(Vector2(mid.x,mid.z))+lip
		if minf(start.y,end.y)>=cap:continue
		var hit=Holes.earth_hit(start,end,profile,cap)
		if hit!=null:return hit
	return null

# The near-camera grass uses a compact, linearly filtered copy of the survey.
func texture()->ImageTexture:
	var bytes=PackedByteArray()
	bytes.resize(heights.size()*2)
	for i in heights.size():
		var v=roundi(32768.+4096.*heights[i])
		bytes[i*2]=v>>8
		bytes[i*2+1]=v&255
	return ImageTexture.create_from_image(Image.create_from_data(COLUMNS,ROWS,false,Image.FORMAT_RG8,bytes))
