extends RefCounted
## Abstract zone contest. All quantities are game points and are independent of real vehicles.
const Tank=preload("res://src/tank.gd")
static func title(team,kind,brief=false):
	if kind==Tank.KIND:return Tank.SHORT[team] if brief else Tank.TITLE[team]
	return SHORT[kind] if brief else NAMES[kind]

const NAMES=["运输车","救护车","轮式装甲车","半履带指挥车","中型坦克","重型坦克"]
const SHORT=["运输车","救护车","装甲车","指挥车","中型坦克","重型坦克"]
const ROLES=["接送班组","就地救护","快速占点","鼓舞友军","双路火力","耐久较高"]
const INTEGRITY=[0,0,85,110,155,210]
const WEIGHT=[0,0,8,3,6,6]
const PACE=[1.,1.,1.16,.85,.66,.49]
const SUPPLY=[0,0,64,78,95,124]
const BRAWL=[0.,0.,1.75,1.4,2.95,3.83]
const HOME_LANES=[1,1,0,2,1,1]

var roster=[]
var losses=[0,0]
var contests=[0,0]
var assists=[0,0]
var reinforcements=[0,0]
var plans=[0,0]

func ready_count(team):
	var n=0
	for v in roster:
		if v.team==team and (v.active or v.eta>0.):n+=1
	return n

func activate(s,v,p):
	v.drive=preload("res://src/rolling.gd").new()
	v.active=true
	v.disabled=false
	v.hp=INTEGRITY[v.kind]
	v.eta=0.
	v.cool=1.+v.kind*.19
	v.flare=0.
	v.flash=0.
	v.travel=0.
	v.wheels=0.
	v.speed=0.
	v.auto=true
	v.state="待命"
	v.pos=s.fleet.vehicle_stop(s,v,p)
	v.dest=v.pos
	v.prev=v.pos
	v.body=v.pos
	v.old_body=v.pos
	v.path.clear()
	v.lateral=Vector2.ZERO
	v.phase=0
	v.angle=PI*v.team
	v.old_angle=v.angle
	v.top=v.angle
	v.last_top=v.angle
	v.aim=v.angle
	if v.kind==Tank.KIND:
		v.dual=Tank.new()
		v.dual.start(v.angle)
	v.contact=false
	v.hold_until=0
	v.range_now=-1.
	v.escort=null
	v.lane=-1
	v.check=s.tick+v.kind-2

func take_out(s,v,by_player=false):
	v.path.clear()
	v.speed=0.
	v.escort=null
	v.old_body=v.body
	v.old_angle=v.angle
	v.wheels=v.travel
	v.drive=preload("res://src/rolling.gd").new()
	v.active=false
	v.disabled=not by_player
	v.state="已移除" if by_player else "退出战斗"
	v.hp=0.
	v.contact=false
	v.flare=0.
	v.flash=0.
	if by_player:return
	losses[v.team]+=1
	v.wreck_time=s.age
	s.events.append(["wreck",v.body,v.kind])
	s.dispatch.append([("我方" if s.side==v.team else "对方")+v.display()+" 退出战斗",s.age])

func replace_car(s,v):
	if s.mode!=s.BASE or v.active or v.kind<2:return "本局无法补充该车"
	if v.eta>0:return "新车已在路上"
	if not s.existing(v.team,1):return "请先建好仓库"
	if s.supplies[v.team]<SUPPLY[v.kind]:return "物资不足，补充该车需要 %d 物资"%SUPPLY[v.kind]
	s.supplies[v.team]-=SUPPLY[v.kind]
	v.eta=18.
	return ""

func replacements(s,v):
	if v.eta>0:
		v.eta=maxf(0.,snappedf(v.eta-.1,.01))
		if v.eta<=0:
			activate(s,v,v.base)
			reinforcements[v.team]+=1
			if v.team==s.side:s.dispatch.append([v.display()+" 增援抵达",s.age])
	elif s.mode==s.BASE and v.team!=s.side and s.tick%60==0 and s.age-v.wreck_time>12:
		replace_car(s,v)

func assign(v,u):
	if not v.active or v.kind<2 or u==null or u.team!=v.team or u.alive<=0 or u.aboard:return false
	v.escort=u
	v.auto=false
	v.path.clear()
	v.dest=v.pos
	v.lane=-1
	v.check=0
	v.state="随行 %02d 班"%(u.id+1)
	return true

