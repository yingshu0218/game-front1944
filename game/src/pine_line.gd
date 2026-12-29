extends RefCounted
## Pine Line. The logging track ends at a field fortification facing west.
## The twelve firing bays are connected by traverses and a support trench.
const Works=preload("res://src/fieldworks.gd")
const Holes=preload("res://src/shellholes.gd")
const Survey=preload("res://src/rolling_ground.gd")
const TITLE="松林壕"
const TARGET="主壕"
const FOOT=Survey.WEST
const CREST=Survey.EAST
const RIM=4.8
const ATTACK=[Vector2(-102,-43),Vector2(-92,-29),Vector2(-97,-13),
	Vector2(-91,10),Vector2(-99,26),Vector2(-104,42),Vector2(-113,0)]
const SECTORS=[Vector2(-7,-30),Vector2(-5,0),Vector2(-7,30)]
const REAR=Vector2(20,3)
const HALF=Works.DEPTH*.5
const DEPTH=.52
const BUNKERS=[]
const SECTIONS=[
	Vector4(-6,-41,6,DEPTH),Vector4(-10,-33.5,6.6,DEPTH),
	Vector4(-10,-26.5,6,DEPTH),Vector4(-6,-19.5,6,DEPTH),
	Vector4(-4,-11.5,6,DEPTH),Vector4(-8,-4,6.8,DEPTH),
	Vector4(-8,4,6.8,DEPTH),Vector4(-4,11.5,6,DEPTH),
	Vector4(-6,19.5,6.3,DEPTH),Vector4(-10,27,6.4,DEPTH),
	Vector4(-10,34.2,6,DEPTH),Vector4(-4,41.5,6,DEPTH)]
# Each US squad covers four bays. Keep the automatic rifle team together.
const GUARD=[
	[2,3,7, 5,4,6, 1,0,8, 9,10,11],
	[7,2,3, 5,4,6, 8,0,1, 11,10,9],
	[11,9,10, 0,1,8, 6,4,5, 7,3,2]]
const LINKS=[
	[[8,-41],[8,-23],[12,-23],[12,-11.5],[8,-11.5],[8,3],[11,3],[11,23],[8,23],[8,41.5]],
	[[-4.33,-41],[8,-41]], [[-4.33,-19.5],[3,-19.5],[3,-16],[12,-16]],
	[[-6.33,-4],[0,-4],[0,-1],[8,-1]], [[-2.33,11.5],[11,11.5]],
	[[-8.33,27],[2,27],[2,30],[8,30]], [[-2.33,41.5],[8,41.5]]]
static var cuts=branches()

static func branches()->Array:
	var result=[]
	# Longitudinal runs meet part way between bays. The short lateral
	# traverses break lines of sight down the firing trench.
	for i in SECTIONS.size():
		var r=SECTIONS[i]
		var a=Works.cut(r)
		var lo=(r.y+SECTIONS[i-1].y)*.5 if i>0 else a.position.y+HALF
		var hi=(r.y+SECTIONS[i+1].y)*.5 if i+1<SECTIONS.size() else a.end.y-HALF
		var run=Rect2(a.position.x,lo-HALF,Works.DEPTH,hi-lo+2.*HALF)
		if i>0 and r.x==SECTIONS[i-1].x:
			result[-1]=result[-1].merge(run)
			continue
		if i>0:
			var dx=SECTIONS[i-1].x-r.x
			result.append(Rect2(a.get_center().x,lo,dx,.0).abs().grow(HALF))
		result.append(run)
	for path in LINKS:
		for i in range(1,path.size()):
			var p=Vector2(path[i-1][0],path[i-1][1])
			var q=Vector2(path[i][0],path[i][1])
			result.append(Rect2(p,q-p).abs().grow(HALF))
	return result

static func trench(p:Vector2)->float:
	if p.x< -10. or p.x>13.4 or absf(p.y)>45.:return .0
	var depth=.0
	for rect:Rect2 in cuts:
		if not rect.has_point(p):continue
		var a=p-rect.position
		var b=rect.end-p
		depth=maxf(depth,minf(minf(a.x,a.y),minf(b.x,b.y)))
		if depth>=Works.EDGE:return -DEPTH
	return -DEPTH*depth/Works.EDGE

# An old timber road cuts across the saddle. The gullies run obliquely
# down the clearing, with outcrops and broken trees on their upper edges.
const TRACK=[[-323,-25],[-295,-20],[-252,-25],[-213,-16],[-194,-3],
	[-160,7],[-125,13],[-98,8],[-82,11]]
const TIMBER=[
	Vector3i(-273,11,7),Vector3i(-269,15,9),Vector3i(-256,-32,6),
	Vector3i(-249,34,6),Vector3i(-230,-7,6),Vector3i(-225,-2,9),
	Vector3i(-226,25,7),Vector3i(-216,-37,7),Vector3i(-207,9,1),
	Vector3i(-202,38,9),Vector3i(-193,-16,6),Vector3i(-188,-12,9),
	Vector3i(-178,25,7),Vector3i(-166,-27,7),Vector3i(-163,2,1),
	Vector3i(-152,38,6),Vector3i(-148,-8,6),Vector3i(-139,-34,9),
	Vector3i(-129,23,7),Vector3i(-126,17,1),Vector3i(-117,-16,7),
	Vector3i(-112,-20,6),Vector3i(-104,38,7),Vector3i(-92,-35,6),
	Vector3i(-89,16,1),Vector3i(-85,-4,9),Vector3i(-74,-27,7),
	Vector3i(-70,38,6),Vector3i(-64,4,6),Vector3i(-60,8,9),
	Vector3i(-51,25,7),Vector3i(-43,-35,6),Vector3i(-37,-9,6),
	Vector3i(-32,35,9),Vector3i(-27,13,6),Vector3i(15,-27,1),
	Vector3i(16,17,2),Vector3i(19,-12,2),Vector3i(24,25,1)]
