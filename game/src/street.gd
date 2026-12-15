extends RefCounted
## One village square. The short encounter runs the regular simulation,
## with a private clock and two real rosters. Cameras never touch game RNG.
const Org=preload("res://src/roster.gd")
const ORDER=[Org.SEMI,Org.US_COMPACT,Org.US_SUPPORT,Org.AUTO,Org.LIGHT, Org.LONG,Org.COMPACT,Org.SUPPORT]
const LENGTH=600
const EDGE=24.
const STOPS=30.
const OUTER=39.
const SLOTS=[
	Vector2(1.7,-.94),Vector2(.33,-2.61),Vector2(1.42,1.58),
	Vector2(-.35,3.55),Vector2(-1.63,.02),Vector2(-1.88,-1.69),
	Vector2(-.57,-.77),Vector2(-2.87,1.87),Vector2(-3.36,-2.67),
	Vector2(-.08,1.26),Vector2(-3.64,-.21),Vector2(-2.26,3.7)]
const CUTS=[0,16,28,74,86,100,119,151,185,217,247,276,310,342,374,409,441,472,504,534,558]
const ANGLES=[0,-1,0,1,6,7,5,2,-1,3,4,5,4,-1,7,0,6,2,1,5,-1]
const FIRST=[2,1,8,4,6,5,0,2]
var squads=[]
var victor=-1
var opening=0
var cue_no=-1
var auto_view=true
var wide=false
var side=0
var slot=0
var current=0
var variety=0
var offset=.0
var target=.0
var frame=0.
var close_scale=3.45
var speed=0
var moved=false
var marked_at=-200
var point=Vector2.ZERO
var held=false
var news=[null,null]
var follow_until=-1
var next_closeup=0
var first_down=-1
var notices=[0,0]
var companion_view=false
var incident=-1
var return_at=-1
var original=[]
var finished_at=-1
var partner=null
var partner_no=-1

var crossing=false
var cut_after=0

func setup(s,team,in_motion=false):
	crossing=in_motion
	s.units.clear()
	s.contact_system.vignette=true
	preload("res://src/street_props.gd").prepare(s)
	s.editing=false
	s.serial=0
	s.events.clear()
	s.dispatch.clear()
	for car in s.fleet.cars:
		car.auto=false
		car.active=false
		car.disabled=false
		car.eta=0.
		car.path.clear()
	s.fleet.mobile.clear()
	for t in 2:
		var sign0=1-2*t
		var start=Vector2(-46.,-3.1 if t==0 else -2.2) if crossing else Vector2(-OUTER,0.)
		var u=s.spawn(t,Org.INF,start*sign0,1)
		squads.append(u)
		u.auto=false
		u.edge=EDGE
		for i in u.people.size():
			var m=u.people[i]
			# A support role attached for the vignette only. Strength stays 12.
			if t==0 and i==8:Org.assign_support(u,true)
			var position_index=i
			if t==0 and i in [1,9]:position_index=10-i
			m.slot=SLOTS[position_index]*sign0
			m.at=s.nearest(u.pos+m.slot)
			m.prev=m.at
		if crossing:
			# Only the entry routes are staged. The same crowd solver, action
			# clock, reactions and contact rules decide how the actors move.
			u.cross_scene=true
			u.order="穿越街口"
			u.path=PackedVector2Array([
				Vector2(-38.3,-3.1)*sign0,Vector2(-38.6,2.9)*sign0,
				Vector2(-41.,1.8)*sign0,Vector2(-35.9,.0)*sign0,
				Vector2(-STOPS,.0)*sign0])
			u.dest=u.path[-1]
			s.behavior.reset_unit(u,s.tick)
			if t==1:u.stance=s.Pose.LOW
		else:
			s.move([u],Vector2(-STOPS*sign0,0.))
			u.arriving=true
	s.refresh_numbers()
	opening=team
	side=team
	slot=FIRST[team*5]
	current=team*5
	# Staging is complete. All actions, including aid, follow live rules.
	s.events.clear()

func available(m)->bool:
	return not m.lost and m.wounded<=0.

func count_for(k):
	var count=0
	for m in squads[int(k>=5)].people:
		if m.kit==ORDER[k] and available(m):count+=1
	return count

func choose(k,advance=false):
	var team=int(k>=5)
	var u=squads[team]
	var start=FIRST[k] if not advance else (slot+1)%u.people.size()
	for j in u.people.size():
		var n=(j+start)%u.people.size()
		var m=u.people[n]
		if m.kit==ORDER[k] and available(m):
			observe(team,n)
			return true
	return false