func plan(s,v):
	if v.escort:
		var u=v.escort
		if u.alive<=0 or not s.units.has(u) or u.aboard:
			v.escort=null
			v.auto=true
			v.check=s.tick
		else:
			if s.tick<v.check:return
			v.check=s.tick+13
			var offset=Vector2(-6 if v.team==0 else 6,4 if v.kind%2==0 else -4)
			var q=u.pos+offset
			if v.pos.distance_to(q)>6 and (v.path.is_empty() or v.dest.distance_to(q)>7):
				s.fleet.route(s,v,q)
			v.state="随行 %02d 班"%(u.id+1)
			return
	if not v.auto or s.tick<v.check:return
	v.check=s.tick+57+v.kind*4
	var n=HOME_LANES[v.kind]
	if s.age>31:
		var best=-INF
		for j in 3:
			var own=s.owner[j]==v.team
			var their=s.heads[1-v.team][j]
			var ours=s.heads[v.team][j]
			var urgency=.0
			if not own:urgency+=2.9
			if their>0:urgency+=1.65
			if own and their>ours:urgency+=2.5
			if v.kind==2 and their==0 and not own:urgency+=3.4
			if v.kind==3:urgency+=minf(4.,ours*.084)
			if v.kind==5:urgency+=minf(2.7,their*.062)
			if v.lane==j:urgency+=1.4 if not v.contact else 3.2
			urgency-=v.pos.distance_to(s.POSTS[j])*.018
			for r in roster:
				if r!=v and r.active and r.team==v.team and r.lane==j:urgency-=2.35
			if urgency>best:
				best=urgency
				n=j
	if v.lane==n and (not v.path.is_empty() or v.pos.distance_to(s.POSTS[n])<14.9):return
	var offset=[Vector2.ZERO,Vector2.ZERO,Vector2(-4,-7),Vector2(-9,6),Vector2(-5,-1),Vector2(-6,8)][v.kind]
	if v.team==1:offset=-offset
	var q=s.POSTS[n]+offset
	if s.fleet.route(s,v,q):
		v.lane=n
		v.phase=0
		plans[v.team]+=1
		v.state="前往 "+s.KEYS[n]

func update(s,v):
	v.last_top=v.top
	v.top=rotate_toward(v.top,v.aim,.224)
	v.cool=maxf(0.,v.cool-.1)
	v.flash=maxf(0.,v.flash-.1)
	v.flare=maxf(0.,v.flare-.1)
	v.contact=false
	if v.escort:v.state="随行 %02d 班"%(v.escort.id+1)
	elif v.path.is_empty():v.state="守点" if v.auto else "驻停"
	elif v.auto and v.lane>=0:v.state="前往 "+s.KEYS[v.lane]
	else:v.state="行驶中"
	if v.kind==Tank.KIND:
		v.dual.update(s,v,self)
		return
	if s.tick%4!=v.kind%4:
		v.contact=v.hold_until>s.tick
		if v.contact:v.state="交战中"
		return
	if v.kind==3:
		for u in s.units:
			if u.team==v.team and u.alive>0 and not u.aboard and v.body.distance_squared_to(u.pos)<361:
				u.inspired=s.tick+6
				if u.morale<98:assists[v.team]+=1
				u.morale=minf(100.,u.morale+.94)
	var field=s.contact_system
	var reach=field.DRIVE_REACH[v.kind]
	var tag=field.find_car(s,v.team,v.body,reach)
	if tag==-1:tag=field.find_infantry(s,v.team,v.body,reach,v.kind+s.tick/4)
	v.range_now=-1.
	if tag==-1:
		v.aim=v.angle
		return
	var spot=field.point(s,v.team,tag)
	if not spot.is_finite() or not field.legal(s,v.body,spot,reach):return
	v.contact=true
	v.hold_until=s.tick+4
	v.state="交战中"
	v.range_now=v.body.distance_to(spot)
	v.aim=(spot-v.body).angle()
	if v.cool>.01 or absf(angle_difference(v.top,v.aim))>.24:return
	v.cool=s.rng.randf_range(1.48,2.21)
	v.flare=.34
	contests[v.team]+=1
	field.car_rounds[v.team]+=1
	var weight=field.falloff(v.range_now,reach)
	s.events.append(["vehicle_shot",v.body,spot,v.team,v.kind,tag<0,s.tick])
	if tag<0:
		var opponent=s.fleet.car(1-v.team,-tag)
		opponent.hp=maxf(0.,opponent.hp-.54*BRAWL[v.kind]*s.rng.randf_range(.85,1.35)*weight)
		opponent.flash=.42
		s.events.append(["clash",opponent.body,opponent.team])
	else:
		var near=field.by_id[tag/field.BLOCK]
		near.contact=true
		near.look=(v.body-near.pos).angle()
		near.shock=s.tick+13
		var magnitude=s.rng.randf_range(.074,.131)*BRAWL[v.kind]*weight
		s.apply_pressure(near,near.people[tag%field.BLOCK],magnitude,true)

func step(s):
	for v in roster:
		if v.dual:v.dual.resolve(s,v)
	for v in roster:
		if v.active and v.hp>0.:update(s,v)
	for v in roster:
		if v.active and v.hp<=0.:take_out(s,v)
