extends RefCounted
const Roster=preload("res://src/roster.gd")
## Game-only timing. Each event in the simulation costs one counter.
## All durations use the match clock, including while the camera is offscreen.
# Effective in-game firing limits in roster order. A weapon retains its
# reach when its owner changes squads or operates independently.
const FIELD=96.
const REACH=[168.,176.,124.,104.,160.,204.,100.,196.,0.]
const TRAIN=[1,1,1,10,5,16,8,13,0]
const CYCLE=[6,17,8,15,13,19,14,18,0]
const JITTER=[1,2,1,1,1,1,1,1,0]
const BEATS=[[1],[1],[1],[1,1,1,1,2],[2],[1],[1,2],[1,1,2],[]]
const CAPACITY=[9,6,14,27,18,46,23,36,0]
const REFILL=[21,26,18,28,31,43,24,38,0]

static func interval(kit:int,step:int)->int:
	var rhythm=BEATS[kit]
	return rhythm[(step-1)%rhythm.size()] if not rhythm.is_empty() else 0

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

static func advance(m,t:int):
	# Only tick after the final event. Keep partial progress through higher
	# priority actions. Releasing a target or changing camera never refills.
	m.refilling=false
	if m.refill_left<=0 or not can_refill(m,t):return
	m.refill_left-=1
	if m.refill_left==0:
		m.ammo=CAPACITY[m.kit]
	else:
		m.refilling=true

static func progress(m)->float:
	return 1.-float(m.refill_left)/REFILL[m.kit] if m.refill_left>0 else .0
