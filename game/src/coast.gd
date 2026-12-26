extends RefCounted
## White Bluff Beach. West is the surf. All units use the normal objective,
## perception, reservation and damage systems. No scripted fire or waves.
const TITLE="白崖滩"
const TARGET="海堤"
const Works=preload("res://src/fieldworks.gd")
const Holes=preload("res://src/shellholes.gd")
const HEIGHT=4.5
const RIM=HEIGHT+Holes.RIM
const FOOT=-28.
const CREST=-10.
# The throats splay at the beach and bend inland. This height profile is
# shared by terrain tessellation, infantry feet, sight and swept projectiles.
const LANES=[-34.,0.,34.]
const WIDTH=2.8
const ATTACK=[Vector2(-86,-32),Vector2(-83,1),Vector2(-49,36),Vector2(-93,-5)]
const SECTORS=[Vector2(-6,-24),Vector2(-6,0),Vector2(-6,24)]
const REAR=Vector2(10,1)
const SEA_LIMIT=-124.
# The southern inlet narrows the beach. Use the same tide contour for
# navigation, landing craft and the wet/dry sand in the terrain shader.
static func inlet(z:float)->float:
	return 38.*smoothstep(7.,34.,z)
# Three manned bays per squad. The two outboard gun bays have concrete
# cheeks and a roof instead of bags, and open into the trench at the rear.
const SECTIONS=[
	Vector4(-8,-24,6.08,.52),Vector4(-8,-16.45,5.57,.52),Vector4(-8,-31.54,5.68,.52),
	Vector4(-8,0,5.94,.52),Vector4(-10,-8.,6.25,.52),Vector4(-10,8.,6.25,.52),
	Vector4(-8,24,6.08,.52),Vector4(-8,31.54,5.68,.52),Vector4(-8,16.45,5.57,.52),
	Vector4(-8,-40.1,5.26,.52),Vector4(-8,40.1,5.26,.52)
]
const BUNKERS=[0,6]
const CEILING=1.94
const ROOF=2.57
const SLIT=1.44
const WRECKS=[[-71,-14,9.9,3.8],[-70,15,8.6,3.7],[-68,-39,9.4,3.65]]
const YAW=[-.45,.64,.32]
# Broken, staggered remnants of the old sea wall. Each length blocks
# sight only across its actual footprint. The breaks remain traversable.
const SEAWALL=[
	[-63,-23,2.2,7.2,.22],[-57,-9,2.6,6.9,-.24],[-55,5,2.3,6.5,.15],
	[-54,26,2.45,5.6,-.35],[-57,-38,2.6,6.8,-.23],[-42,-16,2.3,8.1,.26],
	[-37,1,2.45,7.35,-.33],[-58,13,2.36,6.3,.22],[-33,17,2.2,6.75,-.25],
	[-35,-23,2.15,5.8,-.16]
]
# Surviving spurs of chalk give local blind areas at the foot.
const SPURS=[
	[-50,-28,5.3,5.1,-.22],[-51,17,4.6,7.1,.11],
	[-48,-1,4.18,11.5,.22],
	[-31,-29,3.55,5.1,.13],[-39,-32,4.36,10.8,.32],
	[-42,30,4.46,13.8,-.37],[-43,11,6.9,6.2,.32],
	[-34,-41,4.,6.77,-.08],[-32,41,5.,7.22,.16],
	[-32,-13,4.3,10.1,.32],[-31,11,3.9,8.4,-.32]
]
# Surviving log ramps lie in two broken oblique runs just above the ebb.
const BREAKERS=[
	Vector3i(-89,-38,3),Vector3i(-88,-33,3),Vector3i(-87,-28,3),
	Vector3i(-84,-14,3),Vector3i(-83,-9,3),Vector3i(-82,-4,3),
	Vector3i(-80,13,3),Vector3i(-79,18,3),Vector3i(-73,23,3),
	Vector3i(-60,33,3),Vector3i(-58,38,3),Vector3i(-56,43,3),
	Vector3i(-78,-33,1),Vector3i(-74,6,1),Vector3i(-76,19,1),Vector3i(-72,-24,1),
	Vector3i(-62,-4,1),Vector3i(-58,-24,1),Vector3i(-60,9,1),
	Vector3i(-50,-15,1),Vector3i(-48,23,1),Vector3i(-42,3,1),Vector3i(-38,15,1),
	Vector3i(-44,-22,0),Vector3i(-30,22,0),Vector3i(-30,-5,0),Vector3i(-48,44,0),
	Vector3i(-34,6,0),Vector3i(-30,-21,0)
]
const CRATERS=[
	Vector3(-78,-5,2.35),Vector3(-80,-19,2.69),
	Vector3(-68,-30,3.2),Vector3(-66,1,2.9),Vector3(-68,17,3.07),Vector3(-63,-13,2.64),
	Vector3(-61,25,2.69),Vector3(-57,-34,3.1),Vector3(-54,-2,2.73),Vector3(-56,-17,2.13),
	Vector3(-50,9,3.04),Vector3(-54,21,2.14),Vector3(-50,-22,2.63),Vector3(-43,-9,3.1),
	Vector3(-42,20,2.16),Vector3(-40,-2,1.65),Vector3(-36,-18,3.49),Vector3(-36,10,2.1),
	Vector3(-35,23,2.23),Vector3(-31,-1,2.47),Vector3(-31,18,2.59),Vector3(-32,36,2.42),
	Vector3(-43,-42,3.02),Vector3(-41,42,2.65),Vector3(-32,-35,2.3),
	Vector3(9,24,2.67),Vector3(10,-29,2.97),Vector3(9,-11,2.1)
]
static var bowls=Holes.new(CRATERS)

