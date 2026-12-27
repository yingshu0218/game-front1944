extends Control
const Org=preload("res://src/roster.gd")
const Model=preload("res://src/simulation.gd")
const Pressure=Model.Suppression
const STABLE=Color("99ccbd")
const PINNED=Color("ff8a6c")
const TRACK=Color("405253")
const REG=preload("res://assets/SansRegular.otf")
const BOLD=preload("res://assets/SansBold.otf")
const TALL=preload("res://assets/BarlowCondensed-Bold.ttf")
const IV=Color("f1eedf")
const MUTE=Color("b1b8ae")
const INK=Color("111a1b")
const DARK=Color("121c1ef5")
const LINE=Color("a5beb838")
const GOLD=Color("eac578")
const PALE=Color("ffdc91")
const CYAN=Color("85d8fc")
const SIDES=[Color("64c5f6"),Color("fa8970")]
const NAMES=["美军","德军"]
const LENSES=["全身","上身","低机位"]
const HOT=Color("2d4142f5")
const DEEP=Color("0b1517ed")
const WEAK=Color("c5cec7")
var app
var f
var mouse=Vector2(-1,-1)
var regions=[]
var w=1440.
var h=810.
var left_fade
var low_fade
var top_fade
var paper
var cards=[]
var calls={}
var call_boxes=[]
var balloons=[]
var call_fill=Color("0c1a1bf7")

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	for color in SIDES:
		var style=StyleBoxFlat.new()
		style.bg_color=call_fill
		style.set_corner_radius_all(7)
		style.set_border_width_all(1)
		style.border_color=color
		style.shadow_color=Color(.015,.029,.033,.5)
		style.shadow_size=4
		style.shadow_offset=Vector2(0,2)
		balloons.append(style)
	for i in Org.BAG:cards.append(load("res://assets/company/card_%d.res"%i))
	left_fade=fade([Color("091414ff"),Color("0b1619f4"),Color("0c1919c9"),Color("0d141927"),Color("0c151600")],[.0,.19,.36,.59,1.],false)
	low_fade=fade([Color("060e1000"),Color("071112c9")],[.0,1.],true)
	top_fade=fade([Color("071112b0"),Color("060e1000")],[.0,1.],true)
	var rand=RandomNumberGenerator.new()
	rand.seed=371
	var im=Image.create(192,192,false,Image.FORMAT_RGBA8)
	for i in 192:
		for j in 192:im.set_pixel(i,j,Color(1.,1.,1.,rand.randf_range(0.,.032)))
	paper=ImageTexture.create_from_image(im)

func fade(cols,stops,vertical):
	var grad=Gradient.new()
	grad.offsets=PackedFloat32Array(stops)
	grad.colors=PackedColorArray(cols)
	var tex=GradientTexture2D.new()
	tex.gradient=grad
	tex.width=320
	tex.height=128
	tex.fill_to=Vector2(0,1) if vertical else Vector2(1,0)
	return tex

func tx(text,x,y,px=16,col=IV,font=REG,alignment=0,width=-1):
	var base=roundf(y+(font.get_ascent(px)-font.get_descent(px))*.5)
	draw_string(font,Vector2(roundf(x),base),str(text),alignment,width,px,col)

func mid(t,x,y,px=16,c=IV,ft=BOLD):
	var width=ft.get_string_size(str(t),0,-1,px).x
	tx(t,x-width*.5,y,px,c,ft)

func right(t,x,y,px=16,c=IV,ft=REG):
	var width=ft.get_string_size(str(t),0,-1,px).x
	tx(t,x-width,y,px,c,ft)

func line(a,b,c=LINE,width=1.):
	draw_line(a,b,c,width,true)

func box(rect,fill,border=Color.TRANSPARENT,thick=1):
	draw_rect(rect,fill)
	if border.a>0:draw_rect(rect,border,false,thick)

func poly(coords,col,origin=Vector2.ZERO,k=1.):
	var pts=PackedVector2Array()
	for i in range(0,coords.size(),2):pts.append(origin+Vector2(coords[i],coords[i+1])*k)
	draw_colored_polygon(pts,col)

func stroke(coords,origin,k,col,weight=1.65):
	var pts=PackedVector2Array()
	for i in range(0,coords.size(),2):pts.append(origin+Vector2(coords[i],coords[i+1])*k)
	draw_polyline(pts,col,weight,true)

func pick(p):
	for i in range(regions.size()-1,-1,-1):
		if regions[i][0].has_point(p):return regions[i][1]
	return ""

func hit(key,rect):
	regions.append([rect,key])
	return rect.has_point(mouse)

func tab(key,label,r,chosen=false,action=false,px=17):
	var hot=hit(key,r)
	var fill=PALE if hot and action else (GOLD if action else (HOT if hot or chosen else DEEP))
	box(r,fill,GOLD if chosen else (WEAK if hot and not action else LINE))
	var c=r.get_center()
	mid(label,c.x,c.y,px,INK if action else (PALE if chosen else IV))

