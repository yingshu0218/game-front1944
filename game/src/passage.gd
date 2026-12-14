extends RefCounted
## Everyone proposes motion before anyone is steered. Work with both sides of
## each pair, including pairs that straddle a cell boundary. Only near neighbours
## are retained for the short second pass. Units on a stretcher share its path.
const CELL=2.65
const NEAR=1.47
const NEIGHBORS=[Vector2i(-1,-1),Vector2i(0,-1),Vector2i(1,-1),Vector2i(-1,0),Vector2i.ZERO,Vector2i(1,0),Vector2i(-1,1),Vector2i(0,1),Vector2i(1,1)]
var bins={}
var nearby=[]
var people=[]

func begin():
	bins.clear()
	nearby.clear()
	people.clear()

func admit(s,u,m):
	if m.lost or m.on_bed:return
	var v:Vector2=m.at-m.prev
	m.bias=Vector2.ZERO
	m.avoidance=Vector2.ZERO
	m.free_step=1. if v.length_squared()>.0004 else .18
	if m.farewell_until>s.tick or m.hand>0 or m.job!=0 or m.down>.04 or m.wounded>0. or u.waiting or u.dug or u.entrench>0. or m.yielding:
		m.free_step=0.
	if m.settled or m.brace>.3:m.free_step*=.22
	if v.length_squared()>.64:m.free_step=0.
	m.gap=.39 if m.motion.y<.46 else .53
	var cell=Vector2i((m.at/CELL).floor())
	for delta in NEIGHBORS:
		var list=bins.get(cell+delta)
		if list==null:continue
		for other in list:
			var diff:Vector2=m.at-other.at
			var d2=diff.length_squared()
			if d2>CELL*CELL or m.free_step+other.free_step<.01:continue
			if d2<NEAR*NEAR:
				nearby.append(m)
				nearby.append(other)
			# Closest approach along the two intended paths over the next third
			# of a second. At an exact tie each walker keeps to the same side.
			var velocity:Vector2=v-(other.at-other.prev)
			var r2=velocity.length_squared()
			if r2<.0016:continue
			var eta=-diff.dot(velocity)/r2
			if eta<0. or eta>3.6:continue
			var perp=velocity.orthogonal()/sqrt(r2)
			var lateral=diff.dot(perp)
			if absf(lateral)>1.11:continue
			var direction=signf(lateral) if absf(lateral)>.128 else 1.
			var steer=perp*direction
			var hurry=1.-smoothstep(.2,4.6,eta)
			var risk=(1.-smoothstep(.22,1.11,absf(lateral)))*(.46+.54*hurry)
			var response=steer*risk
			m.avoidance+=response
			other.avoidance-=response
	if not bins.has(cell):bins[cell]=[]
	bins[cell].append(m)
	people.append(m)

func shift(s,m,delta:Vector2):
	if delta.length_squared()<.000001:return
	var q=m.at+delta
	if s.valid(q):m.at=q
	elif s.valid(Vector2(q.x,m.at.y)):m.at.x=q.x
	elif s.valid(Vector2(m.at.x,q.y)):m.at.y=q.y

func solve(s):
	for m in people:
		m.old_passing=m.passing
		m.was_lean=m.lean
		m.passing=move_toward(m.passing,0.,.195)
		m.lean=move_toward(m.lean,0.,.157)
		if m.free_step<.01:continue
		var request:Vector2=m.avoidance.limit_length()
		var right=Vector2.from_angle(m.heading).orthogonal()
		var side=right.dot(request)
		var walk:Vector2=m.at-m.prev
		if request.length_squared()>.007:
			m.passing=maxf(m.passing,minf(request.length()*1.64,m.old_passing+.36))
			m.lean=lerpf(m.was_lean,clampf(side*1.89,-1.,1.),.53)
		var tangent=request-walk.normalized()*maxf(0.,request.dot(walk.normalized()))
		var travel=tangent*minf(.224,walk.length()*.58)*m.free_step
		shift(s,m,travel)
	# Relax remaining short distances symmetrically. Stop pairs exchanging
	# sides between consecutive ticks even if their proposed steps crossed.
	for iteration in 2:
		for k in range(0,nearby.size(),2):
			var a=nearby[k]
			var b=nearby[k+1]
			var delta:Vector2=a.at-b.at
			var clearance=a.gap+b.gap
			var r=delta.length_squared()
			if r>=clearance*clearance:continue
			var dist=sqrt(r)
			var n=delta/maxf(.0001,dist)
			var old:Vector2=a.prev-b.prev
			if old.dot(delta)<.0 and old.length_squared()>.21:
				n=old.normalized()
				dist=delta.dot(n)
			elif dist<.0001:n=Vector2.from_angle(a.gait+b.gait)
			var correction=n*minf(.49,(clearance-dist)*.974)/(a.free_step+b.free_step)
			a.bias+=correction*a.free_step
			b.bias-=correction*b.free_step
		for m in people:
			if m.bias==Vector2.ZERO:continue
			shift(s,m,m.bias.limit_length(.244 if iteration==0 else .128))
			if m.bias.length_squared()>.0025 and m.free_step>.5:
				m.passing=maxf(m.passing,minf(.85,m.old_passing+.26))
			m.bias=Vector2.ZERO
