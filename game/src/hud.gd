extends Control
const Study=preload("res://src/field_study.gd")
const Armor=preload("res://src/armor.gd")
const Org=preload("res://src/roster.gd")
const Model=preload("res://src/simulation.gd")
const REG=preload("res://assets/SansRegular.otf")
const BOLD=preload("res://assets/SansBold.otf")
const TALL=preload("res://assets/BarlowCondensed-Bold.ttf")
const FROST=preload("res://assets/winter_atlas.png")
const ATLAS=preload("res://assets/atlas.png")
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
const MODES=["基地经营","战术指挥","战争沙盒"]
const TEXT=["建设营地，生产增援，争夺物资与据点","指定攻占目标，班组自主行动并守卫据点","自由部署两军与车辆，观战或接管"]
const POINTS=["A","B","C"]
const BLACK=Color("070e11b0")
var app
var f
var s
var mouse:=Vector2.ZERO
var regions=[]
var mini=Rect2()
var tip=""
var tiprect=Rect2()
var post_labels=[]
var badges=[]
var vehicle_badges=[]
var illustrations=[]
var left_fade
var low_fade
var seedlines=[]
var paper
var w=1440.
var h=810.

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	for n in Org.BAG:illustrations.append(load("res://assets/company/card_%d.res"%n))
	left_fade=fade([Color("081111fe"),Color("0a1415f8"),Color("101a1bdc"),Color("0c151664"),Color("0c151600")],[0.,.32,.54,.73,1.],false)
	low_fade=fade([Color("050c0f00"),Color("060d10b8")],[0.,1.],true)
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

func icon(id,x,y,c=IV,k=1.):
	var p=Vector2(x,y)
	var a=1.6*maxf(1.,k*.85)
	match id:
		"lorry","medcar","ride","rider":
			stroke([-12,4,-12,-7,2,-7,2,4,-12,4],p,k,c,a)
			stroke([2,-4,8,-4,12,1,12,4,2,4],p,k,c,a)
			for i in [-7,7]:
				draw_circle(p+Vector2(i,6)*k,3.*k,c)
				draw_circle(p+Vector2(i,6)*k,k,INK)
			if id=="medcar":
				stroke([-8,-1.5,-2,-1.5],p,k,c,a)
				stroke([-5,-4.5,-5,1.5],p,k,c,a)
			elif id=="rider":stroke([-7,-1,0,-1,-3,-4],p,k,c,a)
		"track","nearest":
			draw_arc(p,7*k,0,TAU,24,c,a,true)
			draw_circle(p,2*k,c)
			for i in [-1,1]:
				stroke([0,5*i,0,11*i],p,k,c,a)
				stroke([5*i,0,11*i,0],p,k,c,a)
		"armor2","armor3","armor4","armor5":
			if id in ["armor2","armor3"]:
				stroke([-12,3,-12,-4,-1,-4,3,-8,7,-7,11,0,11,4,-12,4],p,k,c,a)
				if id=="armor3":
					stroke([-10,4,-10,8,1,8,3,4],p,k,c,a)
					stroke([-7,-5,-7,-12,-2,-10,-7,-8],p,k,c,a)
					draw_circle(p+Vector2(8,6)*k,2.8*k,c)
				else:
					for i in [-8,-1,7]:draw_circle(p+Vector2(i,6)*k,2.8*k,c)
			else:
				stroke([-12,1,11,1,8,7,-9,7,-12,1],p,k,c,a)
				stroke([-8,0,-6,-6,3,-6,7,0],p,k,c,a)
				stroke([5,-4,14,-4],p,k,c,a)
				if id=="armor5":
					stroke([-4,-7,-3,-10,2,-10,3,-7],p,k,c,a)
					stroke([-6,4,6,4],p,k,c,a)
		"escort":
			stroke([-11,3,-4,-5,2,-5,5,-2,5,2,-1,8,-7,8,-11,3],p,k,c,a)
			stroke([11,-3,4,5,-2,5,-5,2,-5,-2,1,-8,7,-8,11,-3],p,k,c,a)
		"stance":
			draw_circle(p+Vector2(3,-9)*k,3.*k,c)
			stroke([1,-5,-4,1,6,3,7,10],p,k,c,a+1.)
			stroke([0,-4,4,0,10,-2],p,k,c,a)
			stroke([-4,1,-1,9,-11,9],p,k,c,a+1.)
		"lineup":
			for i in [-1,0,1]:
				for j in [-1,1]:draw_circle(p+Vector2(i*8,j*4.5+abs(i)*2)*k,k*2.35,c)
		"drop":
			stroke([-9,-9,9,9],p,k,c,a)
			stroke([-9,9,9,-9],p,k,c,a)
		"flag","0":
			stroke([-8,10,-8,-10,8,-10,5,-4,8,2,-8,2],p,k,c,a)
			stroke([-12,10,7,10],p,k,c,a)
		"1","auto":
			for i in [-5,2]:stroke([-10,i+5,0,i-2,10,i+5],p,k,c,a*1.6)
		"2":
			stroke([-12,-5,0,-12,12,-5,0,2,-12,-5],p,k,c,a)
			for i in [0,5]:stroke([-12,i,0,i+7,12,i],p,k,c,a)
		"start","resume":
			poly([-6,-9,-6,9,8,0],c,p,k)
		"pause":
			for i in [-5,1]:box(Rect2(x+i*k,y-7*k,4*k,14*k),c)
		"exit":
			stroke([-9,-9,9,9],p,k,c,a);stroke([-9,9,9,-9],p,k,c,a)
		"help":
			draw_arc(p,10*k,0,TAU,32,c,a,true)
			mid("?",x,y-1,int(19*k),c,TALL)
		"quality":
			stroke([-10,-8,10,-8,10,5,-10,5,-10,-8],p,k,c,a)
			stroke([-6,10,6,10],p,k,c,a)
			stroke([0,5,0,10],p,k,c,a)
		"sound","silent":
			poly([-10,-4,-6,-4,0,-10,0,10,-6,4,-10,4],c,p,k)
			if id=="sound":
				for i in [6,10]:draw_arc(p,k*i,-.78,.78,15,c,a,true)
			else:
				stroke([4,-4,11,4],p,k,c,a);stroke([4,4,11,-4],p,k,c,a)
		"select":
			for i in [-1,1]:
				for j in [-1,1]:stroke([i*5,j*9,i*10,j*9,i*10,j*4],p,k,c,a)
			draw_circle(p,3.8*k,c)
		"back":
			stroke([1,-7,-7,0,1,7],p,k,c,a*1.42);stroke([-6,0,10,0],p,k,c,a*1.42)
		"hold":
			stroke([-9,-8,0,-11,9,-8,8,3,0,10,-8,3,-9,-8],p,k,c,a)
			stroke([0,-6,0,4],p,k,c,a)
		"dig":
			stroke([-12,-5,-6,-5,-4,5,4,5,6,-5,12,-5],p,k,c,a*1.6)
			stroke([-12,10,12,10],p,k,c,a)
		"boost","med":
			poly([-3,-10,3,-10,3,-3,10,-3,10,3,3,3,3,10,-3,10,-3,3,-10,3,-10,-3,-3,-3],c,p,k)
		"objective":
			stroke([-6,10,-6,-10,8,-7,-6,-2],p,k,c,a)
			stroke([-10,10,0,10],p,k,c,a)
		"move":
			stroke([-9,8,8,-9,8,2],p,k,c,a*1.54);stroke([8,-9,-3,-9],p,k,c,a*1.54)
		"selectall":
			for i in [-1,0,1]:draw_circle(p+Vector2(i*7,abs(i)*2-4)*k,k*2.7,c)
			stroke([-10,7,-9,2,9,2,10,7],p,k,c,a)
		"menu":
			for i in [-6,0,6]:stroke([-9,i,9,i],p,k,c,a)
		"camp":
			stroke([-11,8,0,-9,11,8,-11,8],p,k,c,a)
			stroke([-4,8,0,1,4,8],p,k,c,a)
		"arrow":
			stroke([-12,0,10,0,3,-7],p,k,c,a);stroke([10,0,3,7],p,k,c,a)
		"clock":
			draw_arc(p,k*8.,0,TAU,26,c,a,true);stroke([0,-5,0,0,4,2],p,k,c,a)
		"pin":
			draw_arc(p,k*7.,0,TAU,26,c,a,true)
			for i in [-1,1]:
				stroke([0,i*5,0,i*11],p,k,c,a);stroke([i*5,0,i*11,0],p,k,c,a)
		"crate":
			stroke([-10,-8,10,-8,10,8,-10,8,-10,-8,10,8],p,k,c,a)
			stroke([-10,8,10,-8],p,k,c,a)
		_:
			mid(id,x,y,16,c,BOLD)

func hot(rect,key,desc=""):
	regions.append([rect,key])
	var is_over=rect.has_point(mouse)
	if is_over and desc!="":
		tip=desc
		tiprect=rect
	return is_over

func where(p):
	for j in range(regions.size()-1,-1,-1):
		if regions[j][0].has_point(p):return regions[j][1]
	return ""

func btn(rect,key,label,active=false,desc="",highlight=false):
	var over=hot(rect,key,desc)
	var fill=Color("233032ed") if not over else Color("374746")
	var border=GOLD if active else (Color("84908a") if over else LINE)
	if active:fill=Color("443f2d")
	if highlight:fill=PALE if over else GOLD
	box(rect,fill,border)
	var p=rect.get_center()
	mid(label,p.x,p.y-1,15,INK if highlight else (GOLD if active else IV))

func square(x,y,id,img,desc,on=false):
	var rect=Rect2(x,y,42,40)
	var over=hot(rect,id,desc)
	box(rect,Color("3a4847") if over else DARK,GOLD if on else LINE)
	icon(img,x+21,y+20,GOLD if on or over else IV,.88)

func large_btn(rect,key,label):
	var over=hot(rect,key)
	box(rect,PALE if over else GOLD)
	var p=rect.get_center()
	mid(label,p.x,p.y-1,21,INK,BOLD)
	icon("arrow",rect.end.x-34,p.y,INK,1.15)
	for i in 5:
		line(Vector2(rect.position.x+9+i*6,rect.end.y-7),Vector2(rect.position.x+17+i*6,rect.end.y-20),Color("30271450"),2.)

func _draw():
	if not app or not f or not s:return
	w=size.x
	h=size.y
	regions.clear()
	post_labels.clear()
	badges.clear()
	vehicle_badges.clear()
	tip=""
	mouse=get_local_mouse_position()
	if app.duel:duel_scene()
	elif app.street:street_scene()
	elif app.trial:test_run()
	elif app.drill:rehearsal()
	elif app.menu:main_menu()
	else:battle()
	if app.pop!="" or (s.winner>=0 and not app.street):
		tip=""
		regions.clear()
		badges.clear()
		dialog()
	if not tip.is_empty():
		var length=REG.get_string_size(tip,0,-1,15).x+32
		var xp=clampf(tiprect.get_center().x-length*.5,12,w-length-12)
		var yp=tiprect.position.y-46 if tiprect.position.y>70 else tiprect.end.y+8
		box(Rect2(xp,yp,length,37),DARK,Color("68746e"))
		mid(tip,xp+length*.5,yp+18,15,IV,REG)
	mouse_default_cursor_shape=CURSOR_POINTING_HAND if where(mouse) not in ["","guard","map"] else CURSOR_ARROW
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if mouse_default_cursor_shape==CURSOR_POINTING_HAND else Input.CURSOR_ARROW)

func pixel_button(rect):
	var desc="当前为柔化像素画面，点击恢复原分辨率" if f.pixel_view else "降低场景分辨率，保留清晰界面"
	btn(rect,"pixel_view",("像素" if f.pixel_view else "原画")+"  F10",f.pixel_view,desc)