# A continuous dogleg communication trench behind the fighting bays.
# Use the union of the cuts: no lips or transverse timbers at a junction.
const SPINE=[Vector2(2,-33),Vector2(2,-20),Vector2(4,-20),Vector2(4,-9),
	Vector2(2,-9),Vector2(2,9),Vector2(4,9),Vector2(4,20),Vector2(2,20),Vector2(2,40)]
const HALF=Works.DEPTH*.5
const DEPTH=.52
static var cuts=branches()

static func branches()->Array:
	# The firing trench continues beneath the gaps between the bags.
	# Behind each pillbox it rejoins the rear line around both cheeks.
	var result=[Rect2(-7.72,-43.1,Works.DEPTH,14.51),
		Rect2(-7.72,-19.45,Works.DEPTH,38.9),Rect2(-7.72,28.59,Works.DEPTH,14.51)]
	for j in range(1,SPINE.size()):
		result.append(Rect2(SPINE[j-1],SPINE[j]-SPINE[j-1]).abs().grow(HALF))
	for index in SECTIONS.size():
		var r=SECTIONS[index]
		var bay=Works.cut(r)
		if index in BUNKERS or r.x< -8.:result.append(bay)
		# Only the deep returns and actual firing bays need a rear passage.
		if index in [1,4,7,9]:continue
		var x=bay.get_center().x
		var back=4. if absf(r.y)>9. and absf(r.y)<20. else 2.
		result.append(Rect2(x-HALF,r.y-HALF,back-x+HALF*2.,HALF*2.))
	return result

static func trench(p:Vector2)->float:
	if p.x< -10. or p.x>5.4 or absf(p.y)>43.2:return 0.
	var d=.0
	for rect:Rect2 in cuts:
		if not rect.has_point(p):continue
		var left=p-rect.position
		var right=rect.end-p
		d=maxf(d,minf(minf(left.x,left.y),minf(right.x,right.y)))
		if d>=Works.EDGE:return -DEPTH
	return -DEPTH*d/Works.EDGE

static func lane_z(index:int,x:float)->float:
	var f=clampf((x-FOOT)/(CREST-FOOT),0.,1.)
	return LANES[index]+[1.,-1.,-1.][index]*(4.*f-2.)

static func grade(p:Vector2)->float:
	if p.x<=FOOT:return 0.
	if p.x>=CREST:return HEIGHT
	var index=0 if p.y< -17. else (2 if p.y>17. else 1)
	var width=absf(p.y-lane_z(index,p.x))
	var cliff=smoothstep(-20.8,-12.18,p.x+.77*sin(.36*p.y)+.38*sin(.9*p.y))
	if width>5.:return cliff*HEIGHT
	var f=(p.x-FOOT)/(CREST-FOOT)
	# Round off both transitions without a sharp lip under a planted boot.
	var ramp=lerpf(f,smoothstep(.0,1.,f),.38)
	return lerpf(ramp,cliff,smoothstep(3.38,5.,width))*HEIGHT

static func lane(p:Vector2)->int:
	for j in LANES.size():
		if absf(p.y-lane_z(j,p.x))<=WIDTH:return j
	return -1

static func ground(p:Vector2)->float:
	if p.x>FOOT and p.x<CREST:return grade(p)
	var base=HEIGHT if p.x>=CREST else 0.
	if p.x< -84. or p.x>14. or absf(p.y)>47.:return base
	var floor_y=trench(p)
	return base+(floor_y if floor_y<0. else bowls.bowl(p))

