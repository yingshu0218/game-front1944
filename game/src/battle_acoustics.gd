extends RefCounted
## Listener-only acoustics. Clock, geometry and existing sounds are inputs.
## None of these values are sent to perception, orders or shot resolution.
const SPEED=343.
const Surface=preload("res://src/smoke_field.gd").Surface
const TREAD=preload("res://assets/foley/tread.wav")
const DIVE=preload("res://assets/foley/dive.wav")
const TRANSIT_BUS="Field_Tracks"

var sight
var houses=[]
var ear=Vector2.ZERO
var angle=.0
var overhead=.0
var reflection=Vector2.ZERO
var reflected_at=Vector2.INF
var last_clock=-1.
var heard={}
var transmission:AudioStreamPlayer
var steering:AudioEffectPanner
var gain=.0
var tone=1.
var side=.0

func install(parent):
	# The engine runs on a dedicated continuous voice. Never interrupt a
	# shot to start a motor and never restart a sample on a camera change.
	var bus=AudioServer.get_bus_index(TRANSIT_BUS)
	if bus<0:
		bus=AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(bus,TRANSIT_BUS)
		AudioServer.set_bus_send(bus,"Field_Combat")
		AudioServer.add_bus_effect(bus,AudioEffectPanner.new())
	steering=AudioServer.get_bus_effect(bus,0)
	var loop=TREAD.duplicate()
	loop.loop_mode=AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin=0
	loop.loop_end=loop.data.size()/2
	transmission=AudioStreamPlayer.new()
	transmission.stream=loop
	transmission.playback_type=AudioServer.PLAYBACK_TYPE_STREAM
	transmission.bus=TRANSIT_BUS
	transmission.volume_db=-80.
	parent.add_child(transmission)

func reset():
	heard.clear()
	sight=null
	houses=[]
	reflected_at=Vector2.INF
	reflection=Vector2.ZERO
	last_clock=-1.
	silence()

func silence():
	gain=.0
	tone=1.
	side=.0
	if is_instance_valid(transmission):transmission.stop()

func set_site(s,facades):
	sight=s.sight
	houses=facades
	reflected_at=Vector2.INF
	reflection=Vector2.ZERO

static func position(view)->Vector2:
	if not view is Object or not view.has_method("listener"):return view.focus
	var p=view.listener()
	return Vector2(p.x,p.z)

static func travel(distance:float)->float:
	# Nearby onsets stay frame synchronous. Beyond that the report
	# follows the flash. Only time of arrival changes with distance.
	return .0 if distance<3. else minf(distance/SPEED,1.12)

func blocked(point:Vector2)->bool:
	return sight!=null and ear.distance_squared_to(point)>2.25 and not sight.clear(ear,point)

func pan(offset:Vector2,span:float)->float:
	return clampf(offset.rotated(angle).x/maxf(span,offset.length()),-1.,1.)

func listen(view):
	ear=position(view)
	angle=view.yaw
	overhead=smoothstep(13.,112.,view.zoom)
	# Only refresh the nearest reflector when the listener moves.
	# The wall bearing stays in world coordinates when the camera turns.
	if reflected_at.is_finite() and ear.distance_squared_to(reflected_at)<.36:return
	reflected_at=ear
	reflection=Vector2.ZERO
	var best=15.*15.
	for h in houses:
		if h.center.distance_squared_to(ear)>(h.radius+15.)**2:continue
		var half=Vector2(h.local.size.x,h.local.size.z)*.5
		var local=(ear-h.center).rotated(-h.angle)
		var delta=local.clamp(-half,half)-local
		var d=delta.length_squared()
		if d<best and d>.02:
			reflection=delta.rotated(h.angle)
			best=d

func engine(web,dt:float,armor):
	var closest=null
	var gap=62.
	for v in armor:
		if v.hp<=.0:continue
		var d=v.at.distance_to(ear)
		if d<gap:
			gap=d
			closest=v
	var amp=.0
	var pitch=.76
	var bearing=side
	if closest:
		var moving=smoothstep(.03,3.8,closest.speed)
		pitch=.57+.60*moving
		bearing=pan(closest.at-ear,5.)
		var level=-21.+14.5*moving-.35*gap-8.*overhead
		if blocked(closest.at):
			bearing*=.64
			level-=5.2
		amp=db_to_linear(level)*(1.-smoothstep(38.,62.,gap))
	if amp==.0 and gain==.0:return
	var blend=1.-exp(-dt*7.5)
	gain=lerpf(gain,amp,blend)
	tone=lerpf(tone,pitch,blend)
	side=lerpf(side,bearing,blend)
	if amp==.0 and gain<.0009:gain=.0
	if web!=null:
		web.engine(TREAD.resource_path,gain,tone,side)
	elif transmission:
		transmission.volume_linear=gain
		transmission.pitch_scale=tone
		steering.pan=side*.82
		if gain==.0:transmission.stop()
		elif not transmission.playing:transmission.play()

func track(mix,sim):
	var dt=clampf(mix.presentation_clock-last_clock,.0,.1)
	if dt==.0:return
	last_clock=mix.presentation_clock
	if not sim.get("support"):return
	engine(mix.web,dt/mix.clock_rate,sim.support.armor)
	# Listen only to an actual descending projectile still in flight.
	# A destroyed round, or a distant launch alone, cannot trigger this.
	for id in heard.keys():
		if heard[id]<sim.tick:heard.erase(id)
	for r in sim.support.rounds:
		if r.kind!=sim.support.MORTAR:continue
		var id=r.get_instance_id()
		var eta=(r.born+r.duration-1)*.1-mix.presentation_clock
		if heard.has(id) or eta<=.04 or eta>.68*mix.clock_rate:continue
		var offset=Vector2(r.pos.x,r.pos.z)-ear
		var d=offset.length()
		if d>=42.:continue
		heard[id]=r.born+r.duration+1
		var rate=clampf(.645*mix.clock_rate/eta,.87,1.42)
		mix.emit(false,DIVE,-6.-.31*d-4.*overhead,rate,pan(offset,12.))