func main_menu():
	draw_texture_rect(left_fade,Rect2(0,0,maxf(985,w*.7),h),false)
	draw_texture_rect(low_fade,Rect2(0,h-205,w,205),false)
	draw_texture_rect(paper,Rect2(0,0,w,h),true)
	var x=maxf(72.,w*.055)
	var y=(h-810)*.5
	var mw=446.
	var p=Vector2(x+16,y+57)
	stroke([-16,-16,16,-16,16,6,0,18,-16,6,-16,-16],p,1.,GOLD,2.)
	icon("1",p.x,p.y-1,GOLD,.89)
	tx("WESTERN   FRONT",x+50,y+57,21,IV,TALL)
	line(Vector2(x+208,y+46),Vector2(x+208,y+68),Color("c4c9b252"))
	tx("NORMANDY    /    WINTER" if f.season.winter else "NORMANDY    /    SUMMER",x+224,y+57,17,GOLD,TALL)
	tx("西线",x-5,y+146,95,IV,BOLD)
	tx("1944",x+210,y+143,136,GOLD,TALL)
	for a in [0,1]:
		line(Vector2(x,y+214+a*4),Vector2(x+mw,y+214+a*4),Color("c1c4af52"))
	tx("作战模式",x,y+242,16,MUTE,BOLD)
	right("0%d   /   03"%(app.mode+1),x+mw,y+242,16,MUTE,TALL)
	for i in 3:
		var r=Rect2(x,y+264+i*79,mw,71)
		var selected=app.mode==i
		var over=hot(r,"mode"+str(i))
		var cy=r.get_center().y
		var col=GOLD if selected else (IV if over else MUTE)
		box(r,Color("e6c57f22") if selected else (Color("9fb3ab26") if over else Color("90a49c13")),Color("d9b670") if selected else LINE)
		if selected:box(Rect2(x,cy-35,4,70),GOLD)
		icon(str(i),x+38,cy,col,1.19)
		line(Vector2(x+71,cy-19),Vector2(x+71,cy+19),LINE)
		tx(MODES[i],x+92,cy-12,20,GOLD if selected else IV,BOLD)
		tx(TEXT[i],x+92,cy+14,14,Color("c8cec5"),REG)
		var c=Vector2(r.end.x-25,cy)
		draw_arc(c,7,0,TAU,28,col,1.5,true)
		if selected:draw_circle(c,3.7,GOLD)
	tx("战场人数",x,y+534,16,MUTE,BOLD)
	tx("指挥阵营" if app.mode!=2 else "起始阵营",x,y+593,16,MUTE,BOLD)
	for i in 3:
		var rr=Rect2(x+97+119*i,y+514,111,42)
		var on=hot(rr,"size"+str(i))
		var active=app.count==300+i*100
		box(rr,Color("504934b0") if active else (Color("374545") if on else Color("172224ee")),GOLD if active else LINE)
		mid(str(300+i*100),rr.get_center().x,rr.get_center().y-1,23,GOLD if active else IV,TALL)
	for i in 2:
		var rr=Rect2(x+97+178*i,y+572,171,42)
		var over=hot(rr,"team"+str(i))
		var active=app.player==i
		box(rr,Color(SIDES[i],.14) if active else (Color("374545") if over else Color("172224ee")),SIDES[i] if active else LINE)
		var c=rr.get_center()
		poly([0,-6,6,0,0,6,-6,0],SIDES[i],c+Vector2(-30,0))
		mid(NAMES[i],c.x+10,c.y-1,17,IV)
	large_btn(Rect2(x,y+648,mw,61),"launch","开始部署" if app.mode==2 else "进入战场")
	tx("每方 %d 人，含 20 名后备兵员"%int(app.count/2) if app.mode==0 else "双方各 %d 人    /    单人  ·  本地模拟"%int(app.count/2),x,y+744,14,MUTE)
	right("V 0.27.0",x+mw,y+744,16,MUTE,TALL)
	var xx=w-66
	pixel_button(Rect2(xx-540,39,118,40))
	btn(Rect2(xx-416,39,136,40),"season",("冬季" if f.season.winter else "夏季")+"    [ F6 ]",false,"切换冬夏景观，保留当前对局和视角")
	btn(Rect2(xx-274,39,130,40),"weather",f.skies.title()+"    [ F8 ]",false,"切换三种天气，只改变画面与环境音")
	square(xx-136,39,"sound","sound" if app.sound else "silent","声音开关  [ V ]",app.sound)
	square(xx-88,39,"quality","quality","画质  ·  "+("轻量" if f.lite else "标准")+"，点击切换")
	square(xx-40,39,"help","help","查看玩法与操作  [ F1 ]")
	var walk_button=Rect2(xx-256,h-660,256,57)
	var walk_hot=hot(walk_button,"crossing","跟拍行进交火，观察跑动、侧移和收步。按 T 慢放，按 B 看全景。")
	box(walk_button,PALE if walk_hot else GOLD)
	icon("start",xx-226,h-632,INK,.88)
	tx("行进交火",xx-198,h-632,19,INK,BOLD)
	right("[ F ]",xx-19,h-632,16,INK,BOLD)
	var pose_hot=hot(Rect2(xx-256,h-592,256,57),"study","分段查看步兵失衡、倒地、同伴照护和起身。按数字键切换片段。")
	box(Rect2(xx-256,h-592,256,57),Color("3d392bfa") if pose_hot else DARK,GOLD)
	icon("start",xx-226,h-564,GOLD,.88)
	tx("受伤与救护",xx-198,h-564,19,IV,BOLD)
	right("[ Y ]",xx-19,h-564,16,GOLD,BOLD)
	var duel_hot=hot(Rect2(xx-256,h-524,256,57),"duel","谢尔曼与四号坦克在村道相遇，按 1、2 切换跟拍。")
	box(Rect2(xx-256,h-524,256,57),Color("3d392bfa") if duel_hot else DARK,GOLD)
	icon("armor4",xx-226,h-496,GOLD,.98)
	tx("装甲遭遇战",xx-198,h-496,19,IV,BOLD)
	right("[ J ]",xx-19,h-496,16,GOLD,BOLD)
	var scene=Rect2(xx-256,h-456,256,57)
	var join=hot(scene,"street","美军 12 人与德军 9 人在钟楼街口相遇。自动开场，点击装备切换跟拍。")
	box(scene,Color("3d392bfa") if join else DARK,GOLD)
	icon("start",xx-226,h-428,GOLD,.89)
	tx("街口遭遇战",xx-198,h-428,19,IV,BOLD)
	right("[ B ]",xx-19,h-428,16,GOLD,BOLD)
	var close_shot=Rect2(xx-256,h-388,256,57)
	var choose_shot=hot(close_shot,"motion_view","跟拍第 12 号队员。四分之一速开场，按英文句号键逐帧查看动作")
	box(close_shot,Color("3d392bfa") if choose_shot else DARK,GOLD)
	icon("start",xx-226,h-360,GOLD,.86)
	tx("瞄准慢放",xx-198,h-360,19,IV,BOLD)
	right("[ 9 ]",xx-19,h-360,16,GOLD,BOLD)
	var sheet=Rect2(xx-256,h-320,256,57)
	var over_sheet=hot(sheet,"roster","并排查看美军和德军的步兵班编制与游戏装备")
	box(sheet,Color("3d392bfa") if over_sheet else DARK,GOLD)
	icon("select",xx-226,h-292,GOLD,.94)
	tx("步兵编制",xx-198,h-292,19,IV,BOLD)
	right("[ 0 ]",xx-19,h-292,16,GOLD,BOLD)
	var drive=Rect2(xx-256,h-253,256,57)
	var drive_over=hot(drive,"trial","选择六种车辆，按 W、A、S、D 试驾并测试制动距离")
	box(drive,Color("3d392bfa") if drive_over else DARK,GOLD)
	icon("lorry",xx-226,h-225,GOLD,.95)
	tx("车辆试驾",xx-198,h-225,19,IV,BOLD)
	right("[ C ]",xx-19,h-225,16,GOLD,BOLD)
	var preview=Rect2(xx-256,h-186,256,57)
	var over=hot(preview,"rehearse","直接跟拍同一名士兵，可跳转片段、慢放和逐帧观察")
	box(preview,Color("3d392bfa") if over else DARK,GOLD)
	icon("start",xx-226,h-157,GOLD,.86)
	tx("动作演练",xx-198,h-158,19,IV,BOLD)
	right("[ X ]",xx-19,h-158,16,GOLD,BOLD)
	right("诺曼底   ·   圣弥村",xx,h-84,30,IV,BOLD)
	line(Vector2(xx-256,h-55),Vector2(xx,h-55),Color(IV,.65),1.)
	for z in 8:line(Vector2(xx-z*12,h-55),Vector2(xx-z*12,h-48),IV)



func duel_scene():
	var d=app.duel
	if app.clean:return
	var v=d.cars[d.side]
	var c=w*.5
	if d.waiting:
		var b=c-304
		var y=h-156.
		box(Rect2(b,y,608,105),DARK,LINE)
		box(Rect2(b,y,4,105),GOLD)
		tx("装甲遭遇战    /    "+NAMES[d.side],b+23,y+27,16,GOLD,BOLD)
		tx(v.display(),b+23,y+65,30,IV,BOLD)
		box(Rect2(b+302,y+17,280,42),GOLD)
		mid("点击画面开始跟拍",b+442,y+38,18,INK,BOLD)
		mid("1 / 2 换车    ·    B 全景    ·    V 静音" if app.sound else "按 V 开启声音并跟拍",b+442,y+79,15,IV,REG)
		hot(Rect2(0,0,w,h),"start_duel")
		return
	var edge=29.
	box(Rect2(edge,23,263,58),DARK,LINE)
	box(Rect2(edge,23,4,58),GOLD)
	icon("armor4",edge+30,52,GOLD,.95)
	tx("装甲遭遇战",edge+54,52,19,IV,BOLD)
	right("%05.1f s"%s.age,edge+244,52,21,GOLD,TALL)
	box(Rect2(c-274,23,548,62),DARK,LINE)
	for i in 2:
		var other=d.cars[i]
		var hp=other.hp/Armor.INTEGRITY[4]
		var x=c-258+i*322
		var tone=SIDES[i]
		tx(other.display(),x,45,17,tone,BOLD)
		right("%d / %d"%[ceili(other.hp),Armor.INTEGRITY[4]] if other.active else "已退出",x+194,45,16,IV,BOLD)
		box(Rect2(x,65,194,6),Color("454946"))
		box(Rect2(x+194*i*(1.-hp),65,194*hp,6),tone)
		if d.broad:
			var p=f.project(other.body,4.)
			p.y-=42.
			var region=Rect2(p.x-79,p.y-17,158,36)
			var over=hot(region,"duel_us" if i==0 else "duel_de","切换跟拍")
			box(region,DARK,GOLD if over else tone)
			mid(other.display(),p.x,p.y,16,tone)
			line(p+Vector2(0,19),p+Vector2(0,37),tone,1.8)
	mid("%.0f 米"%d.cars[0].body.distance_to(d.cars[1].body),c,52,17,GOLD,BOLD)
	pixel_button(Rect2(w-edge-332,23,118,43))
	square(w-edge-206,24,"sound","sound" if app.sound else "silent","声音开关  [ V ]")
	btn(Rect2(w-edge-157,23,77,43),"duel_clean","隐藏 F9")
	btn(Rect2(w-edge-73,23,73,43),"duel_exit","返回")
	draw_texture_rect(low_fade,Rect2(0,h-177,w,177),false)
	var y0=h-128.
	var left=c-569.
	box(Rect2(left,y0,1138,106),DARK,LINE)
	var banner=NAMES[d.side]+"   /   "+v.display() if not d.broad else "圣弥村    /    全景"
	tx(banner,left+20,y0+28,18,SIDES[d.side] if not d.broad else GOLD,BOLD)
	if not d.broad:
		var stage="退出战斗" if not v.active else ("暂停" if app.paused else v.state)
		tx(stage,left+227,y0+28,16,MUTE,BOLD)
		var fire=s.tick-v.dual.last_main<5
		var rapid=s.tick-v.dual.last_secondary<4
		for i in 2:
			var x0=left+331+i*269
			var highlight=rapid if i==1 else fire
			var tint0=GOLD if highlight else IV
			var value=v.dual.pulses if i==1 else v.dual.rounds
			var label="车载机枪" if i==1 else "主炮"
			tx(label+"    %d 米"%(Armor.Tank.SECOND_SPAN if i==1 else Armor.Tank.MAIN_SPAN),x0,y0+27,16,tint0,BOLD)
			right("%d 次"%value,x0+216,y0+27,16,tint0,BOLD)
			box(Rect2(x0,y0+43,216,3),Color("425154"))
			var amount=(1. if rapid else 0.) if i==1 else clampf(1.-v.cool/Armor.Tank.RESET,0.,1.)
			if v.active:box(Rect2(x0,y0+43,216*amount,3),GOLD if highlight else SIDES[d.side])
		right("Q / E 旋转    ·    滚轮缩放",left+1118,y0+27,15,MUTE)
	else:
		for i in 2:
			var g=d.cars[i].dual
			tx("%s    主炮 %d 次    车载机枪 %d 次"%[NAMES[i],g.rounds,g.pulses],left+286+i*422,y0+27,16,SIDES[i],BOLD)
	var row=y0+56.
	btn(Rect2(left+18,row,166,36),"duel_us","1    M4 谢尔曼",not d.broad and d.side==0)
	btn(Rect2(left+191,row,166,36),"duel_de","2    四号坦克",not d.broad and d.side==1)
	btn(Rect2(left+364,row,113,36),"duel_broad","全景   B",d.broad)
	btn(Rect2(left+484,row,166,36),"duel_auto","自动运镜    回车",d.automatic)
	btn(Rect2(left+657,row,137,36),"duel_speed",["1×","0.5×","0.25×"][d.speed]+"    T",d.speed>0)
	btn(Rect2(left+801,row,128,36),"duel_restart","重开   R")
	btn(Rect2(left+936,row,184,36),"duel_pause","继续    空格" if app.paused else "暂停    空格",false,"",app.paused)
	if d.result>=0:
		box(Rect2(c-228,103,456,82),DARK,GOLD)
		mid("双方战平" if d.result==2 else d.cars[d.result].display()+" 一方获胜",c,129,23,GOLD,BOLD)
		mid("按 1、2 查看两车，按 R 再来一局",c,161,15,IV,REG)

