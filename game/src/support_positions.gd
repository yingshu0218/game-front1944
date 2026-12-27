extends RefCounted
## A formation-relative deployment survey. Only friendly infantry, public
## terrain and the assigned sector are inputs. There is no enemy roster scan.
var axis=Vector2.RIGHT
var across=Vector2.DOWN
var rear=INF
var left=INF
var right=-INF
var gun_side=.0
var friendly:int

func _init(s,team:int):
	friendly=team
	for u in s.groups[team]:
		if u.kind!=s.Roster.INF or u.station or u.aboard:continue
		if not is_finite(rear):
			axis=Vector2.from_angle(u.facing)
			across=axis.orthogonal()
		rear=minf(rear,u.pos.dot(axis))
		left=minf(left,u.pos.dot(across))
		right=maxf(right,u.pos.dot(across))

func flank(p:Vector2)->float:
	return -1. if p.dot(across)<(left+right)*.5 else 1.

# Prefer a lane overlooking more than one approach. An indirect weapon
# needs rear space and a clear launch arc, not a view of the enemy.
func view(s,x,p:Vector2,height:float)->float:
	var score=.0
	var start=x.p3(s,p,height)
	for sector in [left,(left+right)*.5,right]:
		var q=axis*(rear+67.)+across*sector
		if x.visible(s,start,x.p3(s,q,1.25)):score+=5.
		elif x.visible(s,start,x.p3(s,p.lerp(q,.51),1.3)):score+=1.5
	return score

func find(s,x,kind:int,hint:Vector2,layout:Array,vehicle=null)->Vector2:
	if not is_finite(rear):return Vector2.INF
	var tube=kind==x.MORTAR
	var tank=vehicle!=null
	var preferred=flank(hint) if gun_side==.0 else -gun_side
	var best=-INF
	var place=Vector2.INF
	var depth=18. if tube else (22. if tank else 6.)
	var yaw=axis.angle()
	# Try the shoulders of the deployed line before moving inward.
	for sign_side in [preferred,-preferred]:
		var edge=left if sign_side<.0 else right
		for offset in [8.,13.,4.,18.,.0,-5.]:
			for shift in [.0,5.,-4.,10.]:
				var p=axis*(rear-depth-shift)+across*(edge+sign_side*offset)
				var score=-.47*absf(offset-8.)-.27*absf(shift)
				if sign_side==preferred:score+=5. if tube else 1.8
				if offset<2.:score-=9.
				if score+(0. if tube else 15.)<=best or not s.valid(p):continue
				if tank:
					if not vehicle.orders.hull_clear(s,x,vehicle,p,yaw,true):continue
				elif not x.fits(s,p,yaw,layout):continue
				# Keep room for crew traffic, the barrel and a pivoting hull.
				var clear=true
				for c in x.posts:
					if c.team==friendly:
						if c.at.distance_squared_to(p)<10.**2:clear=false
				if not clear:continue
				if tube:
					var base=x.p3(s,p,.0)
					var frame=Basis(Vector3.UP,-yaw)
					if s.grenades.obstruction(base+frame*x.MORTAR_FOOT,base+frame*x.MORTAR_LIP)!=null:continue
				else:score+=view(s,x,p,2.55 if tank else 1.21)
				if score<=best:continue
				best=score
				place=p
	if place.is_finite() and kind==x.HMG:gun_side=flank(place)
	return place