func fog_switch():
	var r=Rect2(w-235,120,212,38)
	var hot=hit("fog",r)
	var on=f.vision.fog
	var x=r.position.x
	var y=139
	box(r,HOT if hot else DEEP,GOLD if on else LINE)
	tx("战争迷雾",x+15,y,16,IV,BOLD)
	tx("M",x+93,y,15,WEAK,BOLD)
	line(Vector2(x+117,y-11),Vector2(x+117,y+11))
	mid("开" if on else "关",x+140,y,16,PALE if on else WEAK,BOLD)
	var col=Color("987037") if on else Color("41504e")
	line(Vector2(x+169,y),Vector2(x+190,y),col,21.)
	draw_circle(Vector2(x+169,y),10.5,col,true,-1.,true)
	draw_circle(Vector2(x+190,y),10.5,col,true,-1.,true)
	draw_circle(Vector2(x+(190 if on else 169),y),7.4,PALE if on else IV,true,-1.,true)

func speaker(x,y):
	var r=Rect2(x,y,46,42)
	var hot=hit("sound",r)
	box(r,HOT if hot else DEEP,LINE)
	var c=PALE if hot else IV
	var p=r.get_center()
	poly([-11,-4,-6,-4,0,-9,0,9,-6,4,-11,4],c,p)
	if app.sound:
		for a in [6.,10.]:draw_arc(p,a,-.77,.77,10,c,1.7,true)
	else:
		stroke([4,-4,12,4],p,1.,c,1.8)
		stroke([4,4,12,-4],p,1.,c,1.8)

func badge(p,col,med=false,k=1.):
	if med:
		box(Rect2(p-Vector2(2.6,9.)*k,Vector2(5.2,18.)*k),col)
		box(Rect2(p-Vector2(9.,2.6)*k,Vector2(18.,5.2)*k),col)
	else:
		for i in 2:
			stroke([-9,1,0,-5,9,1],p+Vector2(0,(i*6-1)*k),k,col,2.5*k)

func start_screen():
	var x=roundf(w*.077)
	var y=roundf(h*.49)
	draw_texture_rect(left_fade,Rect2(0,0,w,h),false)
	draw_texture_rect(low_fade,Rect2(0,h*.65,w,h*.35),false)
	draw_texture_rect(top_fade,Rect2(0,0,w,h*.22),false)
	draw_texture_rect(paper,Rect2(0,0,w,h),true)
	speaker(w-80,30)
	line(Vector2(x,y-227),Vector2(x+45,y-227),GOLD,3.)
	tx("WESTERN   FRONT",x+61,y-227,24,GOLD,TALL)
	tx("西线",x-5,y-126,94,IV,BOLD)
	tx("1944",x+199,y-123,136,GOLD,TALL)
	# The menu remains a single step. Switching maps previews real deployable troops.
	for i in app.MAPS.size():
		var r=Rect2(x+148*i,y-48,138,78)
		var hot=hit(app.MAPS[i],r)
		var chosen=app.scenario==i
		var ink=GOLD if chosen else (IV if hot else WEAK)
		box(r,Color("20302ef5") if chosen else (HOT if hot else DEEP),GOLD if chosen else Color("a5beb869"),2 if chosen else 1)
		var a=r.position
		if chosen:box(Rect2(a.x,a.y,5,78),GOLD)
		tx([Model.Works.TITLE,Model.Ridge.TITLE,Model.Coast.TITLE][i],a.x+16,a.y+24,23,ink,BOLD)
		tx(["村庄攻防","阵地攻防","海岸攻防"][i],a.x+17,a.y+54,16,IV if chosen else WEAK)
		box(Rect2(a.x+99,a.y+13,25,25),Color.TRANSPARENT,Color(ink,.45))
		mid(str(i+1),a.x+111.5,a.y+25,17,ink,TALL)
	tx("美军占领%s并守住 20 秒，德军坚守 4 分钟"%app.s.site.TARGET,x,y+68,18,IV)
	for i in 2:
		var a=x+220*i
		draw_circle(Vector2(a+5,y+109),5,SIDES[i],true,-1.,true)
		var caption="美军进攻" if i==0 else "德军防守"
		if app.s.squad_count(i)>3:caption+="  %d 班"%app.s.squad_count(i)
		tx("%s  %d 人"%[caption,app.s.initial[i]],a+20,y+109,17,SIDES[i],BOLD)
	var arms="火力支援   开     ·     重机枪   迫击炮   坦克" if app.reinforced else "火力支援   关     ·     步兵战"
	tab("reinforce",arms+"     L",Rect2(x,y+138,434,42),app.reinforced,false,16)
	var r=Rect2(x,y+193,434,68)
	var hot=hit("play",r)
	box(r,PALE if hot else GOLD)
	poly([0,-9,14,0,0,9],INK,Vector2(x+27,y+227))
	tx("开始攻防战",x+62,y+227,24,INK,BOLD)
	box(Rect2(x+337,y+213,68,28),Color.TRANSPARENT,Color("22281877"),1.)
	mid("ENTER",x+371,y+227,18,INK,TALL)
	tx("单机    /    "+str(ProjectSettings.get_setting("application/config/version")),x,h-43,15,Color("d6d8caac"),BOLD)