# Pine fingers follow the shoulders of the drainage channels. These
# trunks are indexed by the simulation as well as the renderer.
const PINES=[
	[-317,-24],[-314,-21],[-310,-27],[-318,2],[-315,6],[-311,3],[-306,1],
	[-303,33],[-298,30],[-294,36],[-291,27],[-287,32],[-291,-40],[-285,-38],
	[-255,39],[-250,44],[-245,41],[-242,47],[-240,44],[-236,49],
	[-218,-48],[-213,-43],[-208,-47],[-222,-46],[-224,-41],
	[-186,38],[-184,33],[-181,40],[-177,42],[-174,36],[-171,44],[-166,47],
	[-168,-40],[-164,-35],[-159,-38],[-155,-32],[-156,-26],[-152,-29],
	[-157,-44],[-152,-42],[-149,-36],[-144,-38],[-142,-43],[-142,-48],
	[-131,34],[-128,31],[-124,26],[-120,28],[-118,34],[-116,24],[-112,29],
	[-114,39],[-111,45],[-106,47],[-101,44],[-98,37],[-97,42],
	[-105,-43],[-101,-39],[-98,-44],[-95,-47],[-89,-42],[-84,-36],[-81,-39],
	[-73,45],[-69,48],[-64,43],[-62,39],[-61,46],[-57,47],[-49,43],
	[27,-42],[31,-37],[30,-29],[32,-26],[27,39],[32,37],[31,29]]
const STUMPS=[[-79,-34],[-77,-22],[-72,15],[-67,-11],[-66,35],
	[-60,-29],[-58,4],[-56,7],[-50,29],[-46,-38],[-44,-33],
	[-36,-13],[-33,38],[-31,33],[-30,11],[-27,-24],[-22,17],
	[18,-31],[24,-21],[24,32],[29,33]]
const CRATERS=[
	Vector3(-76,2,2.5),Vector3(-74,27,3.2),Vector3(-68,-32,2.3),
	Vector3(-64,-19,3.4),Vector3(-61,18,2.2),Vector3(-58,-6,2.7),
	Vector3(-56,-11,1.7),Vector3(-55,39,3.3),Vector3(-50,-24,2.3),
	Vector3(-48,8,3.4),Vector3(-42,18,1.9),Vector3(-41,-4,2.6),
	Vector3(-39,31,2.1),Vector3(-36,-28,3.6),Vector3(-32,-19,1.7),
	Vector3(-30,2,2.7),Vector3(-29,24,3.3),Vector3(-26,-39,3.4),
	Vector3(-24,-8,2.9),Vector3(-21,29,2.2),Vector3(-20,42,2.6),
	Vector3(-18,-20,2.7),Vector3(-16,6,2.3),Vector3(-15,-32,1.6)]
const OUTER=[
	Vector3(-268,-18,2.7),Vector3(-253,2,3.2),Vector3(-247,18,2.3),
	Vector3(-241,-36,2.6),Vector3(-237,36,2.8),Vector3(-220,-22,3.1),
	Vector3(-218,4,1.9),Vector3(-206,-29,2.2),Vector3(-199,24,3.2),
	Vector3(-190,-39,2.7),Vector3(-184,10,2.1),Vector3(-173,-11,3.4),
	Vector3(-158,22,2.9),Vector3(-148,-32,2.6),Vector3(-141,8,2.1),
	Vector3(-135,-14,2.9),Vector3(-124,39,2.8),Vector3(-112,6,3.4),
	Vector3(-107,-32,2.5),Vector3(-98,23,3.2),Vector3(-92,-15,2.7)]
static var bowls=Holes.new(CRATERS+OUTER)
static var survey=Survey.new([
	[-310,-32,58,29,.6,1.86],[-296,24,41,38,-.6,1.52],
	[-266,-8,49,19,.43,-.85],[-244,32,45,25,.52,1.52],
	[-229,-26,49,21,.42,1.61],[-210,12,25,48,-.28,-.58],
	[-189,40,32,37,.36,1.38],[-162,-25,34,36,-.75,2.16],
	[-142,16,27,35,-.18,-.71],[-120,36,41,26,.45,2.63],
	[-113,-18,37,17,-.43,1.74],[-96,1,31,14,.45,-.81],
	[-89,-34,19,33,-.65,2.73],[-81,21,18,35,.43,2.12],
	[-78,-8,14,20,-.63,1.36]])

static func grade(p:Vector2)->float:
	return survey.grade(p) if p.x<CREST else .0

static func horizon(a:Vector2,b:Vector2,eye:float,head:float)->float:
	return survey.horizon(a,b,eye,head)

static func survey_ground(s):
	s.sight.terrain=s.site

static func ground(p:Vector2)->float:
	if p.x>=-10.:return trench(p)
	return grade(p)+bowls.bowl(p)

static func earth_hit(a:Vector3,b:Vector3):
	return survey.impact(a,b,ground,Holes.RIM)

static func seats(s,b):
	bowls.seats(s,b)

static func terrain()->Dictionary:
	return {"attacker":1,"guard_detail":GUARD,"guard_radius":16.,
		"buildings":[],"turns":{},"trees":STUMPS+PINES,"shelter":[],
		"support":[[Vector2(1,-17),Vector2(28,27),Vector2(42,-9),Vector2(8,-6)],
			[Vector2(-86,40),Vector2(-105,-37),Vector2(-118,-35),Vector2(-72,-28)]],
		"roadside":TIMBER,"attached_gun":1,"earth":true,"extra_cover":seats,
		"relief":true,"rolling":true,"index_ground":survey_ground}
