extends RefCounted
## A continuous place to stand along one face of a finite obstacle.
## Search windows only accelerate the spatial index. They are narrower than
## two touching actors' centre distance, so one handle per window suffices.
const RADIUS=.39
const LOW_RADIUS=.53
const MIN_SCALE=.96
const WINDOW=2.*RADIUS*MIN_SCALE
const EDGE=.06
const CLEARANCE=.12
# A voluntary post leaves room between bodies for turning or going low.
# Physical capacity and emergency shelter still use CLEARANCE.
const INTERVAL=1.
const GROUP_INTERVAL=2.1-2.*RADIUS*MIN_SCALE
const POST_GAP=2.*RADIUS*MIN_SCALE+INTERVAL
const ARRIVAL=.05

var center:Vector2
var along:Vector2
var half:float
var normal:Vector2
var depth:float
var slots=PackedInt32Array()
var occupied={} # index -> Vector2(projected centre, collision radius)

class Interval:
	var front
	var lo:float
	var hi:float
	var anchor:Vector2
	func _init(owner,start:float,end:float,p:Vector2):
		front=owner
		lo=start
		hi=end
		anchor=p

func _init(p:Vector2,tangent:Vector2,length:float,outward:Vector2,offset:float):
	normal=outward
	depth=offset
	center=p
	along=tangent
	half=length*.5

func hold(id:int,p:Vector2,radius:float):
	occupied[id]=Vector2((p-center).dot(along),radius)

# Cut the footprint of every current or incoming neighbour out of the
# interval. A soldier changing posture can check his own space in place.
func span(window:Interval,radius:float,focus:Vector2,owner:int=-1,spacing:float=CLEARANCE)->Vector2:
	var limit=half-radius-EDGE
	var left=-limit
	var right=limit
	# Clip the protected span at the near wall face. At oblique angles
	# a centre ray can hit stone while the outer shoulder is exposed.
	if focus.is_finite() and depth>.0:
		var from_wall=(center-focus).dot(normal)
		if from_wall<=depth:return Vector2.INF
		var t=depth/from_wall
		var shift=(focus-center).dot(along)*t
		left=maxf(left,(EDGE-half-shift)/(1.-t)+radius)
		right=minf(right,(half-EDGE-shift)/(1.-t)-radius)
	for id in occupied:
		if id==owner:continue
		var other:Vector2=occupied[id]
		var clearance=radius+other.y+spacing
		if other.x<=window.lo:left=maxf(left,other.x+clearance)
		elif other.x>=window.hi:right=minf(right,other.x-clearance)
		else:return Vector2.INF
	return Vector2(left,right)

# Project a circular order onto the usable face, including rotated walls.
# Keep the endpoint just inside the circle despite float rounding.
func within(origin:Vector2,reach:float)->Vector2:
	var offset=origin-center
	var r2=reach*reach-offset.dot(normal)**2
	if r2<=.0:return Vector2.INF
	var extent=sqrt(r2)-.001
	var x=offset.dot(along)
	return Vector2(x-extent,x+extent)

func fit(window:Interval,projection:float,radius:float,focus:Vector2,spacing:float=CLEARANCE,allowed:Vector2=Vector2(-INF,INF))->Vector2:
	var free=span(window,radius,focus,-1,spacing)
	var left=maxf(free.x,allowed.x)
	var right=minf(free.y,allowed.y)
	var lo=maxf(left,window.lo)
	var hi=minf(right,window.hi)
	if lo>hi:return Vector2.INF
	# Avoid stranding two half-width gaps on either side of the first man.
	# Retain a continuous range of choices and never move a posted neighbour.
	var pitch=2.*maxf(radius,RADIUS*1.04)+spacing
	var room=floori((right-left)/pitch)
	var p=clampf(projection,lo,hi)
	if room>0:
		var first=maxi(0,ceili(room+(lo-right)/pitch-.00001))
		var last=mini(room,floori((hi-left)/pitch+.00001))
		# Return the offset and a cost for a last-resort position.
		# It may still be the only spot with a clear approach.
		if first>last:return Vector2(p,1.15)
		var n=clampi(roundi((p-(left+right)*.5)/pitch+room*.5),first,last)
		p=clampf(p,maxf(lo,left+n*pitch),minf(hi,right-(room-n)*pitch))
	return Vector2(p,.0)