# Only test the strip between the two flat elevations. Ordinary marching
# and combat on a single level keep their original fast visibility path.
static func clear_ground(a:Vector2,b:Vector2)->bool:
	return horizon(a,b,ground(a)+1.49,ground(b)+1.49)>=1.

static func horizon(a:Vector2,b:Vector2,eye:float,head:float)->float:
	if minf(a.x,b.x)>=CREST or maxf(a.x,b.x)<=FOOT or minf(eye,head)>HEIGHT:return 1.
	if a.distance_squared_to(b)<5.:return 1.
	var along=b-a
	var lo=.0
	var hi=1.
	if absf(along.x)>.0001:
		var t1=(FOOT-a.x)/along.x
		var t2=(CREST-a.x)/along.x
		lo=maxf(.0,minf(t1,t2))
		hi=minf(1.,maxf(t1,t2))
	var count=maxi(1,ceili(along.length()*(hi-lo)/1.25))
	for i in range(count+1):
		var t=lerpf(lo,hi,float(i)/count)
		var ray=lerpf(eye,head,t)
		if ray<HEIGHT and ray<grade(a+along*t):return t
	return 1.

static func earth_hit(a:Vector3,b:Vector3):
	var top=Holes.RIM if maxf(a.x,b.x)<=FOOT else RIM
	if minf(a.y,b.y)>=top:return null
	return Holes.earth_hit(a,b,ground,top)

static func seats(s,b):
	bowls.seats(s,b)

# Dimensions below are also used to construct the visible concrete.
static func shell(r:Vector4)->Array:
	var result=[]
	for side in [-1.,1.]:
		result.append([r.x,r.y+side*3.91,.96,1.74])
		result.append([r.x+2.32,r.y+side*4.22,4.02,1.12])
	return result

static func roof(r:Vector4)->Rect2:
	return Rect2(r.x-.81,r.y-4.99,5.52,9.98)

static func terrain()->Dictionary:
	var forms=WRECKS.duplicate()
	var turns={}
	for i in WRECKS.size():turns[str(i)]=YAW[i]
	for wall in SEAWALL+SPURS:
		turns[str(forms.size())]=wall[4]
		forms.append(wall.slice(0,4))
	for i in BUNKERS:forms.append_array(shell(SECTIONS[i]))
	return {"buildings":forms,"turns":turns,"trees":[],"shelter":[],"roadside":BREAKERS,
		"guard_radius":10.95,"tops":{},"relief":true,"roof_height":CEILING,"earth":true,"extra_cover":seats,"bunkers":BUNKERS,
		"support":[[Vector2(-84,6),Vector2(-100,-18),Vector2(-108,-10),Vector2(-81,-10)],
			[Vector2(-6,-5),Vector2(18,17)]],
		"attached_gun":1,"index_ground":index_ground}

static func index_ground(s):
	s.sight.terrain=s.site
	for j in s.blockers.size():
		var rock=j>=WRECKS.size()+SEAWALL.size() and j<WRECKS.size()+SEAWALL.size()+SPURS.size()
		var at=s.blockers[j].get_center()
		var top=grade(at)+(4.27 if rock else CEILING)
		s.sight.hulls[j].ceiling=top
		s.land.tops[s.blockers[j]]=top
	for x in range(-26,-10,2):
		for z in range(-108,109,2):
			var p=Vector2(x,z)
			if lane(p)<0:s.grid.set_point_solid(s.cell(p))
	for i in BUNKERS:
		var r=SECTIONS[i]
		s.grenades.add(roof(r),HEIGHT+ROOF,s.Grenades.STONE,null,HEIGHT+CEILING)
		s.grenades.add(Works.wall(r),HEIGHT+CEILING,s.Grenades.STONE,null,HEIGHT+SLIT)
	# Prefer travelling along the shared trench floor. Either side can
	# use it, including a medic carrying a casualty or an assault party.
	for x in range(-8,7,2):
		for z in range(-42,43,2):
			var point=Vector2(x,z)
			if trench(point)>-.4 or not s.valid(point):continue
			var k=s.cell(point)
			s.grid.set_point_weight_scale(k,.72)
			s.cover_tiles[k]=true
	# The surf is shallow at the ramps. No routing out into the sea.
	for z in range(-108,109,2):
		for x in range(-144,-84,2):
			if x<SEA_LIMIT+inlet(z):s.grid.set_point_solid(s.cell(Vector2(x,z)))