func objective():
	var s=app.s
	var mark=s.POSTS[0]
	if f.zoom<25.:return
	var path=PackedVector2Array()
	for j in 73:
		var p=mark+Vector2.from_angle(TAU*j/72.)*Model.AreaOrder.POST_RADIUS
		path.append(f.surface_project(p,.045))
	var who=s.owner[0]
	var col=GOLD if who<0 else SIDES[who]
	draw_polyline(path,Color(INK,.55),3.7,true)
	draw_polyline(path,col,1.65,true)
	var b=f.surface_project(mark,5.5)
	b.y-=40.
	if b.y>108 and b.y<h-145:
		box(Rect2(b.x-37,b.y-16,74,29),DEEP,col)
		mid(s.site.TARGET,b.x,b.y-1,15,col)
	var u=app.unit()
	if u.mission and u.mission.post<0:
		var target=f.surface_project(u.mission.center)
		if Model.Default.guarding(u):
			var circle=PackedVector2Array()
			for j in 65:
				circle.append(f.surface_project(u.mission.center+Vector2.from_angle(TAU*j/64.)*u.mission.radius,.06))
			draw_colored_polygon(circle,Color(CYAN,.09))
			draw_polyline(circle,Color(INK,.74),4.,true)
			draw_polyline(circle,CYAN,2.,true)
			box(Rect2(target.x-30,target.y-13,60,26),DEEP,CYAN)
			mid("防区",target.x,target.y,15,CYAN)
			return
		draw_arc(target,10.,.0,TAU,32,GOLD,2.3,true)
		draw_circle(target,3.,GOLD)
		draw_dashed_line(f.surface_project(u.pos),target,Color(GOLD,.81),1.7,9.)

# Plan labels in screen space. The selected leader gets first choice. In
# overview the bubble also serves as the squad marker and its hit target.
func commands():
	if app.panel.opened or app.confirm!="" or app.s.winner>=0:return
	var reserved=[Rect2(0,0,w,80),Rect2(0,h-116,w,116),Rect2(w-473,68,473,52)]
	reserved.append(Rect2(12,72,582 if not app.individual else 540,128 if not app.individual else 284))
	if app.paused:reserved.append(Rect2(w*.5-100,77,200,40))
	if f.zoom>=25.:
		var post=f.surface_project(app.s.POSTS[0],5.5)-Vector2(0,40)
		reserved.append(Rect2(post-Vector2(41,20),Vector2(82,40)))
	if f.vision.active:reserved.append(Rect2(w-470,116,460,116 if app.following else 48))
	var queue=[]
	for u in app.s.units:
		if u.station or u.team!=app.team:continue
		if not u.orders.visible(app.s,u):continue
		var m=u.people[u.lead]
		var tip=f.helmet(m)
		if tip.x<8. or tip.x>w-8. or tip.y<94. or tip.y>h-107.:continue
		var priority=u.orders.issued+(200 if u==app.unit() else (18 if u.team==app.team else 0))
		queue.append([priority,u,tip])
	queue.sort_custom(func(a,b):return a[0]>b[0])
	for entry in queue:
		var u=entry[1]
		var m=u.people[u.lead]
		var tip=entry[2].round()
		var wide=f.zoom>=21.
		var title=Org.title(u) if wide else ("代理班长" if m.number>1 else m.duty)
		var label=u.orders.spoken
		var px=16 if wide else 19
		var label_width=BOLD.get_string_size(label,0,-1,px).x
		var tag_width=BOLD.get_string_size(title,0,-1,px-2).x+42.
		var span=Vector2(tag_width+label_width+21.,36. if wide else 42.)
		var rect=place_call(tip,span,reserved)
		if not rect.has_area():continue
		calls[u.id]=[m.identity,label,tip,rect]
		call_boxes.append(rect)
		reserved.append(rect.grow(6.))
		var color=SIDES[u.team]
		var bottom=rect.end.y
		var stem=clampf(tip.x,rect.position.x+18.,rect.end.x-18.)
		var peak=Vector2(stem,bottom)
		draw_style_box(balloons[u.team],rect)
		var a=peak+Vector2(-9,-1)
		var b=peak+Vector2(9,-1)
		draw_colored_polygon(PackedVector2Array([a,b,tip]),call_fill)
		draw_polyline(PackedVector2Array([a,tip,b]),color,1.45,true)
		var at=Vector2(rect.position.x,rect.get_center().y)
		badge(at+Vector2(19,0),color,false,.76)
		tx(title,at.x+34,at.y,px-2,color,BOLD)
		var split=at+Vector2(tag_width,0)
		line(split-Vector2(0,10),split+Vector2(0,10),Color(color,.44))
		tx(label,split.x+11,at.y,px,IV,BOLD)
		if wide:hit("mark"+str(u.id),rect)

func place_call(tip:Vector2,span:Vector2,used:Array)->Rect2:
	for offset in [Vector2.ZERO,Vector2(-.32,0),Vector2(.32,0),Vector2(0,-1.)]:
		var x=clampf(tip.x+span.x*(offset.x-.5),10.,w-10.-span.x)
		var y=tip.y-span.y-14.+offset.y*(span.y+4.)
		var r=Rect2(Vector2(roundf(x),roundf(y)),span)
		if not used.any(func(b):return b.intersects(r.grow(3.))):return r
	return Rect2()