func observe(team,n):
	follow_until=-1
	incident=-1
	partner=null
	partner_no=-1
	finished_at=-1
	side=team
	slot=n
	wide=false
	current=ORDER.find(actor().kit)
	offset=.0
	close_scale=3.45
	target=angle_for(.52 if team==0 else .41)

func angle_for(angle):
	# View the south wall from the street side. No mid-shot flips.
	if side==1 and (actor().at.y>3. or actor().kit in [Org.COMPACT,Org.LONG]):
		return PI+angle
	return angle*(1-2*side)

func actor():
	return squads[side].people[slot]

func cycle(team,step0):
	var u=squads[team]
	for i in u.people.size():
		var n=posmod(slot+(i+1)*step0,u.people.size())
		if available(u.people[n]):
			observe(team,n)
			return true
	return false

func overview():
	follow_until=-1
	incident=-1
	partner=null
	partner_no=-1
	wide=true
	target=-.11
	offset=.0

func separation():
	var gap=INF
	for a in squads[0].people:
		if not available(a):continue
		for b in squads[1].people:
			if available(b):gap=minf(gap,a.at.distance_squared_to(b.at))
	return sqrt(gap)

# Fit both sides inside the free area above the lower controls, even when rotated.
func fit(yaw,aspect):
	var span=23.
	for u in squads:
		for m in u.people:
			if m.lost:continue
			var p=m.visible_at(frame).rotated(yaw)
			span=maxf(span,2.*(absf(p.x)+2.75)/aspect)
			span=maxf(span,2.1*(absf(p.y)+2.95))
	return span

# The optional companion shot has its own edit points. Selection changes
# only the camera; aid and the full encounter keep running on the same clock.
func find_partner(s):
	var a=actor()
	if a.job>0:
		for j in s.relief.jobs:
			if j.patient!=a or j.crew.is_empty():continue
			return j.crew[0]
	if partner and available(partner) and a.at.distance_squared_to(partner.at)<13.:return partner
	var best=10.5
	var found=null
	for m in squads[side].people:
		if m==a or not available(m) or m.hand==2:continue
		var distance=m.at.distance_squared_to(a.at)
		if m.look_at_point.distance_squared_to(a.at)<.04 and s.tick-m.look_at_tick<14:distance-=1.1
		if distance<best and s.sight.clear(m.at,a.at):
			found=m
			best=distance
	return found

func pair_shot(s,team,n):
	observe(team,n)
	incident=actor().hit_tick
	partner=find_partner(s)
	close_scale=4.15
	target=.27 if team==0 else -.28
	if partner:
		var separation0=partner.at-actor().at
		var turn=-separation0.angle()
		if absf(turn)>PI*.5:turn=wrapf(turn+PI,-PI,PI)
		target=clampf(turn+.187,-1.23,1.26)
		partner_no=squads[side].people.find(partner)
	return true

func update_pair(s):
	if incident<0:return
	partner=find_partner(s)
	partner_no=squads[side].people.find(partner) if partner else -1
	if finished_at<0 and (actor().lost or actor().wounded<=0.):finished_at=s.tick

func companion_cut(s):
	if incident>=0:
		update_pair(s)
		if finished_at<0 or s.tick-finished_at<25:return false
	var top=-100000
	var pick=[]
	for u in squads:
		for i in u.people.size():
			var m=u.people[i]
			if m.wounded<=0. and (not m.lost or s.tick-m.lost_at>=12):continue
			var score=m.hit_tick+(60 if m.job>0 else 0)+(160 if s.tick-m.hit_tick<6 else 0)
			if score>top:
				pick=[u.team,i]
				top=score
	if pick.is_empty():
		if not wide:
			overview()
			return true
		return false
	return pair_shot(s,pick[0],pick[1])

func toggle_companion(s):
	companion_view=not companion_view
	auto_view=not companion_view
	follow_until=-1
	cue_no=-1
	if not companion_view:
		incident=-1
		partner=null
		partner_no=-1
		finished_at=-1
		overview()
		direct(s)
		return true
	return companion_cut(s)