func test_run():
	if app.clean:return
	var t=app.trial
	var v=t.car
	var m=v.drive
	var kmh=v.visible_speed(f.saved_alpha)*3.6
	draw_texture_rect(low_fade,Rect2(0,h-205,w,205),false)
	box(Rect2(36,32,388,69),DARK,LINE)
	box(Rect2(36,32,5,69),GOLD)
	tx("车辆试驾",58,66,21,IV,BOLD)
	line(Vector2(162,48),Vector2(162,84),LINE)
	tx(v.display()+("  ·  满载" if t.loaded and not v.kind else ""),180,54,17,GOLD,BOLD)
	tx("已暂停" if app.paused else t.label(),180,80,15,MUTE)
	right("0%d / 06"%(v.kind+1),403,54,17,MUTE,TALL)
	pixel_button(Rect2(w-566,34,118,44))
	btn(Rect2(w-442,34,112,44),"season",("冬季" if f.season.winter else "夏季")+"  F6",false,"切换季节")
	btn(Rect2(w-324,34,108,44),"weather",f.skies.title()+"  F8",false,"切换天气")
	square(w-210,36,"sound","sound" if app.sound else "silent","声音开关  [ V ]",app.sound)
	btn(Rect2(w-160,34,124,44),"trial_exit","返回   Esc",false,"返回主菜单  [ C ]")
	var x=w*.5-518.
	var y=h-158.
	box(Rect2(x-18,y-12,1072,153),Color("0d1719f2"),LINE)
	for i in 6:
		btn(Rect2(x+i*173,y,166,35),"trial_kind"+str(i),str(i+1)+"   "+Armor.title(v.team,i),i==v.kind,"切换车型并从同一起点开始自动试车")
	line(Vector2(x,y+47),Vector2(x+1031,y+47),LINE)
	tx("%02d"%roundi(kmh),x+1,y+83,48,IV,TALL)
	tx("km/h",x+60,y+95,18,MUTE,TALL)
	tx(m.caption(),x+60,y+73,16,GOLD,BOLD)
	var left=x+134
	line(Vector2(left-15,y+59),Vector2(left-15,y+121),LINE)
	tx("公路" if m.road else "越野",left,y+71,16,IV,BOLD)
	var course="差速" if v.kind>=4 else "前轮"
	var angle=m.yaw_rate/Model.Fleet.Rolling.RATE[v.kind] if v.kind>=4 else m.steer/Model.Fleet.Rolling.ANGLE[v.kind]
	tx(course,left,y+101,15,MUTE)
	box(Rect2(left+43,y+99,76,4),Color("556260"))
	box(Rect2(left+81+minf(angle,.0)*38,y+97,absf(angle)*38,8),GOLD)
	line(Vector2(left+81,y+94),Vector2(left+81,y+108),IV)
	tx("制动距离",left+146,y+71,15,MUTE)
	tx("%.1f km/h"%t.start_kmh if t.start_kmh>.0 else "等待制动",left+146,y+102,15,IV)
	right("%.2f m"%t.distance if t.distance>=.0 else "—",left+305,y+84,31,GOLD,TALL)
	line(Vector2(x+466,y+59),Vector2(x+466,y+121),LINE)
	tx("W / S   前进与倒车        A / D   转向        空格   刹车        Q / E   转镜头",x+485,y+69,15,IV,BOLD)
	btn(Rect2(x+485,y+90,122,34),"trial_demo","自动试车  回车",t.automatic,"重新演示加速、制动和转弯，按方向键接管")
	btn(Rect2(x+614,y+90,95,34),"trial_reset","复位  R",false,"回到起点，等待手动驾驶")
	btn(Rect2(x+716,y+90,94,34),"trial_pause","继续  T" if app.paused else "暂停  T",app.paused,"暂停车辆，仍可用鼠标滚轮和 Q、E 观察")
	if v.kind==0:btn(Rect2(x+817,y+90,118,34),"trial_load","改为空载  B" if t.loaded else "改为满载  B",false,"切换空车和 10 人负载，再试一次")
	else:btn(Rect2(x+817,y+90,118,34),"trial_view","跟车  Home",false,"切换到车尾视角")
	btn(Rect2(x+942,y+90,89,34),"trial_hide","隐藏  F9",false,"按 F9 或 Esc 恢复界面")

func rehearsal():
	if app.clean:return
	var part=app.drill.section
	var study=app.drill is Study
	var duration=app.drill_duration()*.1
	if study and app.drill.waiting:
		var x0=w*.5-310.
		box(Rect2(x0,h-161,620,116),DARK,LINE)
		box(Rect2(x0,h-161,4,116),GOLD)
		tx("步兵动作  /  受伤与救护",x0+27,h-130,16,GOLD,BOLD)
		tx(app.drill.TITLES[part],x0+27,h-86,25,IV,BOLD)
		btn(Rect2(x0+331,h-136,266,47),"study_play","点击画面开始",false,"",true)
		tx("1 至 9 选段    ·    T 慢放    ·    空格暂停",x0+330,h-65,14,IV)
		hot(Rect2(0,0,w,h),"study_play")
		return
	var progress=app.drill_progress()
	var start=w*.5-464
	draw_texture_rect(low_fade,Rect2(0,h-166,w,166),false)
	box(Rect2(36,32,331,60),DARK,LINE)
	box(Rect2(36,32,4,60),GOLD)
	tx("伤员演练" if study else "动作演练",57,62,20,IV,BOLD)
	line(Vector2(155,46),Vector2(155,78),LINE)
	tx(Model.Pose.label(app.drill.group,app.drill.actor),175,62,17,GOLD,BOLD)
	right("0%d / 0%d"%[part+1,app.drill.PARTS.size()],348,62,16,MUTE,TALL)
	pixel_button(Rect2(w-566,34,118,44))
	btn(Rect2(w-442,34,112,44),"season",("冬季" if f.season.winter else "夏季")+"  F6",false,"切换季节")
	btn(Rect2(w-324,34,108,44),"weather",f.skies.title()+"  F8",false,"切换天气")
	square(w-210,36,"sound","sound" if app.sound else "silent","声音开关  [ V ]",app.sound)
	btn(Rect2(w-160,34,124,44),"drill_exit","返回   Esc",false,"返回主菜单  [ X ]")
	var y=h-123.
	box(Rect2(start-16,y-10,960,117),Color("0d1719ee"),LINE)
	if study:
		btn(Rect2(376,34,142,46),"drill_again","本段重播   R")
	var names=app.drill.PARTS
	for i in names.size():
		var x=start+(104 if study else 187)*i
		btn(Rect2(x,y,96 if study else 180,34),"drill_cut"+str(i),str(i+1)+"    "+names[i],i==part,"跳到这段的起点，保留当前速度和暂停状态")
	line(Vector2(start,y+46),Vector2(start+928,y+46),Color("55605d"),3.)
	line(Vector2(start,y+46),Vector2(start+928*progress,y+46),GOLD,3.)
	draw_circle(Vector2(start+928*progress,y+46),4.6,GOLD,true,-1,true)
	y+=59
	btn(Rect2(start,y,143,37),"drill_play","继续   空格" if app.paused else "暂停   空格",false,"播放或暂停",app.paused)
	btn(Rect2(start+150,y,114,37),"drill_slow",["1×","0.5×","0.25×"][app.drill_speed]+"   T",app.drill_speed>0,"切换原速、半速和四分之一速")
	btn(Rect2(start+271,y,115,37),"drill_step","下一帧   .",false,"暂停并向前走三十分之一秒")
	btn(Rect2(start+408,y,76,37),"drill_right","右转  Q",false,"也可以按住 Q 旋转镜头")
	btn(Rect2(start+490,y,76,37),"drill_left","左转  E",false,"也可以按住 E 旋转镜头")
	btn(Rect2(start+572,y,111,37),"drill_view","恢复机位",false,"恢复初始机位，鼠标滚轮可缩放")
	btn(Rect2(start+690,y,111,37),"drill_hide","隐藏  F9",false,"按 F9 或 Esc 重新显示")
	right("%04.1f  /  %.1f s"%[duration*progress,duration],start+927,y+18,18,IV,TALL)

func ring(p,r,col,thick=1.5):
	var pts=PackedVector2Array()
	for i in 45:pts.append(f.project(p+Vector2.from_angle(i*TAU/44.)*r,.18))
	draw_polyline(pts,col,thick,true)

var last_origin=Vector2.INF
var last_sight=null
var last_rev=-1
var last_reach=0.
var silhouette=PackedVector2Array()

var gauge=[]
func show_range():
	gauge.clear()
	if not app.measuring:return
	var origin=Vector2.ZERO
	var reach=0.
	var subject=""
	if app.car and app.car.active and app.car.kind>=2:
		origin=app.car.body
		reach=Model.Contact.DRIVE_REACH[app.car.kind]
		subject=app.car.display()
	elif app.chosen.size()==1:
		var u=app.chosen[0]
		if u.aboard or u.kind==2 or u.alive<=0:return
		var found=false
		for index in u.people.size():
			var i=((app.person_no if app.individual else 2)+index)%u.people.size()
			var man=u.people[i]
			if man.lost or man.wounded>0 or i<s.fleet.boarded_count(u):continue
			reach=Model.Contact.REACH[u.kind]
			origin=man.at
			subject="%02d 班 • %02d 号"%[u.id+1,i+1]
			found=true
			break
		if not found:return
	else:return
	if last_sight!=s.sight or last_origin!=origin or last_rev!=s.sight.revision or last_reach!=reach:
		last_sight=s.sight
		last_origin=origin
		last_reach=reach
		last_rev=s.sight.revision
		silhouette=s.sight.outline(origin,reach)
	var center=f.project(origin,.15)
	var aura=PackedVector2Array([center])
	var indices=PackedInt32Array()
	var n=silhouette.size()
	for i in n:
		aura.append(f.project(silhouette[i],.15))
		indices.append_array(PackedInt32Array([0,i+1,1+(i+1)%n]))
	var green=Color("89e3bc")
	if n>2:
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),indices,aura,PackedColorArray([Color(green,.136)]))
		aura[0]=aura[n]
		draw_polyline(aura,Color(green,.93),1.75,true)
		ring(origin,reach,Color(IV,.39),1.)
		if app.car and app.car.dual:
			var inner=PackedVector2Array()
			for q in silhouette:inner.append(f.project(origin.move_toward(q,Armor.Tank.SECOND_SPAN),.165))
			if not inner.is_empty():
				inner.append(inner[0])
				draw_polyline(inner,Color(GOLD,.96),1.6,true)
		if not app.car:ring(origin,Model.Contact.PERSONAL_SPACE,Color(GOLD,.79),1.6)
	draw_circle(center,7.,INK)
	draw_circle(center,4.2,green)
	var bar=Rect2(w-328.,127.,310.,75.)
	var pointer=f.ground(mouse)
	var d=origin.distance_to(pointer)
	var inside=absf(pointer.x)<=144. and absf(pointer.y)<=108.
	var stop=s.sight.clip(origin,origin.move_toward(pointer,reach))
	var blocked=stop.distance_to(origin)+.01<minf(reach,d)
	var too_close=d<Model.Contact.PERSONAL_SPACE
	var col=SIDES[1] if blocked else (GOLD if d>reach or too_close else green)
	var lab="建筑遮挡" if blocked else ("超出射程" if d>reach else ("距离过近" if too_close else "范围内"))
	if inside and not bar.has_point(mouse) and mouse.y>65 and mouse.y<h-156:
		var tip_end=f.project(stop,.15)
		line(center,tip_end,Color(INK,.64),3.7)
		line(center,tip_end,col,1.8)
		if blocked or d>reach:draw_dashed_line(tip_end,mouse,Color(col,.95),1.7,6.)
		draw_arc(tip_end,5.,0,TAU,22,col,2.,true)
		draw_arc(mouse,9.,0,TAU,28,IV,1.5,true)
	else:
		lab="移动鼠标测距"
		d=-1.
		col=MUTE
	gauge=[bar,subject,reach,d,lab,col,green]

func draw_gauge():
	if gauge.is_empty():return
	var bar=gauge[0]
	var subject=gauge[1]
	var reach=gauge[2]
	var d=gauge[3]
	var lab=gauge[4]
	var col=gauge[5]
	var green=gauge[6]
	box(bar,DARK,LINE)
	hot(bar,"guard")
	tx(subject,bar.position.x+14,bar.position.y+19,15,IV,BOLD)
	if app.car and app.car.dual:
		right("主炮 %d"%reach,bar.end.x-101,bar.position.y+19,14,green,BOLD)
		right("机枪 %d 米"%Armor.Tank.SECOND_SPAN,bar.end.x-14,bar.position.y+19,14,GOLD,BOLD)
	else:right("射程 %d 米"%reach,bar.end.x-14,bar.position.y+19,15,green,BOLD)
	line(Vector2(bar.position.x+14,bar.position.y+37),Vector2(bar.end.x-14,bar.position.y+37),LINE)
	tx(("距离 %.1f 米"%d) if d>=0. else "单点观察",bar.position.x+14,bar.position.y+55,15,IV)
	right(lab,bar.end.x-14,bar.position.y+55,15,col,BOLD)