func markers():
	if f.zoom<21.:return
	var used=[Rect2(18,74,476,114),Rect2(w*.5-291,12,582,67),Rect2(w-248,10,240,109)]
	used.append_array(call_boxes)
	for u in app.s.units:
		if u.station or u.total()==0 or calls.has(u.id):continue
		var sel=u==app.unit()
		var col=SIDES[u.team]
		var hostile=f.vision.enabled and u.team!=app.team
		var point=Vector2.ZERO
		var known=0
		if hostile:
			for m in u.people:
				if not f.vision.sees(u.team,m) or not Model.Coordination.standing(m):continue
				known+=1
				point+=m.visible_at(f.saved_alpha)
			if not known:continue
			point/=known
		else:point=u.visible_center(f.saved_alpha)
		var anchor=f.surface_project(point,2.3)
		var card_width=94 if u.detachment else 76
		var marker=Rect2(roundf(anchor.x)-card_width*.5,roundf(anchor.y)-33,card_width,28)
		if anchor.x<0 or anchor.x>w or anchor.y<92 or anchor.y>h-95:continue
		for n in 9:
			if not used.any(func(r):return r.intersects(marker.grow(2.))):break
			marker.position.y+=31 if anchor.y<h*.45 else -31
		if marker.position.y<75. or marker.end.y>h-112. or used.any(func(r):return r.intersects(marker)):continue
		used.append(marker)
		var p=marker.get_center()
		line(p,anchor,Color(INK,.79),2.)
		draw_circle(anchor,3.,col)
		if hostile:
			box(marker,DEEP,Color(col,.78))
			mid("发现 %d"%known,p.x,p.y,14,col)
			continue
		var hot=hit("mark"+str(u.id),marker)
		box(marker,HOT if hot else DEEP,PALE if sel else col,2. if sel else 1.)
		if u.detachment:
			tx(Org.title(u),marker.position.x+8,p.y,14,col,BOLD)
		else:
			badge(p-Vector2(23,0),col,u.kind==Org.AID,.74)
			mid("医" if u.kind==Org.AID else str(u.lane+1),p.x-3,p.y,15,col)
		right(str(u.alive),marker.end.x-8,p.y,15,IV,BOLD)

func clock_text(sec):
	return "%02d:%02d"%[int(sec/60.),int(sec)%60]

func header():
	var s=app.s
	draw_texture_rect(top_fade,Rect2(0,0,w,116),false)
	tab("home","主菜单",Rect2(23,22,90,42))
	tab("restart","重开  R",Rect2(119,22,90,42))
	speaker(215,22)
	var center=w*.5
	var x=center-285
	box(Rect2(x,16,570,60),DEEP,LINE)
	var owner=s.owner[0]
	for t in 2:
		var col=SIDES[t]
		var points=s.score[0] if t==0 else s.age
		var a=x+18 if t==0 else x+382
		tx(NAMES[t]+("进攻" if t==0 else "防守"),a,37,16,col,BOLD)
		var hidden=f.vision.enabled and app.team!=t
		if hidden:
			var who="目视" if app.individual else ("班视野" if app.view==app.SQUAD else "可见")
			right("%s %d 人"%[who,f.vision.count],a+172,37,15,IV,BOLD)
		else:
			tx("%d 人"%s.troops[t],a+72,37,16,IV,BOLD)
			right(("%d/%d秒"%[int(points),int(Model.HOLD_TIME)]) if t==0 else "%s%d人"%[s.site.TARGET,s.heads[t][0]],a+174,37,13,WEAK)
		box(Rect2(a,58,170,4),Color("3c4b4a"))
		box(Rect2(a,58,170*clampf(points/(Model.HOLD_TIME if t==0 else Model.FIGHT_TIME),0.,1.),4),col)
	var contested=s.heads[0][0]>0 and s.heads[1][0]>0
	if s.opening:
		mid("低姿接近",center,35,18,IV,BOLD)
		mid("距展开线 %d 米"%ceili(s.opening.remaining),center,60,14,SIDES[0])
	else:
		mid(clock_text(ceilf(maxf(.0,Model.FIGHT_TIME-s.age))),center,35,24,IV,TALL)
		mid("争夺"+s.site.TARGET if contested or owner<0 else ["美军占领","德军驻守"][owner],center,60,14,GOLD if contested or owner<0 else SIDES[owner])
	tab("speed",app.SPEED_TEXT[app.speed],Rect2(w-282,22,76,42))
	tab("step","单步",Rect2(w-200,22,68,42))
	tab("pause","继续" if app.paused else "暂停",Rect2(w-126,22,103,42),app.paused)
	if app.paused and app.s.winner<0:
		box(Rect2(center-91,82,182,31),DEEP)
		mid("已暂停    空格继续",center,97,15,PALE)

func state(u):
	if u.people.is_empty():return "全员已派出"
	if u.total()==0:return "已退出"
	if u.alive==0:return "等待救护"
	if app.s.opening and u.team==Org.US:return u.state
	if u.kind==Org.AID:
		for job in app.s.relief.jobs:
			if job.squad==u:return job.title()
		if u.retreat>0.:return "重整中"
		return Model.AidFollow.status(u)
	if u.spread.until>app.s.tick:return "遇敌散开"
	if u.mission:return u.mission.stage
	if u.retreat>0. or u.medwork:return u.state
	return "自主交火" if u.contact else "自主警戒"

func pressure_color(amount:float,pinned:bool)->Color:
	if pinned:return PINNED
	return GOLD if amount>=Pressure.ALERT else STABLE

func pressure_bar(r:Rect2,amount:float,col:Color,marks=false):
	box(r,TRACK)
	if amount>.0:box(Rect2(r.position,Vector2(maxf(1.,roundf(r.size.x*amount*.01)),r.size.y)),col)
	if marks:
		for level in [Pressure.ALERT,Pressure.PIN]:
			var x=roundf(r.position.x+r.size.x*level*.01)
			box(Rect2(x-1,r.position.y,2,r.size.y),INK)
			box(Rect2(x-1,r.position.y-2,2,2),WEAK)

