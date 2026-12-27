extends RefCounted
## Original game roster for the village scenario. Table strengths inspire the
## two line squads. Attachments and all equipment profiles are game abstractions.
const BLOCK=16
const US=0
const INF=0
const ENG=1
const AID=2
const SEMI=0
const LONG=1
const LIGHT=2
const COMPACT=3
const AUTO=4
const SUPPORT=5
const US_COMPACT=6
const US_SUPPORT=7
const BAG=8
const KIT=["M1 加兰德","Kar98k","M1 卡宾枪","MP 40","M1918A2 BAR","MG 42","M1A1 汤姆森","M1919A6","救护包"]
const LINE=[
	[US_COMPACT,SEMI,SEMI,SEMI,AUTO,SEMI,LIGHT,SEMI,SEMI,SEMI,SEMI,SEMI],
	[COMPACT,LONG,SUPPORT,LONG,LONG,LONG,LONG,LONG,LONG]
]
const ROLE=[
	["班长","副班长","侦察员","侦察员","自动步枪手","副射手","弹药手","步枪手","步枪手","步枪手","步枪手","步枪手"],
	["班长","副班长","机枪手","副射手","弹药手","步枪手","步枪手","步枪手","步枪手"]
]
static func size_of(team:int,kind:int)->int:
	if kind==AID:return 2
	if kind==ENG:return 8
	return LINE[team].size()

static func role_of(team:int,kind:int,i:int,lane:int=0)->String:
	if kind==INF and outfit(team,kind,i,lane)==US_SUPPORT:return "机枪手"
	if kind==INF:return ROLE[team][i]
	if kind==AID:return "卫生员" if i==0 else "担架员"
	return "工兵班长" if i==0 else ("副班长" if i==1 else "工兵")

static func outfit(team:int,kind:int,i:int,lane:int=0)->int:
	if kind==INF and team==US and lane==2 and LINE[team][i]==AUTO:return US_SUPPORT
	if kind==INF:return LINE[team][i]
	if kind==AID:return BAG
	if i==0:return LIGHT if team==US else COMPACT
	if i==1:return US_COMPACT if team==US else LONG
	if i%4==3:return LIGHT
	return SEMI if team==US else LONG

static func title(u)->String:
	if u.detachment>0:
		return ("单兵" if u.people.size()==1 else "临编")+" %02d"%u.detachment
	return "医疗组" if u.kind==AID else squad_name(u.lane)

static func squad_name(lane:int)->String:
	return "一二三四五六七八九"[lane]+"班" if lane>=0 and lane<9 else "%d 班"%(lane+1)

static func call_sign(m)->String:
	return "%d-%02d"%[m.home+1,m.number+1]

static func condition(m)->String:
	if m.lost:return "阵亡"
	if m.dragged:return "转移中"
	if m.on_bed:return "转运中"
	if m.wounded>0.:return "急救中" if m.attended else ("等候医疗兵" if m.assigned_medic else "待救护")
	if m.hp<.48:return "重伤"
	if m.hp<.88:return "轻伤"
	if m.hand>0:return "救助中"
	return "在队"

static func fitness(u)->int:
	var count=0
	for m in u.people:
		if not m.lost and m.wounded<=0. and m.hp<.88:count+=1
	return count
