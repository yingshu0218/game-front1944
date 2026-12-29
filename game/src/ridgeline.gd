extends RefCounted
## Grey Ridge. West is the near side of the assault. The first nine
## parapets are the three squad sectors, the rest are available to either
## side as they move. Positions are in the same metres as the simulation.
const Works=preload("res://src/fieldworks.gd")
const TITLE="灰岭"
const TARGET="中垒"
const SECTORS=[Vector2(0,-23),Vector2(-4,0),Vector2(2,23)]
const ATTACK=[Vector2(-94,-22),Vector2(-90,1),Vector2(-96,23),Vector2(-105,0)]
const REAR=Vector2(13,3)
const SECTIONS=[
	Vector4(-5,-23,8.2,.52),Vector4(-2,-17.5,5.6,0),Vector4(1,-28.25,6.4,.52),
	Vector4(-8,0,9.6,.52),Vector4(-4,-5.4,6.6,.52),Vector4(-2,5.2,6.2,0),
	Vector4(-2,23,8.4,.52),Vector4(3,17.8,6.4,.52),Vector4(2,28.2,6.8,.52),
	# Two rear bays and the surviving bend of the abandoned trench.
	# Open ground between the lines is broken by shell holes.
	Vector4(10,-15,8.3,.52),Vector4(11,14,8.2,.52),
	Vector4(-61,-12,6.7,.48),Vector4(-59,-5,5.6,.44),Vector4(-56,1,4.8,.43)
]
const TIMBER=[
	Vector3i(6,18,2),Vector3i(3,-14,2),Vector3i(-56,-15,1),
	Vector3i(-65,32,3),Vector3i(-64,36,3),
	# Outcrops break through the spurs. Fallen trunks sit off the crater lips.
	Vector3i(-273,-12,7),Vector3i(-268,-9,9),Vector3i(-259,18,6),
	Vector3i(-253,-29,7),Vector3i(-249,-32,9),Vector3i(-244,4,6),
	Vector3i(-237,32,7),Vector3i(-227,-12,7),Vector3i(-223,-8,9),
	Vector3i(-210,12,6),Vector3i(-197,-4,7),Vector3i(-191,31,9),
	Vector3i(-182,-26,6),Vector3i(-179,18,7),Vector3i(-175,22,9),
	Vector3i(-165,-4,6),Vector3i(-148,-22,7),Vector3i(-143,14,6),
	Vector3i(-129,27,7),Vector3i(-121,-19,6),Vector3i(-116,-25,9),
	Vector3i(-111,-4,7),Vector3i(-106,14,6),Vector3i(-94,24,7),
	Vector3i(-86,-20,7),Vector3i(-82,-16,9),Vector3i(-80,2,6)
]
# Blast scars, unconnected stands of broken trunks and the access roads.
const CRATERS=[
	Vector3(-76,-11,2.6),Vector3(-65,-31,2.5),Vector3(-62,-20,3.8),
	Vector3(-57,-9,1.8),Vector3(-54,-1,2.6),Vector3(-54,-23,2.2),
	Vector3(-47,9,3.1),Vector3(-42.5,-14.5,2.45),Vector3(-42,27,2.1),
	Vector3(-39,0,1.9),Vector3(-38,-10,1.65),Vector3(-34,14,1.75),
	Vector3(-27,-26,3.7),Vector3(-23,-22,1.6),Vector3(-18,-3,2.7),
	Vector3(-17,9,2.2),Vector3(-29,13,2.4),Vector3(-20,23,1.6),
	Vector3(-10,25,2.8),Vector3(-66,21,2.2),Vector3(-71,11,2.8),
	Vector3(-5,20,2.1),Vector3(14,-18,3.1),Vector3(10,23,1.8),
	Vector3(3,-10,2.1),Vector3(-22,-30,1.95),Vector3(-7,-14,2.35),
	# Scattered overshoots beyond the ends of the barrage.
	Vector3(-54,-36,3.2),Vector3(-40,-41,3.4),Vector3(-13,-44,3.2),
	Vector3(-47,35,2.8),Vector3(-28,44,3.35),Vector3(-23,39,2.1),
	Vector3(-66,-36,2.9),Vector3(3,44,3.3),Vector3(16,-26,2.8)
]
const STUMPS=[
	[-79,-30],[-72,-14],[-64,-22],[-61,2],[-60,11],[-59,18],[-42,21],[-44,-30],
	[-35,-18],[-29,-18],[-27,-16],[-25,1],[-15,4],[-18,27],[-31,27],[-33,31],
	[2,-10],[9,-21],[15,13],[19,15],[8,24],[-8,31],[-64,31],[-52,-34]
]
const PATHS=[
	[[-94,6],[-78,4],[-62,7],[-48,1],[-29,-2],[-13,3],[-5,1],[5,0],[22,-6],[81,-19]],
	[[-6,1],[-7,-9],[-1,-17],[-3,-24],[3,-30]],
	[[-5,1],[-6,9],[5,15],[1,22],[4,27],[1,34]],
	[[26,8],[12,4],[2,0],[4,-13],[1,-20],[-3,-25]],
	[[12,4],[10,13],[5,17],[1,20]]
]
# The terrain, stationary feet and projectile sweeps all use this profile.
# Only immutable map geometry is shared between games. Occupancy is local.
const Holes=preload("res://src/shellholes.gd")
const Survey=preload("res://src/rolling_ground.gd")
const FOOT=Survey.WEST
const CREST=Survey.EAST
const RIM=4.8
# A broken spine and two oblique spurs fall away towards the old trench.
# Negative strokes cut shallow gullies between them.
static var survey=Survey.new([
	[-309,26,49,37,.34,1.43],[-304,-16,48,22,-.55,-.74],
	[-273,-30,54,25,.83,2.86],[-266,10,39,15,-.6,-.94],
	[-245,27,39,28,-.92,2.97],[-243,-9,29,9,.48,-.53],
	[-217,-26,24,53,-.39,2.25],[-208,21,34,18,.52,-1.18],
	[-190,-2,30,12,-.82,-.79],[-166,21,30,59,.53,2.73],
	[-176,-34,37,19,-.28,1.84],[-152,-12,29,18,-.37,-1.03],
	[-134,21,21,43,-.26,.98],[-123,-35,31,38,.28,2.82],
	[-115,8,18,28,-.34,-.67],[-96,29,32,44,-.73,2.02],
	[-86,-11,17,41,.2,1.34],[-80,24,17,20,-.15,-.67]
])
# A scattered artillery fall across the western clearing.
const OUTER=[
	Vector3(-271,-26,3.45),Vector3(-276,-18,2.25),Vector3(-264,-21,2.),
	Vector3(-274,5,3.4),Vector3(-267,11,1.55),Vector3(-275,25,2.9),
	Vector3(-251,-9,3.5),Vector3(-242,12,2.7),Vector3(-248,27,2.4),
	Vector3(-233,-24,3.7),Vector3(-227,-29,2.2),Vector3(-236,3,2.9),
	Vector3(-199,-22,3.05),Vector3(-196,-28,2.4),Vector3(-202,5,3.4),
	Vector3(-193,12,2.5),Vector3(-203,19,3.2),Vector3(-197,26,2.4),
	Vector3(-173,-14,3.6),Vector3(-179,-6,2.4),Vector3(-169,13,2.6),
	Vector3(-162,31,3.),Vector3(-146,1,2.7),Vector3(-137,-20,2.4)]