func observe_buttons():
	draw_gauge()
	var chosen=app.roster_unit()
	var label0="名册  [ 0 ]" if chosen else "编制  [ 0 ]"
	btn(Rect2(w-550,80,113,37),"roster",label0,false,"查看本班成员和健康状态，点选队员切换镜头" if chosen else "美军与德军步兵班编制对照")
	btn(Rect2(w-430,80,122,37),"range","射程   [ F2 ]",app.measuring,"选择一个班组或战斗车，显示可见范围并测距")
	var label="退出特写" if app.spotlight else ("等待接敌" if app.await_contact else "步兵特写")
	btn(Rect2(w-301,80,138,37),"closeup",label+"  [ F3 ]",app.await_contact or app.spotlight,"跟随正在交火的己方班组。未接敌时会等待")
	var aid="退出跟拍" if app.relief_watch else "救护跟拍"
	btn(Rect2(w-156,80,138,37),"rescue",aid+"  [ F4 ]",app.relief_watch,"跟随己方伤员，优先看担架转运。再次点击退出")
	if app.relief_watch or (app.spotlight and f.track_unit):
		var r=Rect2(w-328,126,310,78)
		box(r,DARK,LINE)
		hot(r,"guard")
		var title="等候己方救护"
		var sub="开始行动后自动跟拍，可按 T 加速" if app.paused else "有救护任务时自动拉近，可按 T 加速"
		var right_text="救护跟拍"
		if app.spotlight:
			var u=f.track_unit
			title="第 %02d 班  ·  %s"%[u.id+1,u.state]
			right_text="步兵特写"
			var yielding_count=0
			for member in u.people:
				if member.yielding:yielding_count+=1
			if u.relay.active:
				sub="掩护 %d    %s %d    已就位 %d"%[u.relay.support_count,"前进" if u.relay.started else "等待",u.relay.forward_count-u.relay.settled_count,u.relay.settled_count]
			else:
				sub="在掩体 %d    移动 %d    暂避 %d    让路 %d"%[u.sheltered,u.hurrying,u.regaining,yielding_count]
			if u.evading>0:sub+="   避弹 %d"%u.evading
		elif app.current_job:
			var j=app.current_job
			title=j.title()
			if j.waiting>0 and j.phase==2:title="转运暂停"
			if not s.relief.jobs.has(j):
				title="起身归队" if j.patient.wounded<=0. and not j.patient.lost else "转运中止"
			sub="第 %02d 班救护  ·  第 %02d 班伤员"%[j.squad.id+1,j.host.id+1]
			right_text="本方送达 %d 人"%s.relief.deliveries[s.side]
		tx(title,w-314,146,16,IV,BOLD)
		right(right_text,w-32,146,14,GOLD,BOLD)
		line(Vector2(w-314,165),Vector2(w-32,165),LINE)
		tx(sub,w-314,184,14,MUTE)
	if app.individual and f.actor and f.track_unit:
		var r=Rect2(w-328,126,310,175)
		box(r,DARK,LINE)
		hot(r,"guard")
		tx("第 %02d 班  ·  %02d 号"%[f.track_unit.id+1,app.person_no+1],w-315,147,16,IV,BOLD)
		right(Model.Pose.label(f.track_unit,f.actor),w-32,147,15,GOLD,BOLD)
		var focus_name=["全身","面部","脚步"][f.lens]
		var next_name=["面部","脚步","全身"][f.lens]
		var man=f.actor
		tx(man.duty+"   ·   "+Org.KIT[man.kit],w-315,177,15,IV)
		right(Org.condition(man),w-32,177,14,GOLD if man.hp<.88 else Color("96d8ac"),BOLD)
		line(Vector2(w-315,194),Vector2(w-31,194),LINE)
		tx(focus_name+"近景",w-315,220,15,MUTE,BOLD)
		btn(Rect2(w-214,203,184,35),"lens","看"+next_name+"    [ 回车 ]",false,"切换面部、脚步和全身镜头，暂停时也可切换")
		btn(Rect2(w-316,250,134,39),"next_person","换一人    →",false,"切换到下一名队友，也可按左右方括号")
		btn(Rect2(w-175,250,145,39),"track","退出近景   [ X ]",true,"恢复原来的镜头距离")
	elif f.track_unit!=null and not app.spotlight:
		btn(Rect2(w-163,214 if app.measuring else 126,145,35),"track","跟随中   [ X ]",true,"点击停止跟随")

func selected_areas():
	var areas={}
	for u in app.chosen:
		if u.mission and not areas.has(u.mission.center):areas[u.mission.center]=u.mission
	return areas

func show_areas():
	if f.zoom<15. and (app.spotlight or app.relief_watch or app.individual):return
	if app.targeting and where(mouse)=="" and mouse.y>=63 and mouse.y<h-156:
		var point=app.objective_point(mouse,f.ground(mouse),"")
		if absf(point.x)<144. and absf(point.y)<108.:
			var k=Model.AreaOrder.at_post(s,point)
			if k>=0:point=Model.POSTS[k]
			ring(point,Model.AreaOrder.POST_RADIUS if k>=0 else Model.AreaOrder.LOCAL_RADIUS,PALE,2.)
	for task in selected_areas().values():
		var accent=Color("96dcb5") if task.secured else GOLD
		ring(task.center,task.radius,Color(accent,.86),2.6)
		if task.post>=0:continue
		var p=f.project(task.center,1.8)
		if p.x<0 or p.y<0 or p.x>w or p.y>h:continue
		var area=Rect2(p.x-51,p.y-41,102,29)
		box(area,DARK,accent)
		icon("objective",p.x-35,p.y-27,accent,.72)
		mid("守卫区域" if task.secured else "指定区域",p.x+9,p.y-27,14,IV,BOLD)
		box(Rect2(p.x-51,p.y-14,102.*task.progress,3),accent)
		line(p-Vector2(0,12),p,accent,1.7)

func labels():
	show_range()
	var bounds=[Vector2(-144,-108),Vector2(144,-108),Vector2(144,108),Vector2(-144,108)]
	for i in 4:
		draw_dashed_line(f.project(bounds[i]),f.project(bounds[(i+1)%4]),Color(GOLD,.79),1.5,10.)
	var offset=f.zoom
	var cursor=mouse
	var hover_unit=null
	var used=[]
	if app.chosen.size()<=8 and (f.zoom>=15. or not (app.spotlight or app.individual or app.relief_watch)):
		for u in app.chosen:
			if not u.path.is_empty() and (not u.auto or u.mission):
				route_line(u.pos,u.path,u.dest,Color(GOLD,.88))
	for j in 3:
		var col=SIDES[s.owner[j]] if s.owner[j]>=0 else IV
		var p=f.project(Model.POSTS[j],5.9)
		if p.x<0 or p.x>w or p.y<0 or p.y>h:continue
		ring(Model.POSTS[j],15,Color(col,.46),1.75)
		var bar=Rect2(p.x-54,p.y-36,108,33)
		if s.tick>0 and not app.paused:
			p.y-=clampf(4600./f.zoom,34.,108.)
			bar.position.y=p.y-36
			line(bar.get_center()+Vector2(0,16),f.project(Model.POSTS[j],5.9),Color(col,.59))
		post_labels.append([bar,j])
		used.append(Vector3(bar.get_center().x,bar.get_center().y,113.))
		box(bar,DARK,Color(col,.67))
		box(Rect2(bar.position,Vector2(32,33)),col)
		mid(POINTS[j],p.x-38,p.y-20,21,INK,TALL)
		mid(Model.LOCATIONS[j],p.x+16,p.y-20,15,IV,BOLD)
		var length=108*absf(s.control[j])
		box(Rect2(p.x-54,p.y-4,length,3),SIDES[0 if s.control[j]>=0 else 1])
	for i in 2:
		var p=f.project(Model.HOMES[i],7.5)
		if p.x<0 or p.x>w:continue
		box(Rect2(p.x-54,p.y-18,108,32),DARK,SIDES[i])
		mid(NAMES[i]+"营地",p.x,p.y-3,15,SIDES[i])
	for build in s.structures:
		var b=f.project(build.pos,4.2)
		var label=Model.KINDS[build.kind]+(" · %ds"%ceili(build.timer) if build.timer>0 else "")
		box(Rect2(b-Vector2(50,24),Vector2(100,25)),DARK,LINE)
		mid(label,b.x,b.y-12,13,SIDES[build.team])
	show_areas()
	vehicles(used)
	for u in s.units:
		if u.total()<=0 or u.aboard:continue
		var sel=app.chosen.has(u)
		var color=SIDES[u.team]
		var p=f.project(u.pos,2.7)
		if f.zoom<15. and (app.spotlight or app.relief_watch or app.individual):continue
		if sel:
			if app.chosen.size()<=8:ring(u.pos,4.55,Color(PALE,.69),1.4)
			if f.zoom<86 and app.chosen.size()<=2:
				for j in range(s.fleet.boarded_count(u),u.people.size()):
					var unit=u.people[j]
					if unit.lost:continue
					var t=f.project(unit.at,.1)
					draw_arc(t,clampf(460./f.zoom,3,14),0,TAU,15,PALE if unit.wounded<=0. else SIDES[1],1.3,true)
		if p.x<5 or p.y<48 or p.x>w-5 or p.y>h-35:continue
		if app.clean: continue
		var small=f.zoom>119. or (u.contact and f.zoom>46. and not sel)
		var size_x=22 if small else 43
		p.y-=small_gap(small)
		var shift=0
		while shift<5:
			var clash=false
			for c in used:
				if abs(c.x-p.x)<(size_x*.5+c.z*.5+2) and abs(c.y-p.y)<23.:
					clash=true
					break
			if not clash:break
			p.y-=24
			shift+=1
		used.append(Vector3(p.x,p.y,size_x))
		var boxr=Rect2(p.x-size_x*.5,p.y-12,size_x,22)
		if shift>0:line(p+Vector2(0,11),f.project(u.pos,1.8),Color(color,.48),1.)
		badges.append([boxr.grow(3),u])
		var ho=boxr.has_point(cursor)
		if ho:hover_unit=u
		box(boxr,INK if not sel else Color("4a4132"),PALE if sel or ho else Color(color,.9),2 if sel else 1)
		icon(["1","dig","med"][u.kind],p.x if small else p.x-10,p.y-1,GOLD if sel else color,.58)
		if not small:mid(u.alive,p.x+10,p.y-1,15,IV,TALL)
		box(Rect2(boxr.position.x,boxr.end.y-1,size_x*u.alive/float(u.people.size()),2),color)
		if u.hurt>0:draw_circle(boxr.end+Vector2(-1,-18),3.,GOLD)
	if hover_unit:
		tip="第 %02d 班   %s   ·   %s   ·   士气 %d   ·   伤员 %d"%[hover_unit.id+1,Model.TYPES[hover_unit.kind],hover_unit.state,int(hover_unit.morale),hover_unit.hurt]
		tiprect=Rect2(cursor-Vector2(8,9),Vector2(16,18))
	if app.drag and app.origin.distance_to(mouse)>6:
		box(Rect2(app.origin,mouse-app.origin).abs(),Color(CYAN,.14),CYAN)
	if app.build_kind>=0:
		var spot=f.ground(cursor)
		var free=s.site_error(s.side,spot)==""
		ring(Model.HOMES[s.side],42,Color(GOLD,.85),2.)
		ring(spot,5.,CYAN if free else SIDES[1],2.)
		box(Rect2(cursor+Vector2(15,-40),Vector2(183,30)),DARK,LINE)
		tx("放置 "+Model.KINDS[app.build_kind] if free else "此处无法建设",cursor.x+30,cursor.y-26,15,CYAN if free else SIDES[1])

func small_gap(small):
	return 9 if small else 21

func radar_point(p):
	return mini.position+(p+Model.HALF)/(Model.HALF*2.)*mini.size

func radar_world(p):
	return (p-mini.position)/mini.size*Model.HALF*2.-Model.HALF

func radar():
	var panel=Rect2(18,h-224,262,207)
	box(panel,DARK,LINE)
	hot(panel,"guard")
	mini=Rect2(25,h-216,248,186)
	hot(mini,"map")
	draw_texture_rect(FROST if f.season.winter else ATLAS,mini,false,Color(.51,.56,.63) if f.season.winter else Color(.72,.79,.78))
	box(mini,Color("1629234a"))
	for i in 1+7:
		var x=mini.position.x+i*31
		line(Vector2(x,mini.position.y),Vector2(x,mini.end.y),Color(IV,.14))
	for i in 7:
		var y=mini.position.y+i*31
		line(Vector2(mini.position.x,y),Vector2(mini.end.x,y),Color(IV,.14))
	for t in 2:
		var p=radar_point(Model.HOMES[t])
		box(Rect2(p-Vector2(5,5),Vector2(10,10)),SIDES[t],INK)
	for u in s.units:
		if u.alive<=0 or u.aboard:continue
		var p=radar_point(u.pos)
		if app.chosen.has(u):draw_circle(p,4.5,IV)
		draw_circle(p,2.85,INK)
		draw_circle(p,2.4,SIDES[u.team])
	for v in s.fleet.cars:
		if not v.active:continue
		var p=radar_point(v.body)
		box(Rect2(p.x-4.9,p.y-4.3,9.8,8.6),INK,GOLD if v==app.car else SIDES[v.team])
		if v.kind==1:icon("med",p.x,p.y,IV,.28)
		elif v.kind>=2:
			poly([0,-4,4,0,0,4,-4,0],GOLD if v==app.car else SIDES[v.team],p)
		else:box(Rect2(p.x-2.5,p.y-1.6,5,3.2),SIDES[v.team])
	for j in 3:
		var p=radar_point(Model.POSTS[j])
		poly([0,-11,11,0,0,11,-11,0],INK,p)
		var c=SIDES[s.owner[j]] if s.owner[j]>=0 else IV
		mid(POINTS[j],p.x,p.y-1,14,c,TALL)
	for task in selected_areas().values():
		var p=radar_point(task.center)
		var accent=Color("96dcb5") if task.secured else GOLD
		draw_arc(p,task.radius*mini.size.x/(2.*Model.HALF.x),0,TAU,28,accent,2.,true)
		if task.post<0:draw_circle(p,3.2,accent)
	var corners=[Vector2(0,48),Vector2(w,48),Vector2(w,h-135),Vector2(0,h-135)]
	for i in 4:
		var a=radar_point(f.ground(corners[i])).clamp(mini.position,mini.end)
		var b=radar_point(f.ground(corners[(i+1)%4])).clamp(mini.position,mini.end)
		line(a,b,Color(IV,.93),1.6)
	box(mini,Color.TRANSPARENT,Color("c5c6a960"))
	tx("N",mini.position.x+7,mini.position.y+13,14,IV,TALL)