# Display the actual pair only once the guard has taken the assignment.
# Use friendly call signs, without exposing any observation or target.
static func handoff(s,u)->String:
	for guard in u.people:
		var task=guard.sense
		if task.buddy<0 or task.respond_at>s.tick or task.task==Model.Tactics.RESCUE:continue
		if guard.decision.action!=Model.Orders.Action.ASSIST or not task.holding(s,u,guard):continue
		for peer in u.people:
			if peer.identity!=task.buddy or not Pressure.active(peer):continue
			if task.task==Model.Tactics.CHANGING:return "%s 换弹   %s 掩护"%[Org.call_sign(peer),Org.call_sign(guard)]
			if task.task==Model.Tactics.PINNED:return "%s 避弹   %s 接替"%[Org.call_sign(peer),Org.call_sign(guard)]
			if task.task==Model.Tactics.CROSSING:return "%s 换位   %s 掩护"%[Org.call_sign(peer),Org.call_sign(guard)]
	return ""

func pressure_row(width,person,report):
	var amount=person.pressure.value if person else report.average
	var value=person.pressure.reading() if person else roundi(amount)
	var pinned=person.pressure.pinned if person else report.pinned>0
	var col=pressure_color(amount,pinned)
	var label="稳定"
	if person:label=person.pressure.caption()
	elif pinned:label="%d 人被压制"%report.pinned
	elif report.alert:label="%d 人受压"%report.alert
	var tint=GOLD if not person and report.alert and not pinned else col
	line(Vector2(40,145),Vector2(width+6,145))
	tx("个人压制" if person else "平均压制",40,164,15,WEAK,BOLD)
	pressure_bar(Rect2(113,160,width-252,8),amount,col,true)
	right("%d%%"%value,width-91,164,16,col,BOLD)
	right(label,width+6,164,15,tint,BOLD)

func roster():
	var left=w*.5-552
	var y=h-108
	draw_texture_rect(low_fade,Rect2(0,h-180,w,180),false)
	tab("team",NAMES[app.team]+"  ↔",Rect2(left,y,96,68))
	var count=app.s.squad_count(app.team)
	var page=app.active_platoon()
	if count>3:
		for k in ceili(count/3.):
			var first=k*3
			var slot=mini(first+app.unit().lane%3,count-1)
			var caption="%s排    %d–%d 班"%["一二三"[k],first+1,mini(first+3,count)]
			tab("slot"+str(slot),caption,Rect2(left+102+k*154,y-38,149,33),k==page,false,15)
	for card in 4:
		var i=count if card==3 else page*3+card
		if card<3 and i>=count:continue
		var u=app.s.groups[app.team][i]
		var x=left+102+card*154
		var r=Rect2(x,y,149,68)
		var hot=hit("slot"+str(i),r)
		var col=SIDES[app.team]
		var current=app.squad==i
		box(r,HOT if hot or current else DEEP,GOLD if current else LINE,2 if current else 1)
		badge(Vector2(x+17,y+21),col,u.kind==Org.AID,.8)
		tx(Org.title(u),x+34,y+21,16,IV,BOLD)
		right("%d/%d"%[u.alive,u.people.size()],x+135,y+21,16,col,BOLD)
		tx(state(u),x+13,y+47,15,WEAK)
		if u.hurt:right("伤 %d"%u.hurt,x+135,y+47,14,GOLD)
		var report=Pressure.group(u)
		if report.count:
			pressure_bar(Rect2(x+12,y+60,124,4),report.average,pressure_color(report.average,report.pinned>0))
	for i in 4:
		var labels=["全景","班组","单兵","救护"]
		var keys=["wide","squad","person","care"]
		var hints=["Home","F3","X","F4"]
		var selected=app.view==i
		var rect=Rect2(left+724+i*96,y,90,68)
		var hot=hit(keys[i],rect)
		box(rect,HOT if selected or hot else DEEP,GOLD if selected else LINE)
		mid(labels[i],rect.get_center().x,y+22,17,PALE if selected else IV)
		mid(hints[i],rect.get_center().x,y+46,14,WEAK,REG)
	var help="1–4 选队    Tab 换阵营    右键指定目标    Shift + 右键防守    N 取消目标    B 返回"+app.s.site.TARGET+"    Z 看射姿    C 看战术    T 变速"
	if count>3:help=help.replace("1–4 选队","1–%d 选班    0 医疗组"%count)
	if app.individual and app.unit().kind!=Org.AID:help="[   ] 切换队员      右键单独派出      Shift + 右键防守      N 取消目标      Z 看射姿      C 看战术      回车切换镜头      空格暂停"
	if app.panel.opened:help="点选士兵或勾选名单     右键派出所选人员     Shift + 右键防守     N 取消目标     Home 全景     空格暂停     Esc 取消选择"
	mid(help,w*.5,h-20,15,IV,REG)

