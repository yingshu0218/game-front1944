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
	# Reverse slope and flank returns, with gaps to the casualty route.
	Vector4(10,-15,8.3,.52),Vector4(11,14,8.2,.52),Vector4(10,-4,6.6,0),
	Vector4(-7,-33,6.8,0),Vector4(-7,32,7.4,.52),
	# Overrun outer works, in front of the main defensive line.
	Vector4(-34,-24,6.4,0),Vector4(-30,-9,5.4,0),Vector4(-26,6,6.8,0),
	Vector4(-37,18,7.6,0),Vector4(-27,28,5.8,0),
	# One abandoned firing trench curves around the destroyed dugout.
	# The centre has only isolated traverses, with a bare field to the south.
	Vector4(-61,-12,6.7,.48),Vector4(-59,-5,5.6,.44),Vector4(-56,1,4.8,.43),
	Vector4(-52,-29,5.8,.45),Vector4(-50,-23,5.7,.46),
	Vector4(-39,-17,9.4,0),Vector4(-43,4,6.1,0),Vector4(-36,24,5.3,0)
]
const TIMBER=[
	Vector3i(-78,15,2),Vector3i(6,18,2),Vector3i(3,-12,2),Vector3i(-52,16,2),
	Vector3i(-68,-19,1),Vector3i(-66,-4,1),Vector3i(-70,24,1),
	Vector3i(-60,-27,1),Vector3i(-56,-15,1),Vector3i(-55,6,1),
	Vector3i(-65,32,3),Vector3i(-64,36,3),Vector3i(-63,40,3),
	Vector3i(-42,-24,1),Vector3i(-43,-8,1),Vector3i(-43,13,1),
	Vector3i(-22,-14,1),Vector3i(-20,16,1),Vector3i(16,1,1)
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
	# Shell holes on the two exposed approaches past the end works.
	Vector3(-54,-36,3.2),Vector3(-40,-41,3.4),Vector3(-26,-42,3.3),Vector3(-13,-44,3.2),
	Vector3(-56,36,3.1),Vector3(-43,41,3.3),Vector3(-28,44,3.35),Vector3(-15,41,3.2),
	Vector3(-66,-36,2.9),Vector3(-69,35,3.2),Vector3(1,-44,2.9),Vector3(3,44,3.3),
	Vector3(12,-39,3.2),Vector3(14,37,3.3),Vector3(16,-26,2.8),Vector3(17,26,3.2)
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
const RIM=Holes.RIM
static var bowls=Holes.new(CRATERS)

static func ground(p:Vector2)->float:
	if p.x< -81. or p.x>22. or absf(p.y)>49.:return .0
	if p.x>=-62. and p.x<=14.1:
		var trench=Works.height_at(p,SECTIONS)
		if trench<.0:return trench
	return bowls.bowl(p)

static func earth_hit(a:Vector3,b:Vector3):
	return Holes.earth_hit(a,b,ground)

static func seats(s,b):
	bowls.seats(s,b)

# Earth-roofed log shelters. They interrupt lines of sight into the
# approach and force decisions between the openings on either side.
const SHELTERS=[[-48,-18,5.2,9.2],[-33,1,5.1,7.7],[-48,21,5.2,9.6],
	[-24,-8,4.6,6.7],[-27,21,5.1,5.6],[-13,-17,5.3,8.4],[-10,15,5.0,9.8],
	[-33,-33,9.6,5.2],[-34,33,9.1,5.3],[-15,-31,7.5,4.6],[-16,31,7.5,4.6],
	[-3,-37,12.6,4.2],[-2,36.6,11.4,4.5],[-45,-30.5,6.7,7.8],[-47,32,5.3,8.4]]
const TURNS={"0":-.22,"1":.19,"2":-.28,"3":.31,"4":-.29,"5":.13,"6":-.19,"7":.11,"8":-.17,"9":-.25,"10":.18,"11":.055,"12":-.064,"13":.21,"14":-.14}

static func terrain()->Dictionary:
	return {"buildings":SHELTERS,"turns":TURNS,"trees":STUMPS,"shelter":[],
		"support":[[Vector2(-74,11),Vector2(-100,-13),Vector2(-105,5),Vector2(-71,6)],
			[Vector2(-5,-10),Vector2(25,22),Vector2(40,-6),Vector2(8,-7)]],
		"roadside":TIMBER,"roof_height":2.85,"attached_gun":1,
		"earth":true,"extra_cover":seats}
