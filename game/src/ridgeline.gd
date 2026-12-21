extends RefCounted
## Grey Ridge. West is the near side of the assault. The first nine
## parapets are the three squad sectors, the rest are available to either
## side as they move. Positions are in the same metres as the simulation.
const Works=preload("res://src/fieldworks.gd")
const TITLE="灰岭"
const TARGET="中垒"
const SECTORS=[Vector2(0,-23),Vector2(-4,0),Vector2(2,23)]
const ATTACK=[Vector2(-76,-22),Vector2(-72,1),Vector2(-78,23),Vector2(-87,0)]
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
	Vector4(-63,-12,6.7,0),Vector4(-59,-1,6.3,0),Vector4(-62,25,6.8,0),
	Vector4(-51,-27,7.4,0),Vector4(-49,-6,6.5,0),Vector4(-52,12,6.6,0),
	Vector4(-39,-17,9.4,0),Vector4(-43,4,9.0,0),Vector4(-36,24,9.4,0)
]
const TIMBER=[
	Vector3i(-68,-19,1),Vector3i(-66,-4,1),Vector3i(-70,24,1),
	Vector3i(-60,-27,1),Vector3i(-56,-15,1),Vector3i(-56,4,1),
	Vector3i(-62,15,1),Vector3i(-58,30,1),Vector3i(-57,20,1),
	Vector3i(-42,-24,1),Vector3i(-43,-8,1),Vector3i(-43,13,1),
	Vector3i(-22,-14,1),Vector3i(-20,16,1),Vector3i(16,1,1)
]
# Blast scars, unconnected stands of broken trunks and the access roads.
const CRATERS=[
	Vector3(-76,-11,2.6),Vector3(-65,-31,2.5),Vector3(-62,-20,3.8),
	Vector3(-57,-9,1.8),Vector3(-54,-1,2.6),Vector3(-54,-23,2.2),
	Vector3(-49,10,3.3),Vector3(-43,-14,2.6),Vector3(-42,27,2.1),
	Vector3(-39,0,1.9),Vector3(-39,-12,1.1),Vector3(-35,14,1.7),
	Vector3(-27,-26,3.7),Vector3(-23,-22,1.6),Vector3(-18,-3,2.7),
	Vector3(-17,9,2.2),Vector3(-29,13,2.4),Vector3(-20,23,1.6),
	Vector3(-14,29,2.8),Vector3(-66,21,2.2),Vector3(-71,11,2.8),
	Vector3(-5,20,2.1),Vector3(14,-18,3.1),Vector3(10,23,1.8),
	Vector3(3,-10,2.1),Vector3(-17,-31,1.8),Vector3(-3,-18,2.9)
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
static func ground(p:Vector2)->float:
	if p.x< -8. or p.x>14.1 or absf(p.y)>37.:return .0
	return Works.height_at(p,SECTIONS)

# Earth-roofed log shelters. They interrupt lines of sight into the
# approach and force decisions between the openings on either side.
const SHELTERS=[[-48,-18,5.2,9.2],[-33,1,5.1,7.7],[-48,21,5.2,9.6],
	[-24,-8,4.6,6.7],[-27,21,5.1,5.6],[-13,-17,5.3,8.4],[-10,15,5.0,9.8]]
const TURNS={"0":-.22,"1":.19,"2":-.28,"3":.31,"4":-.29,"5":.13,"6":-.19}