func battle_bar():
	var half=w/2.
	var sh=Rect2(0,0,w,63)
	box(sh,Color("0c1518f8"))
	hot(sh,"guard")
	line(Vector2(0,63),Vector2(w,63),LINE)
	square(15,11,"menu","menu","暂停与返回  [ Esc ]")
	tx(MODES[s.mode],74,23,17,IV,BOLD)
	var over_season=hot(Rect2(67,31,111,28),"season","切换冬夏景观   [ F6 ]")
	tx(("冬季" if f.season.winter else "夏季")+"    /    F6   ↔",74,45,14,IV if over_season else GOLD)
	btn(Rect2(187,11,91,40),"weather",f.skies.title()+"  F8",false,"切换光线与天气，不影响对局")
	btn(Rect2(284,11,88,40),"tour",("返回" if app.visit==2 and not f.scenic.is_empty() else "巡览")+"  F7",not f.scenic.is_empty(),"依次看圣弥村、苹果园、货运站，再按回到原处")
	var anchor=half-335
	for team in 2:
		var refx=anchor+team*454
		var color=SIDES[team]
		var barlength=212.
		var progress=minf(1.,s.score[team]/Model.LIMIT)
		box(Rect2(refx,46,barlength,4),Color(color,.24))
		box(Rect2(refx+((1.-progress)*barlength if team==0 else 0.),46,progress*barlength,4),color)
		if team==0:
			tx("美军",refx,26,17,color,BOLD)
			tx(str(s.troops[team])+" 人",refx+53,26,14,IV,BOLD)
			right(str(floori(s.score[team])),refx+barlength,24,30,color,TALL)
		else:
			right("德军",refx+barlength,26,17,color,BOLD)
			right(str(s.troops[team])+" 人",refx+barlength-53,26,14,IV,BOLD)
			tx(str(floori(s.score[team])),refx,24,30,color,TALL)
	for j in 3:
		var x=half+(j-1)*52
		var r=Rect2(x-18,8,36,32)
		var over=hot(r,"post"+str(j),Model.LOCATIONS[j]+("   ·   点击指定攻占目标" if app.targeting else "   ·   左键定位   /   右键攻占"))
		if app.targeting or app.chosen.any(func(u):return u.mission and u.mission.post==j):
			poly([0,-20,20,0,0,20,-20,0],GOLD,Vector2(x,24))
			poly([0,-18,18,0,0,18,-18,0],INK,Vector2(x,24))
		var c=SIDES[s.owner[j]] if s.owner[j]>=0 else (IV if over else MUTE)
		poly([0,-16,16,0,0,16,-16,0],c,Vector2(x,24))
		mid(POINTS[j],x,23,17,INK,TALL)
	mid("目标  600 分    /    "+app.clock_string(),half,51,13,IV)
	pixel_button(Rect2(w-381,11,98,40))
	btn(Rect2(w-277,11,69,40),"speed",["0.5×","1×","2×"][app.speed],false,"切换模拟速度  [ T ]")
	square(w-201,11,"pause","start" if app.paused else "pause","开始或暂停  [ 空格 ]",app.paused)
	square(w-154,11,"sound","sound" if app.sound else "silent","切换声音  [ V ]")
	square(w-107,11,"quality","quality","切换画质  ·  当前"+("轻量" if f.lite else "标准"))
	square(w-60,11,"help","help","查看玩法  [ F1 ]")


func commands():
	var x=292.
	var r=Rect2(x,h-156,w-658,139)
	box(r,DARK,LINE)
	hot(r,"guard")
	var main="未选择班组"
	var line2="左键选班组，右键指定攻占区域"
	var c=SIDES[s.side]
	var status=""
	var reach_info=""
	if not app.chosen.is_empty():
		var a=app.chosen[0]
		var live=0
		var injured=0
		var morale=0.
		var count_auto=0
		for u in app.chosen:
			live+=u.alive
			injured+=u.hurt
			morale+=u.morale
			if u.auto:count_auto+=1
		var num=app.chosen.size()
		main="第 %02d 班  ·  %s  ·  %d 人编制"%[a.id+1,Model.TYPES[a.kind],a.people.size()] if num==1 else "已选 %d 个班组"%num
		line2="在队 %d    /    负伤 %d    /    士气 %d"%( [live,injured,int(morale/num)] )
		if num==1:
			line2="在队 %d    /    待救护 %d    /    士气 %d"%[live,injured,int(morale)]
		line2+="    /    "+app.FORMATIONS[a.formation]
		if num==1:
			if a.kind!=2:
				reach_info="射程 %d 米"%Model.Contact.REACH[a.kind]
				if a.range_now>=0.:reach_info="最近目标 %.1f 米   /   "%a.range_now+reach_info
			else:
				reach_info="救护中  %d 人"%a.tasks.size() if not a.tasks.is_empty() else "救护支援"
		if num==1 and a.inspired>s.tick:line2+="    /    受到鼓舞"
		elif num==1 and a.sheltered>0:line2+="    /    掩护 %d 人"%a.sheltered
		status=("自动" if count_auto==num else ("手动" if count_auto==0 else "混合"))+"  ·  "+(a.state if num==1 else "右键指定目标")
		var assigned=app.chosen.filter(func(u):return u.mission!=null)
		if not assigned.is_empty():
			var task=assigned[0].mission
			if num==1:
				status=task.title+"  ·  "+("待出发" if s.editing else task.stage)
				reach_info="区域内 %d 人   /   控制 %d%%"%[task.present,floori(task.progress*100.)]
				if task.post>=0 and s.control[task.post]*(1 if s.side==0 else -1)<0:
					reach_info="区域内 %d 人   /   对方控制 %d%%"%[task.present,roundi(absf(s.control[task.post])*100.)]
			else:
				var same=assigned.all(func(u):return u.mission.center==task.center)
				status=(task.title if same else "多个区域")+"  ·  %d 班执行"%assigned.size()
				reach_info="%d 班已进入   /   %d 班守卫"%[assigned.filter(func(u):return u.mission.entered).size(),assigned.filter(func(u):return u.mission.secured).size()]
	if app.car!=null:
		var v=app.car
		main=NAMES[s.side]+"  ·  "+v.display()+"    %d km/h"%roundi(v.visible_speed(f.saved_alpha)*3.6)
		line2="载客  %d 人    /    累计送达  %d 人"%[v.unit.alive if v.loaded() else 0,s.fleet.carried[s.side]] if v.kind==0 else "停稳后自动救护附近伤员    /    已救护  %d 人"%s.fleet.treated[s.side]
		var current=v.state
		if v.drive.brake and v.speed>.23:current="制动中"
		elif v.drive.velocity<-.1:current="倒车中"
		elif v.drive.touched:current="道路受阻"
		elif absf(v.drive.yaw_rate)>.17 and v.speed<.14:current="原地转向"
		status=("自动" if v.auto else "手动")+"  ·  "+current
		if v.unit:status+="   /   第 %02d 班"%(v.unit.id+1)
		if v.kind>=2:
			line2="耐久  %d / %d    ·    %s    ·    占点权重  %d"%[ceili(v.hp),Armor.INTEGRITY[v.kind],Armor.ROLES[v.kind],Armor.WEIGHT[v.kind]]
			reach_info="射程 %d 米"%Model.Contact.DRIVE_REACH[v.kind]
			if v.range_now>=0. and v.contact:reach_info="目标 %.1f 米   /   "%v.range_now+reach_info
			if v.dual:
				line2="耐久 %d / %d    ·    主炮 %d 次    车载机枪 %d 次"%[ceili(v.hp),Armor.INTEGRITY[v.kind],v.dual.rounds,v.dual.pulses]
				reach_info=("交火 %.0f 米    "%v.range_now if v.range_now>0. else "")+"主炮 %d 米   /   机枪 %d 米"%[Armor.Tank.MAIN_SPAN,Armor.Tank.SECOND_SPAN]
			if v.escort:status="随行 %02d 班"%(v.escort.id+1)+("   ·   交战中" if v.contact else "")
		icon(["lorry","medcar","armor2","armor3","armor4","armor5"][v.kind],x+31,h-124,c,1.15)
	else:icon("select",x+31,h-126,c,1.14)
	tx(main,x+58,h-131,18,IV,BOLD)
	tx(line2,x+58,h-109,14,MUTE)
	right(status,r.end.x-17,h-131,15,GOLD,BOLD)
	if reach_info!="":right(reach_info,r.end.x-17,h-109,14,Color("98dcbe"),REG)
	var actions=["selectall","move","hold","dig","back","auto"]
	var labs=["全选","移动","驻守","战壕","撤回","托管"]
	var keys=["F","M","H","G","R","Z"]
	var desc=["选择当前阵营的全部班组","只移动到目的地，取消攻占任务。也可用 Shift 加右键","停止并留在原地","原地构筑临时战壕，工兵速度更快","前往己方营地附近","解除指定目标，交由电脑分配据点"]
	if s.editing:
		actions=["selectall","move","drop","fill0","fill1","fill2"]
		labs=["全选","摆放","移除","步兵班","工兵班","救护组"]
		keys=["F","M","Del"]
		desc=["全选当前阵营","左键点地图重新部署","从沙盒移除此班组"]
		for k in 3:
			keys.append("+"+str(Org.size_of(s.side,k)))
			desc.append("在营地添加 %d 人"%Org.size_of(s.side,k))
	if app.car:
		var v=app.car
		if s.editing:
			actions=["selectall","move","nearest"]
			labs=["全选班组","摆放车辆","定位车辆"]
			keys=["F","M","C"]
			desc=["选择全部班组","也可右键点击空地部署车辆","镜头移到车辆"]
			if v.kind>=2:
				actions.append("drop")
				labs.append("移除车辆")
				keys.append("Del")
				desc.append("从本局移除车辆，点击车辆栏可重新加入")
		else:
			actions=["selectall","move","hold","back","auto","track"]
			labs=["全选班组","移动","停车","回营","自动调度","跟随"]
			keys=["F","M","H","R","Z","X"]
			desc=["选择全部下车班组","右键点地图可直接移动或更换下车点","减速停车，停稳后乘员再下车","车辆返回营地","自动调度车辆","跟随车辆，再按一次退出"]
			if v.kind>=2:
				actions[0]="escort"
				labs[0]="取消随行" if v.escort or app.linking else "随行班组"
				keys[0]="Y"
				desc[0]="选中一个己方班组，车辆将自动随行"
				desc[1]="右键点击地图，车辆抵达后原地驻守"
				desc[2]="减速停车，退出随行"
			if not v.kind and v.unit:
				actions[0]="rider"
				labs[0]="下车" if v.loaded() else "接车班组"
				keys[0]=""
				desc[0]="停稳后下车" if v.loaded() else "选中等待上车的班组"
	elif not s.editing:
		actions.append_array(["lineup","stance","ride","track"])
		var posture="姿态"
		if not app.chosen.is_empty() and app.chosen[0].stance>0:posture=Model.Pose.STYLES[app.chosen[0].stance]
		labs.append_array(["队形",posture,"取消叫车" if app.calling or (app.chosen.size()==1 and app.chosen[0].waiting) else "叫车","近景"])
		keys.append_array(["N","Y","J","X"])
		desc.append_array(["轮换常规、纵队、疏开三种队形","切换低姿、卧姿、直立和自主姿态","选中一个班组，点击叫车后指定下车处","近距离跟随班内一名士兵，按 X 退出"])
	if not app.car:
		actions.insert(1,"objective")
		labs.insert(1,"攻占")
		keys.insert(1,"")
		desc.insert(1,"点击地图或 A、B、C。班组自行接近、交火、占领和守卫")
	var step=(r.size.x-25)/actions.size()
	for i in actions.size():
		var b=Rect2(x+12+i*step,h-89,step-5,60)
		var hp=hot(b,actions[i],desc[i])
		var active=actions[i]=="objective" and (app.targeting or app.chosen.any(func(u):return u.mission!=null)) or actions[i]=="stance" and not app.chosen.is_empty() and app.chosen[0].stance>0 or actions[i]=="escort" and (app.linking or app.car.escort!=null) or actions[i]=="move" and app.moving or actions[i]=="ride" and app.calling or actions[i]=="track" and f.track_unit!=null and not app.spotlight or actions[i]=="auto" and app.car and app.car.auto
		box(b,Color("3c4947") if hp else Color("273334"),GOLD if active else LINE)
		var center=b.get_center()
		var glyph=actions[i]
		if s.editing and not app.car and i>2:glyph=["exit","1","dig","med"][i-3]
		icon(glyph,center.x,center.y-10,PALE if hp or active else IV,.82)
		right(keys[i],b.end.x-7,b.position.y+11,13,Color("bec2a9"),TALL)
		mid(labs[i],center.x,center.y+13,14,IV,BOLD)

func mode_tools():
	var x=w-354.
	var r=Rect2(x,h-156,336,139)
	hot(r,"guard")
	box(r,DARK,LINE)
	icon("flag",x+23,h-133,SIDES[s.side],.78)
	tx(NAMES[s.side],x+45,h-133,16,SIDES[s.side],BOLD)
	if s.mode==Model.BASE:
		tx("物资   %d"%int(s.supplies[s.side]),x+111,h-133,15,GOLD,BOLD)
		right("空编   "+str(s.reserve(s.side)),r.end.x-14,h-133,14,IV,BOLD)
		for i in 3:
			var lab=Model.KINDS[i]+" "+str(Model.COST[i])
			for b in s.structures:
				if b.team==s.side and b.kind==i:
					lab=Model.KINDS[i]+(" %ds"%ceili(b.timer) if b.timer>0 else "  已建")
			btn(Rect2(x+12+i*105,h-111,100,36),"build"+str(i),lab,app.build_kind==i,["建造后可招募增援","持续增加物资收入","加速营地附近的伤员恢复"][i])
			btn(Rect2(x+12+i*105,h-69,100,37),"hire"+str(i),["步兵","工兵","救护"][i]+"  "+str(Model.TROOP_COST[s.side][i]),false,"派遣 %d 人，需已建营房"%Org.size_of(s.side,i))
		if not s.queues[s.side].is_empty():
			var q=s.queues[s.side]
			box(Rect2(x,h-193,336,32),DARK,LINE)
			mid("增援队列   %d 班   /   %s   ·   %ds"%[q.size(),Model.TYPES[q[0].kind],ceili(q[0].timer)],x+168,h-177,14,GOLD)
	elif s.mode==Model.FIELD:
		right("累计救护   %d 人"%s.rescued[s.side],r.end.x-15,h-133,14,IV)
		btn(Rect2(x+13,h-107,147,42),"boost","整备 "+(" %ds"%ceili(s.cooldown[s.side]) if s.cooldown[s.side]>0 else " [ B ]"),false,"恢复所选班组的士气，12 秒内加速救护")
		btn(Rect2(x+169,h-107,154,42),"nearest","定位所选目标",false,"镜头移到选中部队  [ C ]")
		mid("右键攻占据点   ·   占领后自动守卫",x+168,h-44,14,MUTE,REG)
	else:
		right("自由部署" if s.editing else "实时沙盒",r.end.x-14,h-132,15,GOLD)
		btn(Rect2(x+13,h-107,149,43),"switch","换边  [ Tab ]",false,"切换当前可操作的一方")
		btn(Rect2(x+170,h-107,153,43),"runlab" if s.editing else "watch","开始推演" if s.editing else "双方托管",false,"双方自动争夺据点，可随时下令接管",s.editing)
		mid("本方可用名额   ·   "+str(s.reserve(s.side)) if s.editing else "左键选班组   ·   右键接管",x+168,h-44,14,MUTE,REG)

