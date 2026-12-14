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
const KIT=["M1 加兰德","98k","卡宾枪","MP 40 冲锋枪","自动步枪","MG 42 班用机枪","美军冲锋枪","美军班用机枪","救护包"]
const LINE=[
	[SEMI,US_COMPACT,SEMI,SEMI,AUTO,SEMI,LIGHT,SEMI,SEMI,SEMI,SEMI,SEMI],
	[COMPACT,LONG,SUPPORT,LONG,LONG,LONG,LONG,LONG,LONG]
]
const ROLE=[
	["班长","副班长","侦察员","侦察员","自动步枪手","副射手","弹药手","步枪手","步枪手","步枪手","步枪手","步枪手"],
	["班长","副班长","机枪手","副射手","弹药手","步枪手","步枪手","步枪手","步枪手"]
]
const COST=[[38,26,10],[29,26,10]]
const TEAMS=3
const MEDICS=TEAMS*2

static func size_of(team:int,kind:int)->int:
	if kind==AID:return 2
	if kind==ENG:return 8
	return LINE[team].size()

static func role_of(team:int,kind:int,i:int)->String:
	if kind==INF:return ROLE[team][i]
	if kind==AID:return "卫生员" if i==0 else "担架员"
	return "工兵班长" if i==0 else ("副班长" if i==1 else "工兵")

static func outfit(team:int,kind:int,i:int)->int:
	if kind==INF:return LINE[team][i]
	if kind==AID:return BAG
	if i==0:return LIGHT if team==US else COMPACT
	if i==1:return US_COMPACT if team==US else LONG
	if i%4==3:return LIGHT
	return SEMI if team==US else LONG

static func layout(team:int,capacity:int)->Array:
	# Leave three pairs for care, keep every line squad intact and distribute
	# the remaining construction detail evenly. Base reserves are external.
	var full=size_of(team,INF)
	var line_count=roundi(float(capacity-MEDICS-26)/full)
	var engineers=capacity-MEDICS-line_count*full
	var list=[]
	for i in line_count+6:
		if i<3 or i>=9:list.append(Vector2i(INF,full))
		elif i<6:list.append(Vector2i(ENG,engineers/3+int(i-3<engineers%3)))
		else:list.append(Vector2i(AID,2))
	return list

static func condition(m)->String:
	if m.lost:return "离队"
	if m.on_bed:return "转运中"
	if m.wounded>0.:return "救护中" if m.attended or m.assigned_medic else "待救护"
	if m.hp<.48:return "重伤"
	if m.hp<.88:return "轻伤"
	if m.hand>0:return "救助中"
	return "在队"

static func fitness(u)->int:
	var count=0
	for m in u.people:
		if not m.lost and m.wounded<=0. and m.hp<.88:count+=1
	return count

# Temporary attachment in the short match. Also available as an opt-in
# before the first tick of a large match. Stable person and roster indices.
static func assign_support(u,enabled:bool):
	if u.team!=US or u.kind!=INF or u.people.size()!=LINE[US].size():return
	var m=u.people[8]
	m.kit=US_SUPPORT if enabled else LINE[US][8]
	m.duty="增配机枪手" if enabled else ROLE[US][8]
