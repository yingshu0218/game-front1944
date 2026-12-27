extends RefCounted
## A page is always the original roster, so the same row remains usable
## after detaching, joining another squad, taking a casualty or returning.
const Form=preload("res://src/formation.gd")
const Org=preload("res://src/roster.gd")
var opened=false
var page=0
var picked=[]

func close():
	opened=false
	picked.clear()

func show(app,preselect=true):
	opened=true
	page=app.unit().lane if app.unit().kind==Org.INF else app.active_platoon()*3
	if preselect and app.individual and app.f.actor.home<app.s.squad_count(app.team):
		var m=app.f.actor
		page=m.home
		if Form.available(m):picked.append(m.identity)

func rows(app):
	var result=[]
	for u in app.s.groups[app.team]:
		for m in u.people:
			if m.home==page:result.append(m)
	result.sort_custom(func(a,b):return a.number<b.number)
	return result

func toggle(app,m):
	if picked.has(m.identity):picked.erase(m.identity)
	elif Form.available(m):picked.append(m.identity)
	else:app.notify_user("该队员暂时无法行动")

func handle(app,key):
	if not opened:return
	if key.begins_with("list_page"):
		page=int(key[-1])
	elif key.begins_with("list_pick"):
		var member=app.s.contact_system.actors.get(int(key.substr(9)))
		if member and member.home==page:toggle(app,member)
	elif key.begins_with("list_unit"):
		var u=app.s.contact_system.by_id.get(int(key.substr(9)))
		if u and u.team==app.team:
			# Selecting a group explicitly also exits individual dispatch.
			if app.individual:app.overview()
			app.choose(u.team,app.s.groups[u.team].find(u))
	elif key=="list_clear":picked.clear()
	elif key=="list_all":
		for m in rows(app):
			if Form.available(m) and m.identity not in picked:picked.append(m.identity)
	elif key=="list_group":app.regroup(picked,Form.GROUP)
	elif key=="list_separate":app.regroup(picked,Form.SEPARATE)
	elif key=="list_return":app.regroup(picked,Form.RETURN)

func highlight(h):
	if not opened:return
	var app=h.app
	for id in picked:
		var m=app.s.contact_system.actors[id]
		if m.lost:continue
		var at=h.f.surface_project(m.visible_at(h.f.saved_alpha),.12)
		var radius=clampf(435./h.f.zoom,7.,63.)
		h.draw_arc(at,radius,.0,TAU,36,h.INK,4.,true)
		h.draw_arc(at,radius,.0,TAU,36,h.PALE,2.,true)
		if h.f.zoom<27.:h.mid(Org.call_sign(m),at.x,at.y+radius+12.,15,h.INK)

func draw(h):
	if not opened:return
	var app=h.app
	var list=rows(app)
	var left=app.team==1 and not app.individual
	var x=23. if left else h.w-554.
	var y=194. if left else 122.
	var shorter=(12-list.size())*29
	var panel=Rect2(x,y,531.,555.-shorter)
	h.hit("list_bg",panel)
	h.box(panel,h.DARK,h.LINE)
	h.tx("步兵编组",x+16,y+24,20,h.IV,h.BOLD)
	h.tx("已选 %d 人"%picked.size(),x+122,y+25,16,h.PALE)
	h.tab("list_all","本页全选",Rect2(x+346,y+8,92,32),false,false,15)
	h.tab("list_clear","清空",Rect2(x+444,y+8,71,32),false,false,15)
	var pages=app.s.squad_count(app.team)
	var step=504./pages
	for i in pages:
		var count=0
		for id in picked:
			if app.s.contact_system.actors[id].home==i:count+=1
		var label=Org.squad_name(i)
		if count:label+=(" · %d"%count if pages==3 else "")
		h.tab("list_page"+str(i),label,Rect2(x+16+step*i,y+49,step-4,34),page==i,false,15)
		if count and pages>3:h.box(Rect2(x+18+step*i,y+79,step-8,3),h.GOLD)
	h.tx("原编号",x+46,y+100,14,h.MUTE)
	h.tx("职责",x+112,y+100,14,h.MUTE)
	h.tx("状态",x+224,y+100,14,h.MUTE)
	h.tx("个人压制",x+308,y+100,14,h.MUTE)
	h.mid("点击选队",x+466,y+100,14,h.MUTE,h.REG)
	for i in list.size():
		var m=list[i]
		var u=app.s.contact_system.owners[m.identity]
		var b=y+115+29*i
		var cy=b+13
		var chosen=m.identity in picked
		var rect=Rect2(x+14,b,399,27)
		var hover=h.hit("list_pick"+str(m.identity),rect)
		var enabled=Form.available(m)
		var col=h.IV if enabled else h.MUTE.darkened(.22)
		h.box(rect,h.HOT if hover or chosen else (h.DEEP if i%2==0 else h.DARK),h.GOLD if chosen else Color.TRANSPARENT)
		h.box(Rect2(x+23,cy-7,14,14),h.GOLD if chosen else h.INK,col if not chosen else h.GOLD)
		if chosen:h.stroke([-4,0,-1,3,4,-4],Vector2(x+30,cy),1.,h.INK,2.)
		h.tx(Org.call_sign(m),x+46,cy,15,h.PALE if chosen else col,h.BOLD)
		h.tx(m.duty,x+112,cy,15,col)
		var leader=u.lead>=0 and u.people[u.lead]==m and u.people.size()>1
		var status="带队" if leader else ("换弹" if m.refilling else Org.condition(m))
		if m.lost:status="阵亡"
		elif m.vault:status="翻越中"
		elif m.wounded>0.:status=Org.condition(m)
		elif m.pressure.pinned:status=m.pressure.caption()
		h.tx(status,x+224,cy,14,h.PINNED if m.pressure.pinned else (h.GOLD if leader else col))
		if h.Pressure.active(m):
			var tint=h.pressure_color(m.pressure.value,m.pressure.pinned)
			h.pressure_bar(Rect2(x+308,cy-3,51,6),m.pressure.value,tint)
			h.right("%d%%"%m.pressure.reading(),x+405,cy,14,tint if m.pressure.value>0. else h.MUTE,h.BOLD)
		else:h.right("—",x+405,cy,14,h.MUTE)
		h.tab("list_unit"+str(u.id),Org.title(u),Rect2(x+417,b,98,27),u==app.unit(),false,14)
	y-=shorter
	h.line(Vector2(x+16,y+466),Vector2(x+515,y+466))
	h.tx("可跨班勾选，右键地图派出所选队员。",x+16,y+483,15,h.WEAK)
	h.tab("list_group","单独行动" if picked.size()==1 else "编为一队",Rect2(x+16,y+501,163,41),false,not picked.is_empty(),16)
	h.tab("list_separate","拆为单兵",Rect2(x+184,y+501,163,41),false,false,16)
	h.tab("list_return","归原班",Rect2(x+352,y+501,163,41),false,false,16)