func battle():
	if app.clean:
		return
	labels()
	battle_bar()
	radar()
	fleet_controls()
	commands()
	mode_tools()
	var i=0
	for msg in s.dispatch:
		var t=msg[0]
		var length=BOLD.get_string_size(t,0,-1,14).x+30
		box(Rect2(18,80+i*35,length,30),Color("0c1519cf"))
		tx(t,32,94+i*35,14,IV,BOLD)
		i+=1
	if app.paused and not s.editing:
		var key="runlab" if s.editing else "pause"
		var lab="部署完毕  ·  开始推演" if s.editing else ("开始行动    SPACE" if s.tick==0 else "继续行动    SPACE")
		var center=w*.5 if not (app.individual and f.lens) else 157.
		var rr=Rect2(center-119,82 if center>162. else 122.,238,44)
		var hp=hot(rr,key,"暂停时可以自由下达命令")
		box(rr,PALE if hp else GOLD)
		icon("start",rr.position.x+29,rr.position.y+22,INK,.77)
		mid(lab,center+7,rr.position.y+21,16,INK)
		if s.tick==0 and not app.individual:
			var msg="切换阵营，自由摆放班组，开始后双方自主行动" if s.editing else "右键指定目标   ·   空格开始   ·   F3 跟拍"
			box(Rect2(w*.5-211,133,422,32),DARK)
			mid(msg,w*.5,149,15,IV,REG)
	if app.notice_time>0. and (not app.calling or not app.notice.begins_with("点击下车位置")):
		var length=BOLD.get_string_size(app.notice,0,-1,16).x+40
		var y=h-246 if app.calling or app.linking else h-198
		box(Rect2((w-length)*.5,y-20,length,41),DARK,Color(GOLD,.73))
		mid(app.notice,w*.5,y,16,GOLD)

func roster_panel():
	var u=app.roster_unit()
	if u:
		roll_call(u)
		return
	var x=w*.5-479.
	var y=h*.5-332.
	var cap=app.count/2-(20 if app.mode==Model.BASE else 0)
	box(Rect2(x,y,958,664),Color("101b1dfc"),Color("677471"))
	box(Rect2(x,y,6,74),GOLD)
	tx("步兵班编制",x+33,y+39,27,IV,BOLD)
	tx("1944    /    西线    ·    开局编制对照",x+209,y+41,15,MUTE)
	btn(Rect2(x+795,y+20,134,39),"close","返回   Esc")
	line(Vector2(x+29,y+75),Vector2(x+929,y+75),LINE)
	for team in 2:
		var col=x+29+457*team
		var strength=Org.size_of(team,Org.INF)
		var count=0
		var engineers=0
		for entry in Org.layout(team,cap):
			if entry.x==0:count+=1
			if entry.x==1:engineers+=entry.y
		var tone=SIDES[team]
		box(Rect2(col,y+94,443,55),Color(tone,.094))
		box(Rect2(col,y+94,4,55),tone)
		tx(NAMES[team]+"步兵班",col+16,y+121,21,tone,BOLD)
		right("%d 人"%strength,col+426,y+121,20,IV,BOLD)
		tx("编号",col+15,y+170,14,MUTE)
		tx("职务",col+88,y+170,14,MUTE)
		tx("游戏装备",col+206,y+170,14,MUTE)
		for j in strength:
			var center=y+203+j*29.5
			var kit=Org.outfit(team,0,j)
			if j%2==0:box(Rect2(col,center-14.5,443,29),Color("e1ebdd09"))
			tx("%02d"%(j+1),col+21,center,17,tone,TALL)
			tx(Org.role_of(team,0,j),col+88,center,16,IV)
			tx(Org.KIT[kit],col+206,center,16,GOLD if kit>=Org.AUTO else IV)
			draw_texture_rect(illustrations[kit],Rect2(col+347,center-10,81,24),false,tone)
		if team==1:
			line(Vector2(col,y+468),Vector2(col+443,y+468),LINE)
			tx("班外支援",col+16,y+494,15,GOLD,BOLD)
			tx("每方 3 个双人救护组，另有 1 辆救护车。",col+16,y+521,15,MUTE)
		line(Vector2(col,y+556),Vector2(col+443,y+556),LINE)
		tx("%d 个步兵班  ·  工兵 %d 人  ·  救护 %d 人"%[count,engineers,Org.MEDICS],col+8,y+580,15,IV,BOLD)
		right("共 %d 人"%cap,col+434,y+580,15,tone,BOLD)
	box(Rect2(x+29,y+608,900,37),Color("213132"))
	mid("参考 1944 年常见班组人数。装备与支援按游戏编排。选中单个班组后按 0，可查看成员和伤情。",x+479,y+626,15,MUTE,REG)

func roll_call(u):
	var x=w*.5-455.
	var amt=u.people.size()
	var height=246.+41.*amt
	var y=h*.5-height*.5
	var side=SIDES[u.team]
	var boarding=s.fleet.boarded_count(u)
	box(Rect2(x,y,910,height),Color("111c1efc"),Color("62716c"))
	box(Rect2(x,y,6,78),side)
	tx("%s    /    第 %02d 班"%( [NAMES[u.team],u.id+1] ),x+30,y+39,23,side,BOLD)
	tx(Model.TYPES[u.kind]+"    ·    成员名册",x+248,y+39,20,IV,BOLD)
	if app.street:btn(Rect2(x+580,y+20,152,40),"street_switch","换班   Tab")
	elif u.kind==Org.INF and u.team==Org.US and s.tick==0:
		var extra=u.people[8].kit==Org.US_SUPPORT
		btn(Rect2(x+560,y+20,172,40),"extra_support","恢复步枪手" if extra else "增配机枪手",extra,"开局前可调整第 09 号队员的职务。班组总人数不变。")
	btn(Rect2(x+747,y+20,133,40),"close","返回   Esc")
	line(Vector2(x+27,y+77),Vector2(x+882,y+77),LINE)
	tx("编制 %d 人       在队 %d 人       待救护 %d 人       离队 %d 人"%[amt,u.alive,u.hurt,amt-u.total()],x+33,y+106,17,IV,BOLD)
	right("士气  %d"%roundi(u.morale),x+873,y+106,16,GOLD,BOLD)
	var columns=[47,128,241,470,647,786]
	for j in 6:tx(["编号","职务","装备","健康","状态","镜头"][j],x+columns[j],y+150,15,MUTE)
	for i in amt:
		var member=u.people[i]
		var row=y+182+i*41
		var bounds=Rect2(x+28,row-19.5,854,39)
		var ok=not member.lost and member.wounded<=0. and i>=boarding
		var hover=ok and hot(bounds,"watch_member"+str(i))
		var current=f.actor==member
		var color=IV if ok else MUTE
		var status="已上车" if i<boarding else Org.condition(member)
		var health=0. if member.lost else clampf(member.hp,.0,1.)
		var tone=Color("82d0b1") if health>=.88 else (GOLD if health>=.48 else Color("ea9174"))
		if member.lost:tone=Color("858b86")
		box(bounds,Color("3a493e") if hover else (Color(side,.12) if current else (Color("192728") if i%2==0 else Color("152123"))))
		tx("%02d"%(i+1),x+columns[0]+5,row,18,side,TALL)
		tx(member.duty,x+columns[1],row,16,color)
		tx(Org.KIT[member.kit],x+columns[2],row,16,color)
		if member.kit<Org.BAG:draw_texture_rect(illustrations[member.kit],Rect2(x+379,row-11,74,22),false,side if ok else MUTE)
		box(Rect2(x+columns[3],row-3,93,6),Color("435050"))
		if health>0.:box(Rect2(x+columns[3],row-3,93*health,6),tone)
		right(str(roundi(100.*health)),x+604,row,16,tone,TALL)
		tx(status,x+columns[4],row,15,tone)
		tx(("跟拍中" if current else "看近景") if ok else "—",x+columns[5],row,15,GOLD if ok else MUTE,BOLD)
	var low=y+height-35
	line(Vector2(x+28,low-26),Vector2(x+882,low-26),LINE)
	mid("选择在队成员跟拍    ·    Tab 查看另一班    ·    0 开关名册" if app.street else "点选在队成员跟拍    ·    [  ] 切换队员    ·    X 退出近景    ·    0 返回名册",x+455,low,15,MUTE,REG)

