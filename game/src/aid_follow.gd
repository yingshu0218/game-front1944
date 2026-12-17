extends RefCounted
const Roster=preload("res://src/roster.gd")
const STANDOFF=12.

# Use the living groups' current positions, not their destination markers.
# A single outlying order should not pull the aid group off the main route.
static func waiting_point(s,u):
	var axis=Vector2.RIGHT if u.team==0 else Vector2.LEFT
	var positions=[]
	var people=[]
	var middle=Vector2.ZERO
	for v in s.groups[u.team]:
		if v.kind!=Roster.INF or v.alive==0 or v.aboard:continue
		middle+=v.link.center
		positions.append(v.link.center.dot(axis))
		for m in v.people:
			if not m.lost and m.wounded<=0.:people.append(m.at)
	if positions.is_empty():return u.pos
	middle/=positions.size()
	positions.sort()
	var tail=maxf(positions[0],positions[positions.size()/2]-14.)
	var want=axis*(tail-STANDOFF)+Vector2.DOWN*middle.y
	var dest=u.pos
	var best=INF
	for behind in [0.,4.,8.,-3.]:
		for offset in [0.,-4.,4.,-8.,8.,-12.,12.]:
			var p=want+Vector2.DOWN*offset-axis*behind
			if not s.valid(p):continue
			var gap=INF
			for q in people:gap=minf(gap,p.distance_squared_to(q))
			var cost=p.distance_to(want)+.24*p.distance_to(u.pos)+maxf(.0,10.-sqrt(gap))*6.
			if not s.sight.clear(u.pos,p):cost+=6.
			if cost<best:
				best=cost
				dest=p
	return dest

static func plan(s,u):
	u.decision=s.tick+5
	if u.retreat>0. or u.medwork>0 or u.kind!=Roster.AID:return
	var best=INF
	var tag=-1
	var dest=u.pos
	for v in s.groups[u.team]:
		if v.aboard or v.hurt==0:continue
		for i in v.people.size():
			var m=v.people[i]
			if m.lost or m.wounded<=0. or (m.job!=0 and not s.relief.local_job(m)):continue
			var key=m.identity
			var cost=u.link.center.distance_to(m.at)+m.wounded*.62
			if not s.sight.clear(u.link.center,m.at):cost+=5.
			if key==u.link.patient:cost-=5.
			if cost<best:
				tag=key
				best=cost
				dest=m.at
	var changed=tag!=u.link.patient
	u.link.patient=tag
	u.care=tag!=-1
	var wait=false
	if u.care:
		# Keep walking around an obstruction until a real crew member can
		# take the job. A virtual anchor in range cannot deliver care.
		wait=s.relief.best_helper(s,u,dest,null)!=null and u.pos.distance_to(dest)<14.
	else:
		dest=waiting_point(s,u)
		wait=u.pos.distance_to(dest)<(1.1 if u.link.aid_gap<6. else (3.6 if u.path.is_empty() else 1.5))
	if wait:
		u.path.clear()
		u.dest=u.pos
		u.order="接近伤员" if u.care else "随队待命"
		return
	var order="赶往救护" if u.care else ("返回队后" if u.link.aid_gap<6. else "跟随步兵")
	if changed or u.path.is_empty() or u.dest.distance_to(dest)>2.6 or u.order=="重整":
		s.route(u,dest,order,true)
	else:u.order=order