func equipment(m,y):
	var k=m.kit
	var capacity=Model.Gear.CAPACITY[k]
	var pending=m.refill_left>0
	var c=GOLD if pending else SIDES[app.team]
	line(Vector2(40,y),Vector2(392,y))
	draw_texture_rect(cards[k],Rect2(32,y+14,111,33),false,IV)
	tx(Org.KIT[k],149,y+18,16,IV,BOLD)
	tx(Model.Gear.description(k,Model.STEP),149,y+42,13,WEAK)
	right("余弹  %d / %d"%[m.ammo,capacity],392,y+18,15,c,BOLD)
	if pending:
		right("换弹中" if m.refilling else "待换弹",392,y+38,14,PALE)
		box(Rect2(292,y+50,100,4),HOT)
		box(Rect2(292,y+50,100.*Model.Gear.progress(m),4),c)
	else:
		var cells=mini(12,capacity)
		for i in cells:
			var step=100./cells
			var b=Rect2(292.+step*i,y+39,step-1.5,7)
			box(b,HOT)
			b.size.x*=clampf(float(m.ammo)*cells/capacity-i,.0,1.)
			if b.size.x>.0:box(b,c)

	line(Vector2(40,y+61),Vector2(392,y+61))
	var team=app.team
	# Match the silhouette, counter and physical item in flight.
	var c0=GOLD if m.grenades else MUTE
	for i in Model.Grenades.STOCK:
		var col=c0 if i<m.grenades else HOT
		var point=Vector2(51+i*25,y+78)
		if team==0:
			draw_circle(point,6.,col)
			line(point+Vector2(-1,-6),point+Vector2(-1,-9),col,4)
			line(point+Vector2(-5,0),point+Vector2(5,0),DEEP,1)
			line(point+Vector2(0,-5),point+Vector2(0,5),DEEP,1)
		else:
			line(point+Vector2(-3,7),point+Vector2(1,-2),col,3)
			line(point+Vector2(0,0),point+Vector2(4,-8),col,8)
	tx(Model.Grenades.NAME[team],100,y+78,15,IV,BOLD)
	right(("投掷中   " if m.cast else "剩余   ")+"%d / %d"%[m.grenades,Model.Grenades.STOCK],392,y+78,15,c0,BOLD)