func dialog():
	var x=w*.5
	var y=h*.5
	box(Rect2(0,0,w,h),Color("030b0ed1"))
	hot(Rect2(0,0,w,h),"guard")
	if app.pop=="roster":
		roster_panel()
		return
	if s.winner>=0:
		box(Rect2(x-313,y-230,626,460),DARK,LINE)
		mid("AFTER   ACTION   REPORT",x,y-185,21,GOLD,TALL)
		var lab="平局" if s.winner==2 else (NAMES[s.winner]+"获胜" if s.mode==2 else ("作战胜利" if s.winner==s.side else "作战失利"))
		mid(lab,x,y-127,46,IV,BOLD)
		mid("圣弥村    /    "+MODES[s.mode]+"    /    "+app.clock_string(),x,y-73,15,MUTE)
		var labels0=["阵营","积分","在队","救护","损失","送达","车载救护"]
		for i in 7:mid(labels0[i],x-252+i*84,y-18,15,MUTE)
		for t in 2:
			var vals=[NAMES[t],int(s.score[t]),s.troops[t],s.rescued[t],s.fallen[t],s.fleet.carried[t],s.fleet.treated[t]]
			for i in 7:mid(vals[i],x-252+i*84,y+26+t*45,21,SIDES[t])
		mid("装甲损失    美军  %d 辆    /    德军  %d 辆"%s.fleet.armor.losses,x,y+96,15,MUTE,REG)
		mid("担架送达    美军  %d 人    /    德军  %d 人"%s.relief.deliveries,x,y+119,15,MUTE,REG)
		btn(Rect2(x-262,y+138,248,53),"home","返回主菜单")
		btn(Rect2(x+14,y+138,248,53),"again","再来一局",false,"",true)
	elif app.pop=="help":
		var ox=x-369
		var oy=y-298
		box(Rect2(ox,oy,738,596),DARK,Color("697571"))
		tx("战地手册",ox+39,oy+52,30,IV,BOLD)
		right("FIELD   MANUAL     /     0%d"%(app.help_page+1),ox+695,oy+52,18,GOLD,TALL)
		line(Vector2(ox+40,oy+94),Vector2(ox+698,oy+94))
		var guide=[
			["胜利条件","每个据点每秒积 1 分。先得 600 分或对方无作战单位时获胜。"],
			["小队指挥","左键选班，右键攻占。M 只移动，H 驻守，Z 交回托管。"],
			["操作镜头","WASD 或按住中键平移，滚轮缩放，Q / E 旋转，C 定位选区。"],
			["战场节奏","空格暂停，T 调速，F6 换季，F7 巡览，F8 天气，F9 隐藏界面。"],
			["观察交火","F2 显示射程。F3 自动跟随接敌的步兵，滚轮可拉近镜头。"],
			["编组召回","Ctrl + 1 至 9 保存编组，按对应数字重新选择。"],
			["基地经营","在营地附近建设营房后可招募。仓库增收，救护站加快恢复。"],
			["战术指挥","按 0 查看所选班组名册，点队员跟拍。B 整备所选小队。"],
			["战争沙盒","Tab 换边。右键部署，点「攻占」可在开局前预设任务。"]]
		if app.help_page==1:
			guide=[
				["机动支援","每方一辆运输车和一辆救护车。这两辆支援车不参与占点。"],
				["自动调度","默认自动接送班组、照顾伤员。左下方可查看两车的状态。"],
				["派车接送","选择一个无伤员的班组，按 J 后点击下车位置或小地图。"],
				["取消接送","上车前再按 J 可取消。上车后点运输车，可换目的地或下车。"],
				["车辆指挥","K 选运输车，L 选救护车。右键移动，H 停车，R 回营。"],
				["恢复自动","Z 交回电脑调度。运输车完成接送后自动恢复调度。"],
				["就地救护","救护车停车后照顾绿圈内的伤员。绿色标记表示救护完成。"],
				["镜头跟随","选中车辆或班组按 X 跟随。再按 X 或手动平移可退出。"],
				["沙盒部署","开始前可选中车辆，右键重新摆放。空格开始后可叫车。"]]
		if app.help_page==2:
			guide=[
				["装甲车辆","每方四种战斗车，各一辆。与班组共同占点，独立计算耐久。"],
				["选择车辆","U 装甲车，I 指挥车，O 谢尔曼或四号坦克，P 重型坦克。"],
				["自动交战","进入争夺区后车辆自行交战。右键移动，H 停车，Z 自动。"],
				["随行班组","选车后按 Y，点击一个己方班组标记。再次按 Y 结束随行。"],
				["车辆特点","装甲车占点快，指挥车鼓舞士气，中型均衡，重型耐久高。"],
				["步兵队形","选中一个或多个班组，按 N 在常规、纵队和疏开间切换。"],
				["补充车辆","基地模式建好仓库后，点击已退场车辆，消耗物资补充。"],
				["沙盒编制","部署时选中战斗车按 Del 移除。点击左侧车辆栏重新加入。"],
				["近景观察","X 跟随所选车辆或班组，F9 隐藏界面。按空格暂停行动。"]]
		if app.help_page==3:
			guide=[
				["逐人判定","每名士兵单独测距。目标离开射程或被建筑遮挡时停止。"],
				["距离规则","步兵班 96 米，工兵班 68 米。数值按这张游戏地图设定。"],
				["战斗车辆","选车即可查看射程。非战斗车辆和救护组不主动交火。"],
				["观察范围","选一个班组或一辆战斗车按 F2。绿区是标记位置的可见范围。"],
				["测量距离","移动鼠标查看距离。红色表示建筑遮挡，金色表示超出射程。"],
				["近景特写","按 F3 跟随正在交火的班组。再次按下退出，F9 隐藏界面。"],
				["动作切换","近处有弹道或落点时，队员会缩头、卧倒或寻找掩体。"],
				["任务动作","按 G 可观察构筑。救护人员靠近伤员，跪下照护并协助恢复。"],
				["细看动作","主菜单按 X 进入动作演练。按 T 慢放，按句点逐帧查看。"]]
		if app.help_page==4:
			guide=[
				["个人反应","士兵拥有各自的体力和反应时间。遇险时，有人会先俯身暂避。"],
				["就近掩护","班员会分开寻找树木、树篱、矮墙或建筑旁的空位。"],
				["重新集合","情况缓和后士兵归队。多人掉队时，自主班组会减速等候。"],
				["优先命令","右键指定据点或区域。班组自行交火、寻找掩体、占领并守卫。"],
				["同伴互助","救护组优先接手附近伤员。没有人接手时，同班队友会帮忙。"],
				["双人转运","两人到齐且路面畅通时，抬起担架。附近的队友会侧身让路。"],
				["就地照护","距离很近或转运受阻时可改为就地照护。恢复后伤员自己归队。"],
				["救护跟拍","按 F4 跟随己方救护，优先看担架转运。再按一次退出。"],
				["观察班组","F3 可看班员反应人数。按 T 调整速度，按 F9 隐藏界面。"]]
		if app.help_page==5:
			guide=[
				["单兵近景","按 X 跟随一人，按回车轮看面部、脚步和全身。再按 X 退出。"],
				["切换人物","点右上角的换一人，或用左右方括号键切换同班队友。"],
				["调整视角","按 Q、E 旋转，滚轮缩放。按 F9 隐藏界面，T 选择半速。"],
				["选择姿态","选中班组后按 Y，依次切换低姿、卧姿、直立、自主。"],
				["低姿移动","移动中屈膝俯身，停下后单膝跪地。速度比直立行走慢。"],
				["卧倒起身","卧姿时士兵贴地匍匐，停下后伏地。切换直立时会重新起身。"],
				["班组互动","按 H 驻守，留意队员的手势和附近同伴的点头回应。"],
				["任务优先","救护、乘车、构筑或撤回时，动作以当前任务为准。"],
				["车辆操作","选中车辆时按 X 跟车。选中战斗车时 Y 依旧用于随行班组。"]]
		for i in guide.size():
			tx(guide[i][0],ox+40,oy+127+43*i,16,GOLD,BOLD)
			tx(guide[i][1],ox+157,oy+127+43*i,16,IV)
		btn(Rect2(ox+42,oy+518,318,49),"helpnext",["运输与救护  →","装甲与队形  →","射程与动作  →","班组与救护  →","人物与姿态  →","返回基本操作"][app.help_page])
		btn(Rect2(ox+374,oy+518,322,49),"close","知道了",false,"",true)
	else:
		box(Rect2(x-220,y-202,440,404),DARK,LINE)
		mid("行动暂停",x,y-144,31,IV,BOLD)
		for i in 4:
			btn(Rect2(x-161,y-84+i*63,322,52),["close","help","again","home"][i],["继续游戏","战地手册","重新开始","返回主菜单"][i],false,"",i==0)


func route_line(origin,path,dest,col):
	var arr=PackedVector2Array([f.project(origin,.23)])
	for pt in path:arr.append(f.project(pt,.23))
	if arr.size()>1:
		draw_polyline(arr,Color(INK,.64),4.6,true)
		draw_polyline(arr,col,1.9,true)
	var end=f.project(dest,.23)
	draw_circle(end,6.,INK)
	draw_circle(end,4.,col)

func vehicles(used):
	for v in s.fleet.cars:
		if not v.active:continue
		var col=SIDES[v.team]
		var sel=app.car==v
		var rider=v.unit and app.chosen.has(v.unit)
		var center=f.project(v.body,1.8)
		if sel or rider:
			ring(v.body,4.35,Color(PALE,.83),1.8)
			if v.kind==1:ring(v.body,13.,Color("86dbb577"),1.8)
			if v.kind==3:ring(v.body,19.,Color("86dbb577"),1.6)
			if v.escort:
				draw_dashed_line(f.project(v.body,.3),f.project(v.escort.pos,.3),Color(CYAN,.88),2.,6.)
				ring(v.escort.pos,4.2,Color(CYAN,.84))
			if app.linking and sel:draw_dashed_line(center,mouse,GOLD,1.6,6.)
			if not v.path.is_empty():route_line(v.body,v.path,v.dest,PALE)
			if v.unit and not v.loaded():
				var a=f.project(v.unit.pos,.3)
				var b=f.project(v.drop,.3)
				draw_dashed_line(a,b,Color(GOLD,.96),1.9,8.)
				icon("pin",b.x,b.y,PALE)
		if center.x<-20 or center.x>w+20 or center.y<48 or center.y>h-46:continue
		var pt=f.project(v.body,3.8)-Vector2(0,15)
		var show_label=(sel or (v.team==s.side and f.zoom<105. and not v.unit and (not v.contact or f.zoom<38.))) and f.zoom<136.
		var width=(96 if v.kind>=4 else 80) if show_label else (44 if v.loaded() else 30)
		var idx=0
		while idx<6:
			var clash=false
			for c in used:
				if absf(c.x-pt.x)<(width+c.z)*.5+3 and absf(c.y-pt.y)<24:
					clash=true
					break
			if not clash:break
			pt.y-=25
			idx+=1
		used.append(Vector3(pt.x,pt.y,width))
		var rect=Rect2(pt.x-width*.5,pt.y-12,width,23)
		var hover=rect.has_point(mouse)
		vehicle_badges.append([rect.grow(2.),v])
		if hover:
			tip=NAMES[v.team]+"   "+v.display()+"   ·   "+v.state+("   /   第 %02d 班"%(v.unit.id+1) if v.unit else "")
			if v.kind>=2:tip+="  ·  耐久 %d / %d"%[ceili(v.hp),Armor.INTEGRITY[v.kind]]
			tiprect=rect
		line(pt+Vector2(0,11),center,Color(col,.73),1.35)
		box(rect,Color("3c3628") if sel else INK,PALE if sel or hover else col,2 if sel else 1)
		icon(["lorry","medcar","armor2","armor3","armor4","armor5"][v.kind],rect.position.x+15,pt.y-1,GOLD if sel else col,.88)
		if v.kind>=2:
			var frac=v.hp/Armor.INTEGRITY[v.kind]
			box(Rect2(rect.position.x,rect.end.y-1,width*frac,2.4),hp_color(frac))
		if show_label:mid(Armor.title(v.team,v.kind,true),pt.x+12,pt.y-1,13,IV)
		elif v.loaded():mid(str(v.unit.alive),pt.x+12,pt.y-1,14,IV,TALL)
	if app.calling and app.chosen.size()==1:
		var to=radar_world(mouse) if mini.has_point(mouse) else f.ground(mouse)
		var here=app.chosen[0].pos
		draw_dashed_line(f.project(here,.5),f.project(to,.5),GOLD,2.,10.)
		ring(to,3.9,Color(GOLD,.86))
		icon("pin",mouse.x,mouse.y,GOLD,1.1)

func fleet_controls():
	var x=18.
	for k in 6:
		var v=s.fleet.car(s.side,k)
		var sel=app.car==v
		var rect=Rect2(x+(k%2)*133,h-284-int(k/2)*58,129,54)
		var key=["lorry","medcar","armor2","armor3","armor4","armor5"][k]
		var desc=v.display()+"  ·  "+Armor.ROLES[k]+"  ·  选中并定位"
		if not v.active:
			if s.editing:desc="点击重新加入"+v.display()
			elif v.eta>0:desc="增援在路上"
			elif s.mode==Model.BASE:desc="建好仓库后点击，花费 %d 物资补充 %s"%[Armor.SUPPLY[k],v.display()]
			else:desc="该车已退出本局"
		if v.active and k>=2:desc+="  ·  耐久 %d / %d"%[ceili(v.hp),Armor.INTEGRITY[k]]
		var over=hot(rect,key,desc)
		box(rect,Color("43402c") if sel else (Color("2e4141") if over else DARK),GOLD if sel else LINE)
		var p=rect.position
		var col=PALE if sel else (SIDES[v.team] if v.active else MUTE)
		icon(key,p.x+20,p.y+17,col,.88)
		tx(Armor.title(v.team,k,true),p.x+38,p.y+16,15,IV if v.active else MUTE,BOLD)
		right(["K","L","U","I","O","P"][k],rect.end.x-10,p.y+16,16,MUTE,TALL)
		var sub="部署" if s.editing else ("自动" if v.auto else "手动")
		var info=sub+" · "+v.state
		if s.editing and k>1:info="部署 · "+Armor.ROLES[k]
		if v.escort:info="随行  ·  第 %02d 班"%(v.escort.id+1)
		if not v.active:
			info="已退出"
			if s.editing:info="＋ 重新加入"
			elif v.eta>0:info="增援  ·  %d 秒"%ceili(v.eta)
			elif s.mode==Model.BASE:info="补充  ·  %d 物资"%Armor.SUPPLY[k]
		tx(info,p.x+11,p.y+36,13,GOLD if v.unit or sel or not v.active else MUTE)
		if v.active and k>=2:
			var frac=v.hp/Armor.INTEGRITY[k]
			box(Rect2(p.x+8,p.y+48,113,2.4),LINE)
			box(Rect2(p.x+8,p.y+48,113.*frac,2.4),hp_color(frac))
	observe_buttons()
	if app.calling:
		btn(Rect2(w*.5-157,h-202,314,35),"ride","选择下车位置   /   取消叫车 [ J ]",true)
	if app.linking:
		btn(Rect2(w*.5-187,h-202,374,35),"escort","点击己方班组标记随行   /   取消 [ Y ]",true)

func hp_color(x):
	return Color("8ed4ab") if x>.55 else (GOLD if x>.25 else SIDES[1])


func rating(x,y,label,value,color):
	tx(label,x,y,14,MUTE)
	box(Rect2(x+52,y-2,80,5),Color("53615e"))
	box(Rect2(x+52,y-2,.8*value,5),color)
	for j in 4:box(Rect2(x+68+j*16,y-2,2,5),Color("152125"))

func shelter_readout(d,x,y,shade):
	box(Rect2(x,y,249,36),shade,LINE)
	var counts=[0,0]
	for u in d.squads:
		for m in u.people:
			if d.available(m) and m.settled:counts[u.team]+=1
	if d.wide:
		for i in 2:
			var start=x+123*i
			tx(NAMES[i]+"隐蔽",start+11,y+18,14,SIDES[i],BOLD)
			mid("%d / %d"%[counts[i],s.troops[i]],start+91,y+18,14,IV,BOLD)
		line(Vector2(x+123,y+8),Vector2(x+123,y+28),LINE)
		return
	var a=d.actor()
	var title="移动中" if a.stride>.18 else "观察中"
	var human=Model.Reactions.label(a,s.tick)
	if human!="":title=human
	elif a.job!=0 or a.helping:title="救助中"
	elif a.seat>=0:
		var cover_name=s.behavior.source[a.seat].trim_suffix("旁").trim_suffix("边")
		title=(cover_name+"旁" if a.settled else "移向"+cover_name)
	elif a.motion.y>.65:title="卧倒"
	elif a.motion.x>.48:title="压低身体"
	tx(NAMES[d.side]+"隐蔽",x+13,y+18,14,SIDES[d.side],BOLD)
	mid("%02d / %02d"%[counts[d.side],s.troops[d.side]],x+108,y+18,15,IV,BOLD)
	line(Vector2(x+150,y+8),Vector2(x+150,y+28),LINE)
	mid(title,x+199,y+18,14,PALE if a.seat<0 or a.settled else GOLD,BOLD)