static var bowls=Holes.new(CRATERS+OUTER)

static func grade(p:Vector2)->float:
	return survey.grade(p) if p.x<CREST else .0

static func horizon(a:Vector2,b:Vector2,eye:float,head:float)->float:
	return survey.horizon(a,b,eye,head)

static func survey_ground(s):
	s.sight.terrain=s.site

static func ground(p:Vector2)->float:
	if p.x<CREST:
		var base=survey.grade(p)
		if p.x< -281. or absf(p.y)>49.:return base
		if p.x>=-62.:
			var cut=Works.height_at(p,SECTIONS)
			if cut<.0:return base+cut
		return base+bowls.bowl(p)
	if p.x>22. or absf(p.y)>49.:return .0
	if p.x>=-62. and p.x<=14.1:
		var trench=Works.height_at(p,SECTIONS)
		if trench<.0:return trench
	return bowls.bowl(p)

static func earth_hit(a:Vector3,b:Vector3):
	return survey.impact(a,b,ground,Holes.RIM)

static func seats(s,b):
	bowls.seats(s,b)

# Earth-roofed log shelters. They interrupt lines of sight into the
# approach and force decisions between the openings on either side.
const SHELTERS=[
	[-48,-18,5.2,9.2],[-13,-17,5.3,8.4],[-10,15,5.0,9.8],
	[-3,-37,12.6,4.2],[-2,36.6,11.4,4.5]]
const TURNS={"0":-.22,"1":.13,"2":-.19,"3":.055,"4":-.064}

static func terrain()->Dictionary:
	return {"buildings":SHELTERS,"turns":TURNS,"trees":STUMPS,"shelter":[],
		"support":[[Vector2(-74,11),Vector2(-100,-13),Vector2(-105,5),Vector2(-71,6)],
			[Vector2(-5,-10),Vector2(25,22),Vector2(40,-6),Vector2(8,-7)]],
		"roadside":TIMBER,"roof_height":2.85,"attached_gun":1,
		"earth":true,"extra_cover":seats,"relief":true,"rolling":true,"index_ground":survey_ground}