# Prefer a moving member for the first few cuts. Looking away or pausing
# the camera never changes the simulation or consumes a random number.
func follow_crossing(s):
	if cut_after>s.tick and (available(actor()) or s.tick-actor().hit_tick<13):
		return false
	var team=opening if s.tick<39 else (1-opening if s.tick<78 else opening)
	var best=-INF
	var pick=-1
	for j in squads[team].people.size():
		var person=squads[team].people[j]
		if not available(person) or person.job>0:continue
		var value=person.lift*4.+person.walking.x*2.+(3. if person.move_style==2 else 0.)
		if s.tick==0:value=1. if j==FIRST[team*5] else 0.
		if value>best:
			best=value
			pick=j
	if pick<0:return false
	observe(team,pick)
	target=(.42 if s.tick<36 else (.57 if s.tick<78 else .39))*(1.-team*2.)
	close_scale=3.67 if s.tick<78 else 4.75
	cue_no=-1
	cut_after=39 if s.tick<39 else (78 if s.tick<78 else 119)
	return true

func direct(s):
	if companion_view:return companion_cut(s)
	if crossing and auto_view and s.tick<119 and not moved:return follow_crossing(s)
	# Automatic shots show one approach and revisit the pair later, if
	# still together. Manual camera input always takes precedence.
	if auto_view:
		if s.tick<follow_until:
			update_pair(s)
			return false
		if return_at>0 and s.tick>=return_at:
			return_at=-1
			var first=squads[original[0]].people[original[1]]
			if first.wounded>0. and first.attended:
				pair_shot(s,original[0],original[1])
				follow_until=s.tick+34
				cue_no=-1
				return true
		if first_down>0 and s.tick>=next_closeup:
			for t in 2:
				var entry=news[t]
				if entry==null or entry[0]!=s.tick or not entry[2]:continue
				pair_shot(s,t,entry[1])
				if original.is_empty():
					original=[t,entry[1]]
					return_at=s.tick+148
				follow_until=s.tick+28
				next_closeup=s.tick+153
				cue_no=-1
				return true
	if not wide:
		var a=actor()
		if not available(a) and s.tick-a.hit_tick<a.fall_ticks+4:return false
		if a.sequence_left>0 and s.tick-a.fired<3:return false
	var change=false
	if auto_view:
		var cut=0
		for j in CUTS.size():
			if s.tick>=CUTS[j]:cut=j
		if cut!=cue_no:
			cue_no=cut
			var k=ANGLES[cut]
			if opening==1 and k>=0 and k!=3 and k!=4:k=k+5 if k<5 else k-5
			if k<0:overview()
			else:
				var team=int(k>=5)
				if not choose(k) and not cycle(team,1):overview()
				target=angle_for(.36+.116*(cut%3))
				close_scale=2.85 if cut in [5,6] else [3.56,3.48,3.46,3.72][cut%4]
			change=true
	if not wide and not available(actor()):
		if not choose(current) and not cycle(side,1):overview()
		change=true
	return change

func steer(s,p):
	if victor>=0:return false
	var u=squads[opening]
	var orientation=opening*2.-1.
	held=p.x*orientation<EDGE+2.
	var dest=Vector2(orientation*clampf(p.x*orientation,EDGE+2.,OUTER),clampf(p.y,-5.,5.))
	dest=s.nearest(s.behavior.clamp_street(dest,opening))
	if dest.x*orientation<EDGE+2.:dest.x=orientation*(EDGE+2.)
	if not s.valid(dest):dest.y=.0
	if not s.valid(dest):return false
	s.move([u],dest)
	point=u.dest
	moved=true
	marked_at=s.tick
	return true

func advance(s):
	if victor>=0:return
	s.step()
	for u in squads:
		for i in u.people.size():
			var m=u.people[i]
			if m.lost:m.fall=LENGTH+1
			if m.hit_tick!=s.tick:continue
			var out=not available(m)
			if out:
				if first_down<0:first_down=s.tick
				notices[u.team]+=1
			var old=news[u.team]
			if not out and old!=null and old[2] and s.tick-old[0]<14:continue
			news[u.team]=[s.tick,i,out,"阵亡" if m.lost else ("倒地" if out else Org.condition(m))]
	if s.winner>=0:
		victor=s.winner
	elif s.tick>=LENGTH:
		var lead=s.troops[0]*squads[1].people.size()-s.troops[1]*squads[0].people.size()
		victor=0 if lead>0 else (1 if lead<0 else 2)

func caption(s):
	if victor>=0:return "对局结束"
	if companion_view:return "等待跟拍" if wide else "同伴跟拍"
	if incident>=0 and actor().attended:return "照护同伴"
	if crossing and s.tick<119:
		if not wide and actor().move_style>0 and actor().lift>.68 and available(actor()):return s.Stride.NAMES[actor().move_style]
		return "穿越街口" if wide else "跟随队员"
	if s.contact_system.rounds.max()==0:return "进入街口"
	if s.injuries.max()>0:return "交火与救助"
	return "隔街交火"