func readout():
	var u=app.unit()
	var s=app.s
	var head=NAMES[u.team]+"   /   "+Org.title(u)
	var text=""
	if app.individual:
		var m=f.actor
		head+="   /   "+Org.call_sign(m)+"   ·   "+m.duty
		text=Model.Pose.label(u,m,s.tick)
		if not m.lost and m.wounded<=.0 and m.decision.action!=Model.Orders.Action.FREE:
			var intent=Model.Orders.VERB[m.decision.action]
			if m.decision.action==Model.Orders.Action.ASSIST and m.sense.buddy>=0:intent=Model.Tactics.TASK[m.sense.task]
			if m.sense.blocked==s.tick:intent="等友军通过"
			if intent!=text:text+="  ·  "+intent
		if not m.lost:text+="     "+Org.condition(m)
		var bleeding=Model.Injury.blood_status(m)
		if bleeding!="":text+="     "+bleeding
		if m.kit!=Org.BAG and not m.lost and m.wounded<=0.:
			text+="     射程 %.0f"%Model.Gear.REACH[m.kit]
			if s.tick-m.fired<24 and m.last_span>.0:
				text+="     开火距离 %.0f"%m.last_span
	elif app.view==app.CARE:
		var j=app.current_job
		if j:
			head=NAMES[j.squad.team]+"   /   "+Org.title(j.squad)+"   ·   "+j.title()
			text=Org.title(j.host)+"伤员     参与救护 %d 人"%j.crew.size()
			var bleeding=Model.Injury.blood_status(j.patient)
			if bleeding!="":text+="     "+bleeding
			if j.drag and j.phase==s.Relief.PULL:
				text+="     还需移动 %.1f"%(j.drag.length-j.drag.walked)
		else:
			head=NAMES[app.team]+"   /   医疗组"
			text=state(s.medics(app.team)) if s.medics(app.team).alive else "暂无救护人员"
	elif u.kind==Org.AID:
		text="待救护 %d     已救回 %d     转运 %d"%[s.injuries[u.team],s.rescued[u.team],s.relief.deliveries[u.team]+s.relief.secured[u.team]]
		if not u.care and u.alive and is_finite(u.link.aid_gap):text+="     距步兵 %.0f"%u.link.aid_gap
	elif s.opening and u.team==Org.US:
		text="两列行军" if u.pos.distance_to(u.dest)>=Model.Opening.DEPLOY else "向两侧展开"
		text+="    距展开线 %d 米    目标  %s"%[ceili(u.pos.distance_to(u.dest)),s.site.TARGET]
	else:
		text="避弹 %d     隐蔽 %d     掩护 %d     前进 %d"%[u.evading,u.sheltered,u.relay.support_count,maxi(0,u.relay.forward_count-u.relay.settled_count)]
		var pair=handoff(s,u)
		if not pair.is_empty():
			text=pair+"     隐蔽 %d   前进 %d"%[u.sheltered,maxi(0,u.relay.forward_count-u.relay.settled_count)]
		if is_finite(u.link.gap) and u.alive and not f.vision.enabled:text+="     最近敌距 %.0f"%u.link.gap
		elif u.alive and s.tick-u.last_shot<24:
			for m in u.people:
				if m.fired==u.last_shot and m.last_span>.0:
					text+="     开火距离 %.0f"%m.last_span
					break
	if app.view!=app.CARE and not app.individual:
		head+="   ·   "+state(u)
		if u.kind==Org.INF:head+="   /   "+Model.Default.NAME
		if u.kind==Org.INF and u.lead>=0:
			var leader=u.people[u.lead]
			head+="   /   "+Org.call_sign(leader)
			if u.people.size()>1:head+=" "+(leader.duty if leader.number<2 else "代理")+"带队"
			else:head+=" 独立行动"
	var width=maxf(285.,maxf(BOLD.get_string_size(head,0,-1,17).x,REG.get_string_size(text,0,-1,16).x)+40.)
	var armed=app.individual and f.actor.kit!=Org.BAG
	var person=f.actor if app.individual else null
	var squad=u
	if app.view==app.CARE:squad=app.current_job.squad if app.current_job else s.medics(app.team)
	var report=Pressure.group(squad) if not person else null
	var show_pressure=Pressure.active(person) if person else report.count>0
	var thought=person.mind.explanation(s,u,person) if person else ""
	var extra=(36 if show_pressure else 0)+(26 if not thought.is_empty() else 0)
	if app.individual or show_pressure:width=maxf(width,385.)
	box(Rect2(23,78,width,(164 if armed else 73)+extra),DEEP,LINE)
	tx(head,40,100,17,PALE,BOLD)
	tx(text,40,128,16,IV)
	if show_pressure:pressure_row(width,person,report)
	if not thought.is_empty():tx("判断　"+thought,40,132+extra,14,STABLE)
	if app.individual:
		if armed:equipment(f.actor,145+extra)
		var row=(246 if armed else 155)+extra
		tab("prev","上一人",Rect2(23,row,80,38),false,false,15)
		tab("next","下一人",Rect2(108,row,80,38),false,false,15)
		tab("lens","镜头 · "+LENSES[f.lens],Rect2(193,row,115,38),false,false,15)
		tab("shots","看射姿 Z",Rect2(313,row,95,38),false,false,15)
	tab("injury","看伤员 J",Rect2(w-462,76,100,38),app.individual and f.actor.wounded>0.,false,16)
	if (u.kind==Org.INF and not (app.individual and (f.actor.lost or f.actor.wounded>0.))) or app.panel.opened:
		tab("guard","就地防守 H",Rect2(w-356,76,115,38),Model.Default.guarding(u),false,16)
	tab("gear","看装备 G",Rect2(w-235,76,103,38),false,false,16)
	tab("formation","收起 F" if app.panel.opened else "编组 F",Rect2(w-126,76,103,38),app.panel.opened,false,16)
	if f.vision.active and not app.panel.opened:
		fog_switch()
		var label="视野范围  Y"
		if f.vision.outline:label="单兵视野  Y" if person else "班组视野  Y"
		tab("vision",label,Rect2(w-356,120,115,38),f.vision.outline,false,15)
		if app.s.support:
			tab("support","看支援 K",Rect2(w-462,120,100,38),app.following!=null,false,16)
		if app.following:
			var c=app.following
			var live_armor=c.kind==3 and c.hp>0.
			box(Rect2(w-397,164,374,89 if live_armor else 64),DEEP,LINE)
			tx(c.title,w-381,182,17,GOLD,BOLD)
			right("K  切换    Home  全景",w-38,182,14,WEAK)
			var info=""
			if c.kind==3:
				info="装甲 %d%%     炮弹 %d     机枪弹 %d"%[roundi(c.hp*100),c.reserve,c.mg] if c.hp>0. else "已被击毁"
			else:
				info="%s     在位 %d / 3     %s %d"%[c.unit.state,c.unit.alive,"备用弹带" if c.kind==1 else "炮弹",c.reserve]
			tx(info,w-381,210,16,IV)
			if live_armor:tx(c.orders.status(app.s,c),w-381,236,15,STABLE)
		if f.vision.outline and person and Model.Coordination.standing(person):
			box(Rect2(w-550,120,81,38),DEEP,LINE)
			mid("%.0f 米"%Model.Mind.radius(person),w-510,139,15,CYAN)
		if person and Model.Coordination.standing(person):intel(person)
	app.panel.draw(self)
	if show_pressure and Rect2(23,146,width,37).has_point(mouse):
		var at=351 if app.individual else 192
		box(Rect2(23,at,422,88),DARK,LINE)
		tx("近弹、命中和爆炸累积压制，隐蔽后恢复更快。",39,at+17,15,IV)
		tx("个人达到 35% 时压低姿势，75% 时暂停射击。",39,at+43,15,GOLD)
		tx("降至 45% 可重新接敌。按 F 查看步兵个人压制。",39,at+69,15,WEAK)
	if app.notice_time>0.:
		var notice_y=h-(203 if app.s.squad_count(app.team)>3 else 165)
		box(Rect2(w*.5-205,notice_y,410,39),DEEP,LINE)
		mid(app.notice,w*.5,notice_y+19,17,PALE)

