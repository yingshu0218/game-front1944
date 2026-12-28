extends RefCounted
const Roster=preload("res://src/roster.gd")
const Mind=preload("res://src/field_mind.gd")
## Game-only timing. Each event in the simulation costs one counter.
## All durations use the match clock, including while the camera is offscreen.
# Local X of the muzzle face from the grip. Shared with the mesh baker
# and both pose shaders. A change of kit changes its socket immediately.
const BARREL=[.952,1.064,.758,.611,1.023,1.155,.688,1.116]
const FIELD=96.
# A clear view can extend past the weapon's limit. Movement and pressure
# shorten the engagement envelope without changing observation or accuracy.
const SIGHT_RATIO=.90
const REACH=[150.,158.,112.,94.,144.,183.,90.,176.,0.]
# Independent calibration distances for the long-range hit curve.
const ACCURACY_SCALE=[168.,176.,124.,104.,160.,204.,100.,196.,0.]
const TRAIN=[1,1,1,8,5,16,7,10,0]
const CYCLE=[6,17,5,16,14,19,13,21,0]
const JITTER=[1,2,1,1,1,1,1,1,0]
const CAPACITY=[8,5,15,32,20,50,30,100,0]
const REFILL=[21,31,18,28,33,47,26,57,0]
# Burst timing in 1/300 s units. Resolve each round on its own 100 ms
# simulation step, then interpolate within that step for audio and poses.
# Starting the MG half a step in leaves the opening shot interruptible.
const PERIOD=[0,0,0,36,45,15,30,40,0]
const TICK=30

static func effective_reach(m,weapon_limit:float=-1.)->float:
	var limit=REACH[m.kit] if weapon_limit<.0 else weapon_limit
	return minf(limit,Mind.radius(m)*SIGHT_RATIO)

static func build_id(m)->int:
	return ((m.identity/Roster.BLOCK)*29+m.number*17+11)%97

static func width(id:int)->float:
	return 1.14+float(id%11-5)*.009

static func height(id:int)->float:
	return 1.14+float(id%9-4)*.009

static func phase(kit:int,step:int)->int:
	return (15 if kit==Roster.SUPPORT else 0)+maxi(0,step-1)*PERIOD[kit]

static func interval(kit:int,step:int)->int:
	if not PERIOD[kit]:return 1
	@warning_ignore("integer_division")
	return phase(kit,step+1)/TICK-phase(kit,step)/TICK

static func delay(kit:int,step:int)->float:
	return float(phase(kit,step)%TICK)/300.

static func description(kit:int,tick_length:float)->String:
	if PERIOD[kit]:
		return "%d 发点射 · %d 发/分"%[TRAIN[kit],roundi(18000./PERIOD[kit])]
	return ("拉栓" if kit==Roster.LONG else "半自动")+" · %.1f 秒/发"%(CYCLE[kit]*tick_length)

# Fractional loss of control as a burst continues, strongest on the
# fast open-bolt weapons. Also drives the visible cone of misses.
const RISE=[.0,.0,.0,.19,.25,.39,.35,.23,.0]
static func climb(m)->float:
	return RISE[m.kit]*clampf(float(m.series_step-1)/maxi(1,TRAIN[m.kit]-1),.0,1.)

static func rate(kit:int,tick_length:float)->float:
	# Nominal, averaged over a complete uninterrupted animation cycle.
	return TRAIN[kit]/(CYCLE[kit]*tick_length) if CYCLE[kit] else .0

static func equip(m,kit:int):
	m.kit=kit
	m.bolt=-1
	m.bolt_tick=-1
	m.ammo=CAPACITY[kit]
	m.refill_left=0
	m.refilling=false

static func spend(m):
	assert(m.ammo>0 and m.refill_left==0)
	m.ammo-=1
	if m.kit==Roster.LONG:
		m.bolt=0 if m.ammo>0 else -1
		m.bolt_tick=m.fired
	if m.ammo==0:
		m.sequence_left=0
		m.refill_left=REFILL[m.kit]

# The bolt, sound markers and chamber share the same clock. A real
# interruption freezes it. A lost target or frame-rate change does not.
static func cycle_bolt(s,m,active:bool):
	if not active or m.bolt_tick==s.tick:return
	m.bolt_tick=s.tick
	m.bolt+=1
	if m.bolt==4 or m.bolt==9:
		s.events.append(["cycle",m.at,m.identity,s.tick,m.bolt==9])
	if m.bolt>=13:m.bolt=-1

static func can_refill(m,t:int)->bool:
	return not m.lost and m.wounded<=.0 and m.down<=.01 and not m.on_bed and not m.vault and m.spread_until<=t and not m.avoiding() and not m.helping and not m.yielding and m.hand==0 and m.job==0 and m.work_pose<.1 and m.brace<.1 and m.stagger_until<=t and m.hit_tick+6<=t

static func advance(m,t:int,events=null):
	# Only tick after the final event. Keep partial progress through higher
	# priority actions. Releasing a target or changing camera never refills.
	m.refilling=false
	if m.refill_left<=0 or not can_refill(m,t):return
	m.refill_left-=1
	# The two audible stages freeze with the hands through interruptions.
	if events!=null and (m.refill_left==REFILL[m.kit]-4 or m.refill_left==4):
		events.append(["reload",m.at,m.identity,t,m.kit,m.refill_left==4])
	if m.refill_left==0:
		m.ammo=CAPACITY[m.kit]
	else:
		m.refilling=true

static func progress(m)->float:
	return 1.-float(m.refill_left)/REFILL[m.kit] if m.refill_left>0 else .0