func street_status(d,x,y,shade):
	shelter_readout(d,x,y+41,shade)
	var gap=d.separation()
	box(Rect2(x,y,249,36),shade,LINE)
	tx("最近间距",x+13,y+18,14,MUTE,BOLD)
	tx(("%.1f 米"%gap) if is_finite(gap) else "—",x+82,y+18,15,IV,BOLD)
	line(Vector2(x+150,y+8),Vector2(x+150,y+28),LINE)
	if d.wide:
		mid("保持间距" if d.held and s.tick-d.marked_at<18 else "全景",x+199,y+18,14,GOLD,BOLD)
	else:
		var a=d.actor()
		var total=Model.Contact.TRAIN[a.kit]
		if not d.available(a) and s.tick-a.hit_tick>=10:
			mid("阵亡" if a.lost else "负伤",x+199,y+18,14,GOLD,BOLD)
		elif s.tick-a.hit_tick<10:
			mid("倒地" if a.hp<=0 else "受击 · "+Org.condition(a),x+199,y+18,14,GOLD,BOLD)
		elif total>1:
			var playing=a.lift>.6 and s.tick-a.fired<5
			mid("连发  %02d / %02d"%[a.series_step if playing else 0,total],x+199,y+16,13,GOLD if playing else MUTE,BOLD)
			var unit=82./total
			for j in total:
				var active=playing and j<a.series_step
				box(Rect2(x+158+j*unit,y+27,unit-1.,3),GOLD if active else Color("485656"))
		elif a.kit==Org.LONG and a.lift>.7 and s.tick-a.fired>=2 and s.tick-a.fired<=12 and a.hit_tick<a.fired:
			mid("拉栓",x+199,y+18,15,GOLD,BOLD)
		elif a.lift>.03 and (a.mark!=-1 or a.watching!=-1):
			var status="抬手瞄准" if a.lift<.91 else ("开火" if s.tick-a.fired<3 else "持续瞄准")
			mid(status,x+199,y+18,14,GOLD if s.tick-a.fired<3 else IV,BOLD)
		else:mid(Org.condition(a),x+199,y+18,14,IV,BOLD)

func street_scene():
	var d=app.street
	if app.cast_wait:
		var b=w*.5-310.
		var y0=h-150.
		box(Rect2(b,y0,620,104),DARK,LINE)
		box(Rect2(b,y0,4,104),GOLD)
		var a=d.actor()
		tx("钟楼街口    /    %s  %02d    ·    %s"%[NAMES[d.side],d.slot+1,a.duty],b+25,y0+28,16,GOLD,BOLD)
		tx("行进交火" if d.crossing else Org.KIT[a.kit],b+25,y0+67,29,IV,BOLD)
		var right_text="点击画面开始跟拍" if app.sound else "点击画面静音跟拍"
		box(Rect2(b+344,y0+17,255,42),GOLD)
		mid(right_text,b+471,y0+38,18,INK,BOLD)
		mid("T 慢放    ·    B 看全景" if d.crossing else "7 / 8 切换队员    ·    V 静音" if app.sound else "按 V 开启声音并跟拍",b+471,y0+80,15,IV,REG)
		hot(Rect2(0,0,w,h),"cast_begin")
		return
	if app.clean:return
	if d.victor>=0:
		street_result(d)
		return
	var edge=32.
	var center=w*.5
	var y=26.
	var tone=SIDES[d.side]
	var shade=Color("0d191bf5")
	box(Rect2(edge,y,249,53),shade,LINE)
	box(Rect2(edge,y,4,53),GOLD)
	tx("行进交火" if d.crossing else "钟楼街口",edge+19,y+26,21,IV,BOLD)
	line(Vector2(edge+119,y+11),Vector2(edge+119,y+42),LINE)
	mid(d.caption(s),edge+182,y+26,15,GOLD,BOLD)
	street_status(d,edge,y+58,shade)
	if not d.wide and d.incident>=0 and d.partner and d.partner_no>=0:
		var neighbor=d.partner
		var label0=Model.Reactions.label(neighbor,s.tick)
		if label0=="":label0=Model.Pose.label(d.squads[d.side],neighbor)
		box(Rect2(edge,y+140,249,36),shade,LINE)
		tx("同伴   %02d"%(d.partner_no+1),edge+13,y+158,14,SIDES[d.side],BOLD)
		right(label0,edge+235,y+158,14,IV,BOLD)
	box(Rect2(center-202,y,404,53),shade,LINE)
	for i in 2:
		var x=center-202+260*i
		var strength=Org.size_of(i,0)
		var bar=128.*s.troops[i]/strength
		box(Rect2(x+8+(128.-bar)*i,y+48,bar,3),SIDES[i])
		mid(NAMES[i],x+32+78*i,y+24,16,SIDES[i],BOLD)
		mid("%02d / %02d"%[s.troops[i],strength],x+93-42*i,y+24,22,IV,TALL)
		line(Vector2(x+143-i*142,y+9),Vector2(x+143-i*142,y+41),LINE)
	var left=ceili((d.LENGTH-s.tick)*.1)
	mid("暂停" if app.paused else "%02d : %02d"%[left/60,left%60],center,y+25,20 if app.paused else 24,GOLD if app.paused else IV,BOLD if app.paused else TALL)
	if not app.paused:
		box(Rect2(center-202,y+58,404,36),shade,LINE)
		line(Vector2(center,y+66),Vector2(center,y+86),LINE)
		for j in 2:
			var leftx=center-201+j*202
			var entry=d.news[j]
			var live=entry!=null and s.tick-entry[0]<27
			var injured=Org.fitness(d.squads[j])+s.injuries[j]
			var who=("%02d  "%(entry[1]+1))+entry[3] if live else ("伤 %d   亡 %d"%[injured,s.fallen[j]])
			box(Rect2(leftx+1,y+59,199,34),Color(SIDES[j],.13 if live else .026))
			tx(NAMES[j],leftx+12,y+76,14,SIDES[j],BOLD)
			mid(who,leftx+93,y+76,14,PALE if live else IV,BOLD)
			right("倒地 %d"%d.notices[j],leftx+190,y+76,14,IV if d.notices[j]>0 else MUTE,REG)
	var second_row=y+(99 if app.audio_gesture and app.sound else 58)
	pixel_button(Rect2(w-edge-332,second_row,169,37))
	if app.paused:
		btn(Rect2(w-edge-156,second_row+44,156,37),"street_step","前进一帧    .",false,"前进三十分之一秒，保留暂停")
	btn(Rect2(w-edge-156,second_row,156,37),"street_companions","同伴跟拍   F4",d.companion_view,"从倒地跟到救助结果。暂无伤员时等待，按 F4 恢复自动运镜")
	btn(Rect2(w-edge-332,y+6,91,40),"street_list","名册   0",false,"查看步兵班成员，按 Tab 切换班组")
	square(w-edge-234,y+6,"sound","sound" if app.sound else "silent","声音开关  [ V ]")
	btn(Rect2(w-edge-185,y+6,84,40),"street_hide","隐藏  F9",false,"隐藏界面，按 F9 或 Esc 恢复")
	btn(Rect2(w-edge-94,y+6,94,40),"street_exit","返回  Esc")
	if app.audio_gesture and app.sound:
		box(Rect2(w-edge-245,y+58,245,36),shade,LINE)
		mid("轻点画面收听    ·    V 切换声音",w-edge-123,y+76,14,PALE,BOLD)
	if d.wide:
		for side in 2:
			for m in d.squads[side].people:
				if s.tick-m.hit_tick<13:
					var tag=f.project(m.visible_at(f.saved_alpha),2.72)
					box(Rect2(tag.x-23,tag.y-21,46,22),shade)
					mid("倒地" if m.hp<=0 else "受击",tag.x,tag.y-10,14,GOLD,BOLD)
				if not d.available(m):continue
				var p=f.project(m.visible_at(f.saved_alpha),2.18-1.42*m.motion.y-.43*m.motion.x)
				poly([-5,-1,0,4,5,-1,5,2,0,7,-5,2],Color("0d10149b"),p+Vector2(1,1))
				poly([-5,-1,0,4,5,-1,5,2,0,7,-5,2],SIDES[side],p)
				if m.settled:
					box(Rect2(p.x-6,p.y-6,13,4),shade)
					box(Rect2(p.x-5,p.y-5,11,2),SIDES[side])
		if s.tick-d.marked_at<18:
			ring(d.point,.41+.032*(s.tick-d.marked_at),GOLD,2.4)
	draw_texture_rect(low_fade,Rect2(0,h-179,w,179),false)
	var span=minf(1280.,w-64.)
	var xl=center-span*.5
	var top=h-157.
	box(Rect2(xl,top,span,136),shade,LINE)
	var cy=top+31.
	if d.wide:
		tx("全景指挥",xl+19,cy,20,SIDES[d.opening],BOLD)
		tx("左键点选跟拍    ·    右键移动"+NAMES[d.opening]+"班    ·    靠近街心会自动停步",xl+130,cy,15,IV)
	else:
		var a=d.actor()
		var kit=a.kit
		tx("%s   %02d"%[NAMES[d.side],d.slot+1],xl+18,cy,17,tone,BOLD)
		if kit in [Org.COMPACT,Org.SUPPORT]:
			tx(a.duty,xl+97,cy,15,IV,BOLD)
			tx("MP 40" if kit==Org.COMPACT else "MG 42",xl+150,cy,16,GOLD,TALL)
		else:tx(a.duty,xl+103,cy,16,IV,BOLD)
		line(Vector2(xl+205,cy-11),Vector2(xl+205,cy+11),LINE)
		rating(xl+224,cy,"射速",Model.Contact.TEMPO[kit],GOLD)
		rating(xl+378,cy,"精准度",Model.Contact.PRECISION[kit],GOLD)
		tx("开火  %d     命中  %d"%[a.exchanges,a.successes],xl+543,cy,15,IV)
		hot(Rect2(xl+211,cy-18,482,36),"guard","两条刻度表示游戏内相对属性。右侧数字来自正在跟拍的士兵。")
	var start=xl+span-565.
	btn(Rect2(start,cy-18,118,36),"street_auto","自动运镜",d.auto_view,"开关自动运镜  [ Enter ]")
	btn(Rect2(start+124,cy-18,103,36),"street_wide","近景   B" if d.wide else "全景   B",not d.auto_view and d.wide,"全景下可点选队员或下达移动命令")
	btn(Rect2(start+233,cy-18,96,36),"street_slow",["1×","0.5×","0.25×"][d.speed]+"   T",d.speed!=0,"切换播放速度")
	btn(Rect2(start+335,cy-18,91,36),"street_restart","重开   R",false,"重新开始，双方恢复完整编制")
	btn(Rect2(start+432,cy-18,118,36),"street_pause","继续  空格" if app.paused else "暂停  空格",false,"",app.paused)
	var width=(span-30.-7.*6.-10.)/8.
	for k in 8:
		var a=app.Street.ORDER[k]
		var side=int(k>=5)
		var x=xl+15+(width+6.)*k+10.*side
		var rect=Rect2(x,top+59,width,64)
		var live=d.count_for(k)
		var selected=not d.wide and k==d.current
		var col=SIDES[side] if live>0 else Color("697171")
		var hover=hot(rect,"street_kit"+str(k) if live else "guard",NAMES[side]+"  ·  "+Org.KIT[a]+"    "+("无人可跟拍" if live==0 else "在队 %d 人    再点切换同类队员"%live))
		var bg=Color("223030")
		if selected:bg=Color(col,.213)
		elif hover and live>0:bg=Color("364544")
		box(rect,bg,col if selected else LINE,1.5)
		box(Rect2(x,top+59,3,64),col)
		tx(str(k+1),x+10,top+75,17,col,TALL)
		if Model.Contact.TRAIN[a]>1:
			var member=d.squads[side].people[d.FIRST[k]]
			if s.tick-member.fired<6 and d.available(member):
				var portion=member.series_step/float(Model.Contact.TRAIN[a])
				box(Rect2(x+width-11.-portion*55.,top+63,55.*portion,3.5),GOLD)
		var cx=x+width*.5+4
		draw_texture_rect(illustrations[a],Rect2(cx-54.,top+62,108,32),false,IV if selected else col)
		mid(Org.KIT[a] if live else "无人可跟拍",cx,top+106,15,IV if live else MUTE,BOLD)
	if app.paused:
		box(Rect2(center-252,95,504,34),shade,LINE)
		mid("滚轮缩放    ·    Q / E 旋转    ·    Tab 换班    ·    [  ] 切换队员",center,111,15,MUTE,REG)

func street_result(d):
	var x=w*.5-315.
	var y=h*.5-193.
	box(Rect2(0,0,w,h),Color("09131670"))
	box(Rect2(x,y,630,386),Color("101c1efc"),LINE)
	box(Rect2(x,y,630,4),GOLD)
	mid("钟楼街口     /     交战 %.1f 秒"%s.age,x+315,y+43,17,GOLD)
	mid(("双方战平" if d.victor==2 else NAMES[d.victor]+"获胜"),x+315,y+93,34,IV)
	var cols=[74,171,264,346,413,488,569]
	for i in 7:mid(["步兵班","在队","在队比例","倒地","阵亡","开火","命中"][i],x+cols[i],y+150,15,MUTE)
	for side in 2:
		var n=d.squads[side].people.size()
		var row=[NAMES[side],"%d / %d"%[s.troops[side],n],"%d%%"%roundi(100.*s.troops[side]/n),d.notices[side],s.fallen[side],s.contact_system.rounds[side],s.contact_system.hits[side]]
		var at=y+186+side*42
		box(Rect2(x+32,at-19,566,38),Color(SIDES[side],.085))
		for q in 7:mid(row[q],x+cols[q],at,17,SIDES[side] if q==0 else IV)
	mid("按在队比例决胜。倒地统计累计人次，含阵亡及获救队员。",x+315,y+275,15,MUTE,REG)
	btn(Rect2(x+32,y+309,277,49),"street_exit","返回主菜单    Esc")
	btn(Rect2(x+321,y+309,277,49),"street_restart","再来一局    R",false,"",true)