func dialog():
	regions.clear()
	box(Rect2(0,0,w,h),Color("061113a6"))
	var x=w*.5
	var y=h*.5
	if app.confirm!="":
		box(Rect2(x-220,y-98,440,196),DEEP,LINE)
		mid("返回主菜单？" if app.confirm=="home" else "重开本局？",x,y-52,26)
		mid("当前进度将结束。",x,y-8,17,WEAK,REG)
		tab("cancel","继续观察",Rect2(x-186,y+26,179,48))
		tab("yes","确认",Rect2(x+7,y+26,179,48),false,true)
	else:
		var s=app.s
		box(Rect2(x-296,y-197,592,394),DEEP,LINE)
		mid("平局" if s.winner==2 else NAMES[s.winner]+"胜利",x,y-149,36,GOLD)
		mid(s.ended_by+"     "+clock_text(s.age),x,y-101,18,WEAK,REG)
		var table=[["阵营","在队","负伤","阵亡","救回","控制时间"]]
		for i in 2:table.append([NAMES[i],s.troops[i],s.injuries[i],s.fallen[i],s.rescued[i],clock_text(s.score[i])])
		for i in 3:
			for j in 6:mid(str(table[i][j]),x-220+j*88,y-42+i*42,17,WEAK if i==0 else SIDES[i-1])
		line(Vector2(x-260,y+79),Vector2(x+260,y+79))
		tab("home","主菜单",Rect2(x-258,y+107,145,53))
		tab("restart","重开本局",Rect2(x-104,y+107,172,53))
		tab("new","新一局",Rect2(x+77,y+107,181,53),false,true)

# At close zoom a distant range boundary may be off screen. Indicate the
# viewing direction at the selected person's feet, preserving the real mask.
func intel(m):
	var t=app.s.tick
	var memory=m.sense
	var looking=memory.searching(t) and not (m.aim_at.is_finite() and not m.pressing)
	var hearing=t<m.mind.sound_until and not m.aim_at.is_finite() and not memory.focus(t).is_finite()
	var label="个人目视   %d 人"%f.vision.count
	var shade=CYAN
	if looking:
		var message=memory.evidence(t)==Model.Tactics.REPORT
		var lapse=maxi(0,memory.age(t))
		label=("战友通报" if message else "最后目击")+"   %.1f 秒前"%(lapse*.1)
		shade=GOLD
	elif hearing:
		label="听到枪声   方位待查"
		shade=GOLD
	box(Rect2(w-228,161,205,34),DEEP,LINE)
	mid(label,w-126,178,15,shade)

# The uncertainty patch is deliberately hollow, ages in game time, and
# is drawn over fog without ever altering exploration or contact records.
func search_hint():
	if not f.vision.active or not f.vision.outline or not app.individual:return
	var m=f.actor
	var t=app.s.tick
	if not Model.Coordination.standing(m) or (m.aim_at.is_finite() and not m.pressing):return
	var memory=m.sense
	var clue=memory.searching(t)
	var heard=not clue and t<m.mind.sound_until and not memory.focus(t).is_finite()
	if not clue and not heard:return
	var p=Model.Tactics.patch(memory.focus(t)) if clue else m.mind.sound
	if not p.is_finite():return
	var eye=m.visible_at(f.saved_alpha)
	var start=f.project(eye,app.s.site.ground(eye)+.08)
	var centre=f.project(p,app.s.site.ground(p)+.12)
	var axis=start.direction_to(centre)
	if axis.is_zero_approx():return
	var ttl=memory.heard_until if memory.evidence(t)==Model.Tactics.REPORT else memory.observed+Model.Tactics.MEMORY
	if heard:ttl=m.mind.sound_until
	var fade=clampf((ttl-t)*.18,.12,1.)
	var col=Color(GOLD,fade*.95)
	# A broken bearing, never a crosshair on an unseen soldier.
	if start.distance_to(centre)>60.:
		var pointer=start+axis*clampf(2100./f.zoom,36.,104.)
		for i in [-1,1]:
			line(pointer-axis*12.+axis.orthogonal()*8.*i,pointer,Color(INK,.62*fade),5.)
			line(pointer-axis*12.+axis.orthogonal()*8.*i,pointer,col,2.5)
	if heard:return
	var radius=memory.uncertainty(t)
	if not Rect2(Vector2.ZERO,size).grow(radius*h/maxf(1.,f.zoom)).has_point(centre):return
	for i in 32:
		var a=TAU*i/32.
		var v=f.project(p+Vector2.from_angle(a)*radius,app.s.site.ground(p)+.12)
		var b=f.project(p+Vector2.from_angle(a+.108)*radius,app.s.site.ground(p)+.12)
		line(v,b,Color(INK,.45*fade),3.)
		line(v,b,col,1.6)

func sight_direction():
	if not f.vision.active or not f.vision.outline or not app.individual or f.zoom>=26.:return
	var m=f.actor
	if not Model.Coordination.standing(m):return
	var p=m.visible_at(f.saved_alpha)
	var height=app.s.site.ground(p)+.08
	var direction=m.visible_heading(f.saved_alpha)
	var sweep=acos(Model.Mind.cone(m,false))
	var arc=PackedVector2Array()
	var r=clampf(f.zoom*.14,.83,2.1)
	for i in 33:
		arc.append(f.project(p+Vector2.from_angle(direction+sweep*(float(i)/16.-1.))*r,height))
	var col=Color("78eaff") if app.team==0 else PALE
	draw_polyline(arc,Color(INK,.64),3.5,true)
	draw_polyline(arc,col,1.5,true)
	draw_circle(arc[16],3.4,col)

func _draw():
	regions.clear()
	calls.clear()
	call_boxes.clear()
	if not app or not app.s:return
	w=size.x
	h=size.y
	if app.menu:
		start_screen()
		return
	if app.clean:return
	objective()
	search_hint()
	sight_direction()
	app.panel.highlight(self)
	commands()
	markers()
	header()
	roster()
	readout()
	if app.confirm!="" or app.s.winner>=0:dialog()
