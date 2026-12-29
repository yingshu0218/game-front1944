extends RefCounted
## There are separate voices for the foreground and for the surrounding field.
## Events, never a looping audio timeline, determine the start of every sound.
const Acoustics=preload("res://src/battle_acoustics.gd")
const MORTAR=preload("res://assets/foley/mortar.wav")
const GRAVEL=preload("res://assets/foley/gravel.wav")
var field=Acoustics.new()
var arrivals=[]
var last_return=-10.
var last_shower=-10.
const Gear=preload("res://src/gear.gd")
const CLIP=preload("res://assets/foley/enbloc.wav")
const Materials=preload("res://src/grenades.gd")
const Roster=preload("res://src/roster.gd")
const ROOT="res://assets/foley/"
const PAN=[-.84,-.63,-.42,-.21,.0,.21,.42,.63,.84]
const FORE=12
const VOICES=44
const RETURNS=8
const MIX="Field_Combat"
const OUTPUT_CEILING=-2.
const COMBAT_TRIM=-1.1
# Never spend the last impact or flyby slots on background rifles.
# The same limits apply to Godot and Web Audio.
const DETAILS=VOICES+RETURNS
const NEAR_MISS=DETAILS+11
const HEAVY=NEAR_MISS+4
const TOTAL=HEAVY+9
const FIRST=[0,FORE,VOICES,DETAILS,NEAR_MISS,HEAVY]
const LIMIT=[FORE,VOICES,DETAILS,NEAR_MISS,HEAVY,TOTAL]
const PRESSURE=preload("res://assets/foley/film_press.wav")
const TAILS=[preload("res://assets/foley/film_tail0.wav"),preload("res://assets/foley/film_tail1.wav")]
const THUNDER=[preload("res://assets/foley/steel0.wav"),preload("res://assets/foley/steel1.wav")]
const BURST=preload("res://assets/foley/bloom.wav")
const ECHO=preload("res://assets/foley/valley.wav")
const PASSES=[preload("res://assets/foley/pass0.wav"),preload("res://assets/foley/pass1.wav")]
const CHIPS=[preload("res://assets/foley/chip0.wav"),preload("res://assets/foley/chip1.wav")]
const WOOD=preload("res://assets/foley/wood.wav")
const BRUSH=preload("res://assets/foley/brush.wav")
const DETONATION=[preload("res://assets/foley/grenade0.wav"),preload("res://assets/foley/grenade1.wav")]
const CLINK=preload("res://assets/foley/clink.wav")
const THROW=preload("res://assets/rustle.wav")
const Landing=preload("res://src/shot_landing.gd")
const FABRIC=[preload("res://assets/foley/fabric0.wav"),preload("res://assets/foley/fabric1.wav")]
var last_fabric=-10.
var last_pass=-10
var last_chip=-10
var armor_counts=[0,0,0]
var bank=[]
var distant=[]
var accents=[]
var loading=[]
var falls=[]
var channels=[]
var bus_names=[]
var cursor=FIRST.duplicate()
var web=null
var presentation_clock=.0
var clock_rate=1.
var onset=.0
var muted=false
var pending=[]
var last_tail=-10
var last_weight=-10
var blast_at=-10.
var pressure=.0
var combat_bus:int
var muffler:AudioEffectLowPassFilter
var mix_paused=false
var followed_pulses=0
var heard_cycles=0
var heard_falls=0
var last_front=null
var last_pulse=-1
var facades=[]
var variations={}
var far_voice={}
# Per-shot trims compensate for the different transient densities.
const LOUDNESS=[.4,1.,-1.4,-1.1,-1.3,-4.4,-1.4,-2.]
const TAKES=[5,5,4,6,5,7,6,5]

# A compressor does not catch the first few samples of a volley. Limit
# after the UI, environment, reflections and weapon buses meet. On reload
# leave the existing output chain intact.
static func protect_output():
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0,i) is AudioEffectHardLimiter:return
	var ceiling=AudioEffectHardLimiter.new()
	ceiling.ceiling_db=OUTPUT_CEILING
	ceiling.release=.12
	AudioServer.add_bus_effect(0,ceiling)

func combat_clips():
	var clips=[MORTAR,GRAVEL,Acoustics.TREAD,Acoustics.DIVE,WOOD,BRUSH,PRESSURE,BURST,ECHO,CLIP,CLINK,THROW]+PASSES+TAILS+THUNDER+CHIPS+DETONATION+FABRIC+accents+falls
	for k in 8:clips.append_array(bank[k]+distant[k]+loading[k])
	return clips

# Only static code packaged with the game is evaluated. If browser audio
# is unavailable, keep the ordinary Godot mixer and its peak protection.
func prepare_web():
	if not OS.has_feature("web"):return
	var clips=combat_clips()
	for clip in clips:
		if clip.stereo or clip.format!=AudioStreamWAV.FORMAT_16_BITS:return
	web=JavaScriptBridge.get_interface("West1944Combat")
	if web==null:
		var source=FileAccess.get_file_as_string("res://src/combat_audio.js")
		if source.is_empty() or not JavaScriptBridge.eval(source,true):return
		web=JavaScriptBridge.get_interface("West1944Combat")
	if web==null:return
	for clip in clips:
		web.put(clip.resource_path,Marshalls.raw_to_base64(clip.data),clip.mix_rate)

func mute(value:bool):
	muted=value
	if muted:
		pending.clear()
		arrivals.clear()
		field.silence()
		pressure=.0
		recover(.0)
	if web!=null:web.mute(value)

func close():
	if web!=null:
		web.close()
		web=null

func sync_clock(clock:float,rate:float):
	presentation_clock=clock
	clock_rate=rate

func setup(parent):
	protect_output()
	for k in 8:
		var set0=[]
		for j in TAKES[k]:set0.append(load(ROOT+"report_%d_%d.wav"%[k,j]))
		bank.append(set0)
		distant.append([load(ROOT+"far_%d.wav"%k),load(ROOT+"far_%d_b.wav"%k)])
		loading.append([load(ROOT+"load_%d_0.wav"%k),load(ROOT+"load_%d_1.wav"%k)])
	for j in 2:
		accents.append(load(ROOT+"accent_%d.wav"%j))
		falls.append(load(ROOT+"fall_%d.wav"%j))
	# Only the positional mix ducks after a nearby blast. Menu clicks,
	# weather and music are outside this bus. Reuse it on scene reload.
	combat_bus=AudioServer.get_bus_index(MIX)
	if combat_bus<0:
		combat_bus=AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(combat_bus,MIX)
		var dynamics=AudioEffectCompressor.new()
		dynamics.threshold=-10.5
		dynamics.ratio=3.
		dynamics.attack_us=1150.
		dynamics.release_ms=128.
		dynamics.gain=0.
		AudioServer.add_bus_effect(combat_bus,dynamics)
		AudioServer.add_bus_effect(combat_bus,AudioEffectLowPassFilter.new())
	muffler=AudioServer.get_bus_effect(combat_bus,1)
	prepare_web()
	muffler.resonance=.3
	recover(.0)
	if web!=null:return
	field.install(parent)
	for i in PAN.size():
		var label="Field_%d"%i
		bus_names.append(label)
		if AudioServer.get_bus_index(label)>=0:continue
		var b=AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(b,label)
		AudioServer.set_bus_send(b,MIX)
		var pan=AudioEffectPanner.new()
		pan.pan=PAN[i]
		AudioServer.add_bus_effect(b,pan)
	for i in TOTAL:
		var voice=AudioStreamPlayer.new()
		voice.playback_type=AudioServer.PLAYBACK_TYPE_STREAM
		parent.add_child(voice)
		channels.append(voice)

# Evaluate only the few reports that can make an audible return.
# Use each house's rotated footprint, also for the ends of the street.
func set_site(s):
	facades=s.sight.hulls if s.scenario==s.VILLAGE else []
	field.set_site(s,facades)

func near_wall(point:Vector2)->bool:
	for house in facades:
		if point.distance_squared_to(house.center)>(house.radius+8.)**2:continue
		var half=Vector2(house.local.size.x,house.local.size.z)*.5
		var outside=(point-house.center).rotated(-house.angle).abs()-half
		if outside.max(Vector2.ZERO).length_squared()<64.:return true
	return false

func stop():
	field.reset()
	arrivals.clear()
	last_return=-10.
	last_shower=-10.
	if web!=null:web.reset()
	facades=[]
	presentation_clock=.0
	onset=.0
	for voice in channels:voice.stop()
	cursor=FIRST.duplicate()
	pending.clear()
	last_tail=-10
	last_weight=-10
	blast_at=-10.
	pressure=.0
	recover(.0)
	variations.clear()
	far_voice.clear()
	armor_counts=[0,0,0]
	last_pass=-10
	last_chip=-10
	last_fabric=-10.
	followed_pulses=0
	heard_cycles=0
	heard_falls=0
	last_front=null
	last_pulse=-1
	pause(false)

func pause(held):
	if held==mix_paused:return
	mix_paused=held
	if web!=null:web.pause(held)
	elif field.transmission:field.transmission.stream_paused=held
	for c in channels:c.stream_paused=held

# Do not replace a live waveform with a new attack. Find a finished
# player in this pool first. A full layer drops the extra effect, leaving
# ongoing reports (especially the followed gun) and their decays intact.
func free_voice(layer:int):
	var slot=cursor[layer]
	for i in LIMIT[layer]-FIRST[layer]:
		var c=channels[slot]
		slot+=1
		if slot==LIMIT[layer]:slot=FIRST[layer]
		if c.playing or c.stream_paused:continue
		cursor[layer]=slot
		return c
	return null

func emit(fore,clip,volume,pitch,pan,reflection=false,gun=-1,period=.0,step=0):
	if mix_paused or muted:return null
	var layer=2 if reflection else (0 if fore else 1)
	if clip in [BURST,MORTAR,GRAVEL,Acoustics.DIVE] or clip in DETONATION:layer=5
	elif layer==1:
		if clip in PASSES:layer=4
		elif clip==WOOD or clip==BRUSH or clip in CHIPS or clip in FABRIC or clip in falls or clip in accents or clip==CLINK or clip==THROW:layer=3
	if web!=null:
		var ok=web.play(layer,LIMIT[layer]-FIRST[layer],clip.resource_path,db_to_linear(volume),pitch,pan,onset,gun,period,step)
		return clip if ok else null
	var c=free_voice(layer)
	if c==null:return null
	c.stream=clip
	c.pitch_scale=pitch
	c.volume_db=volume
	c.bus=bus_names[clampi(4+roundi(4.*pan),0,8)]
	c.play()
	return c

func recover(amount:float):
	if web!=null:web.filter(db_to_linear(COMBAT_TRIM-4.8*amount),18500.*pow(.085,amount))
	if muffler==null:return
	muffler.cutoff_hz=19000.*pow(.085,amount)
	AudioServer.set_bus_volume_db(combat_bus,COMBAT_TRIM-4.8*amount)
	AudioServer.set_bus_effect_enabled(combat_bus,1,amount>.001)

# Use the same interpolated battle clock as the visual flight and the
# passing crack. Don't advance delayed sound in wall time while paused.
func advance(clock:float,enabled:bool):
	if not enabled:
		pending.clear()
		arrivals.clear()
		if pressure>.0:
			pressure=.0
			recover(.0)
		return
	if mix_paused:return
	while not arrivals.is_empty() and arrivals[0][0]<=clock:
		var sound=arrivals.pop_front()
		if clock-sound[0]<.35:emit(sound[1],sound[2],sound[3],sound[4],sound[5],sound[6])
	if pressure>.0:
		var age=clock-blast_at
		recover(pressure*smoothstep(.045,.128,age)*(1.-smoothstep(.18,1.23,age)))
		if age>=1.23:pressure=.0
	var i=0
	while i<pending.size():
		var echo=pending[i]
		if clock<echo[0]:
			i+=1
			continue
		pending.remove_at(i)
		if clock-echo[0]<.35:voice_report(echo[1],echo[2],echo[3],echo[4],echo[5],echo[6])

# Delayed cues live in the battle clock on both backends. Web Audio
# receives one timestamp and schedules the attack on its audio thread.
func at_time(stamp:float,fore:bool,clip,db:float,pitch:float,pan:float,tail=false):
	var delay=stamp-presentation_clock
	if delay<-.35:return
	if web!=null:
		var was=onset
		onset=maxf(.0,delay/clock_rate)
		emit(fore,clip,db,pitch,pan,tail)
		onset=was
	elif delay<=.001:
		emit(fore,clip,db,pitch,pan,tail)
	elif arrivals.size()<64:
		var i=arrivals.size()
		while i>0 and arrivals[i-1][0]>stamp:i-=1
		arrivals.insert(i,[stamp,fore,clip,db,pitch,pan,tail])

func concussion(when:float,d:float,radius:float,screened:bool):
	var strength=(1.-smoothstep(2.,radius,d))*(.45 if screened else 1.)
	if strength<=.0:return
	pressure=maxf(strength,pressure*(1.-smoothstep(.18,1.23,when-blast_at)))
	blast_at=when

func explosion(view,e,heavy:bool):
	var offset=e[1]-Acoustics.position(view)
	var d=offset.length()
	if d>370.:return
	var pan=clampf(offset.rotated(view.yaw).x/maxf(7.,d),-1.,1.)
	var stamp=(e[6]*.1 if e.size()>6 else presentation_clock)+Acoustics.travel(d)
	var screened=field.blocked(e[1])
	var shell=heavy and e[2]
	var material=e[8] if heavy and e.size()>8 else (e[7] if not heavy and e.size()>7 else -1)
	var solid=material in [Acoustics.Surface.TIMBER,Acoustics.Surface.MASONRY]
	var far=smoothstep(26.,136.,d)
	var pitch=(.89 if shell else 1.04) if heavy else (.95+.021*(e[6]%5))
	var loss=11.7*log(1.+d/14.)/log(10.)+.037*maxf(.0,d-120.)
	var power=(-1.1 if heavy else -3.3)-loss-(5. if screened else .0)
	var direct=BURST if heavy else DETONATION[e[3]]
	if d<156.:
		at_time(stamp,true,direct,power-8.*far,pitch*(.84 if screened else 1.),pan)
	# The low, diffuse return reaches the listener after the initial crack.
	if stamp-last_return>.18 or d<32.:
		at_time(stamp+.065+.067*far,false,ECHO,power+lerpf(-7.,1.,far),pitch*(.88 if heavy else 1.38),-.48*pan,true)
		last_return=stamp
	if d<38. and stamp-last_shower>.23:
		var debris=GRAVEL if solid else CHIPS[0]
		at_time(stamp+.14,false,debris,power-(5. if solid else 8.),.87 if solid else .66,pan*.81)
		if heavy:at_time(stamp+.35,false,GRAVEL,power-(9. if solid else 14.),.81 if solid else .65,-pan*.65)
		last_shower=stamp
	concussion(stamp,d,29. if heavy else 17.,screened)

func armor_mix(view,e):
	if e[0]=="tank_bloom":
		armor_counts[2]+=1
		explosion(view,e,true)
		return
	var origin=e[8] if e.size()>8 and e[8] is Vector2 else e[1]
	var offset=origin-Acoustics.position(view)
	var d=offset.length()
	var machine=e[7]=="mount"
	if d>(186. if machine else 369.):return
	var pan=clampf(offset.rotated(view.yaw).x/maxf(7.,d),-1.,1.)
	var stamp=(e[6]-1)*.1+Acoustics.travel(d)
	var screened=field.blocked(origin)
	var loss=12.7*log(1.+d/13.)/log(10.)+.041*maxf(.0,d-125.)+(5.4 if screened else .0)
	if machine:
		var kit=7 if e[3]==0 else 5
		var takes=bank[kit]
		var clip=takes[armor_counts[1]%takes.size()] if d<39. and not screened else distant[kit][armor_counts[1]%2]
		armor_counts[1]+=1
		at_time(stamp,d<10.,clip,-7.4-loss,.87+.013*((e[6]*7)%9),pan)
		return
	armor_counts[0]+=1
	var tube=e[7]=="mortar"
	var shot=MORTAR if tube else THUNDER[e[3]]
	var pitch=(1.03 if tube else .94)+.012*((e[6]+e[3])%6)
	var volume=(-3.9 if tube else -1.25)-loss
	var distance=smoothstep(19.,140.,d)
	if d<181.:
		at_time(stamp,d<12.,shot,volume-7.*distance,pitch*(.81 if screened else 1.),pan)
	if not tube and d<22.:
		at_time(stamp+.009,false,PRESSURE,volume-6.,.73,pan*.68)
	at_time(stamp+.064,false,TAILS[1] if tube else ECHO,volume+lerpf(-8.,-1.,distance),pitch*(.87 if tube else 1.09),pan*.6,true)

# The flight clock triggers the sonic pass and the surface sound separately.
# A single close impact cannot silence all passing rounds in the same tick.
func flyby(view,clock,path,near):
	if clock-last_pass<.15:return
	var ear=view.listener() if view.has_method("listener") else view.point(view.focus,1.)
	var axis=Vector2(near.x-ear.x,near.z-ear.z).rotated(view.yaw)
	var lateral=Vector2(path.end.x-path.muzzle.x,path.end.z-path.muzzle.z).rotated(view.yaw).normalized().x
	var pan=clampf(axis.x*.78+lateral*.32,-1.,1.)
	var gap=near.distance_to(ear)
	var gain=-6.7-11.5*smoothstep(.15,2.5,gap)
	emit(false,PASSES[path.seed_value&1],gain,.92+.027*(path.seed_value%8),pan)
	last_pass=clock

func strike(view,clock,path):
	var delta=Vector2(path.end.x,path.end.z)-Acoustics.position(view)
	var gap=delta.length()
	if gap>minf(18.,view.zoom*.49+4.):return
	var side=clampf(delta.rotated(view.yaw).x/maxf(2.4,gap),-1.,1.)
	if path.surface==Landing.ACTOR:
		if clock-last_fabric>=.045:
			emit(false,FABRIC[path.seed_value&1],-9.5-.84*gap,.91+.023*((path.seed_value>>5)&7),side)
			last_fabric=clock
		return
	if clock-last_chip<.064:return
	var hard=path.material in [Materials.STONE,Materials.HOUSE]
	var pitch=[.84,1.02,.88,.94,.94][path.material]+.019*(path.seed_value%10)
	var gain=-8.6 if hard else (-14.5 if path.material==Materials.LEAVES else -10.3)
	var surface=CHIPS[int(hard)]
	if path.material==Materials.TIMBER:surface=WOOD
	elif path.material==Materials.LEAVES:surface=BRUSH
	emit(false,surface,gain-.76*gap,pitch,side)
	if hard and gap<7. and clock-last_shower>.48 and path.seed_value%3==0:
		at_time(clock+.062,false,GRAVEL,-16.-gap,1.14+.037*(path.seed_value%6),side*.85)
		last_shower=clock
	last_chip=clock

func thrown_sound(view,e):
	var offset=e[1]-Acoustics.position(view)
	var d=offset.length()
	var pan=offset.rotated(view.yaw).x/maxf(5.,maxf(view.zoom*.5,d))
	if e[0]=="blast":
		explosion(view,e,false)
	elif e[0]=="bounce" and d<32.:
		emit(false,CLINK if e[3] else CHIPS[0],-12.-.38*d,1.08 if e[3] else .72,pan)
	elif e[0]=="toss" and d<19.:
		emit(false,THROW,-10.-d*.65,1.23,pan)

func render(view,sim,enabled):
	if not enabled or muted or mix_paused:return
	field.listen(view)
	field.track(self,sim)
	if sim.events.is_empty():return
	# A delayed frame can contain more than one simulation step. Use the
	# first tick of the batch as the origin so even overdue MG rounds
	# retain their 50 ms spacing instead of collapsing into one attack.
	if web!=null:
		for shot in sim.events:
			if shot[0]=="shot":presentation_clock=minf(presentation_clock,(shot[6]-1)*.1)
	var room=[]
	var follow=view.actor if view.zoom<16. else null
	var focus=field.ear
	for e in sim.events:
		var kind=e[0]
		if kind=="tank_bloom" or (kind=="vehicle_shot" and e.size()>7):
			armor_mix(view,e)
			continue
		if kind in ["toss","bounce","blast"]:
			thrown_sound(view,e)
			continue
		if kind not in ["shot","cycle","drop","reload"]:continue
		var tag=e[9] if kind=="shot" else e[2]
		var front=follow!=null and sim.contact_system.actors.get(tag)==follow
		var offset=e[1]-focus
		var gap=offset.length()
		# Keep distant reports audible from the receiving end too. A
		# far-off fight elsewhere still leaves the local voices free.
		if not front and gap>minf(241.,view.zoom+140.):
			if kind!="shot" or e[2].distance_squared_to(focus)>22.*22.:continue
		var pan=0. if front else offset.rotated(view.yaw).x/maxf(5.,maxf(view.zoom*.55,gap))
		if kind=="reload":
			if front or gap<9.:
				emit(front,loading[e[4]][int(e[5])],-10. if front else -20.-gap,.982+.009*(tag%5),pan)
		elif kind=="cycle":
			if not front and gap>6.:continue
			emit(front,accents[int(e[4])],-7. if front else -18.-gap,.98+.009*(tag%5),pan)
			heard_cycles+=1
		elif kind=="drop":
			if front or gap<25.:
				var weight=e[5].strength if e.size()>5 else 1.
				var pitch=1.12-.17*weight+.014*(tag%6)
				emit(front,falls[e[4]],(-7.5 if front else -13.-gap*.36)-11.*(1.-weight),pitch,pan)
				heard_falls+=1
		elif front:
			schedule(e,.0,.0,true,.0)
		else:
			room.append([gap,e,pan])
	if room.is_empty():return
	# Give distinct voices a turn before adding another rifle on the same
	# side. A paired MG event uses the same slot as its first round.
	room.sort_custom(func(a,b):return a[0]<b[0])
	var sides=[0,0]
	var limit=2
	var level=-12.7 if follow!=null else lerpf(-9.7,-5.1,field.overhead)
	var chosen={}
	var kinds=[{},{}]
	for pass_id in 2:
		for item in room:
			var side=int(item[2]>.0)
			var e=item[1]
			var id=e[9]
			if chosen.has(id) or sides[side]>=limit:continue
			if pass_id==0 and kinds[side].has(e[7]):continue
			chosen[id]=level-2.35*sides[side]
			kinds[side][e[7]]=true
			sides[side]+=1
	for item in room:
		var shot=item[1]
		if chosen.has(shot[9]):schedule(shot,item[0],item[2],false,chosen[shot[9]])

func schedule(e,gap,pan,front,level):
	var delay=Gear.delay(e[7],e[8])
	# Use the same sub-tick as the visible round. Stagger semi-automatic
	# reports instead of triggering an entire line on a single sample.
	if Gear.PERIOD[e[7]]==0 and e.size()>12 and e[12]!=null and e[12].lead>.0:
		delay=clampf(.1-e[12].lead,.0,.09)
	# Capture the acoustic path when the shot occurs. A camera cut
	# before a delayed arrival cannot open or close a wall retroactively.
	var screened=not front and field.blocked(e[1])
	delay+=Acoustics.travel(gap)+(.017 if screened else .0)
	if web!=null:
		# Submit the full event now. The audio clock separates even two
		# rounds arriving in one frame, independently of the frame rate.
		onset=maxf(.0,((e[6]-1)*.1+delay-presentation_clock)/clock_rate)
		voice_report(e,gap,pan,front,level,screened)
		onset=.0
		return
	if delay<=.0:
		voice_report(e,gap,pan,front,level,screened)
		return
	# A tick spans [(tick-1)*STEP, tick*STEP] on the interpolated clock.
	if pending.size()>=72:
		for i in pending.size():
			if not pending[i][4]:
				pending.remove_at(i)
				break
	pending.append([(e[6]-1)*.1+delay,e,gap,pan,front,level,screened])

func voice_report(e,gap,pan,front,level,screened):
	var voice=play_report(e,gap,pan,front,level,screened)
	if front:
		last_front=voice
		last_pulse=e[6]
		followed_pulses+=1
	# Empty-clip flag is a snapshot. A delayed sound must not poll
	# today's magazine for an event from an earlier simulation step.
	if e[7]==Roster.SEMI and e.size()>13 and e[13] and gap<13.:
		emit(front,CLIP,-6.5 if front else -12.-gap,.995+.003*(e[9]%4),pan)

func play_report(event,gap,pan,front,level,screened=false):
	var k=event[7]
	var tag=event[9]
	# Per-actor and per-costume, so even a costume change is safe.
	var key=tag*8+k
	var n=bank[k].size()
	var number=variations.get(key,tag%n)
	var idx=number%n
	var remote=distant[k][number%2]
	variations[key]=number+1
	# Keep the tone of a particular gun steady through a burst. Other
	# weapons in the same volley retain slightly different tuning.
	var pitch=1.+.005*((tag*5+k*7)%9-4)+.003*((event[6]+idx*3)%5-2)
	var loss=11.6*log(1.+gap/13.)/log(10.)+.041*maxf(.0,gap-101.)
	var vol=(-3.25 if front else level-loss)+LOUDNESS[k]
	if screened:
		vol-=6.3
		pan*=.72
		pitch*=.923
	# Let the first strong report carry the low end without multiplying it
	# by every member of a volley. Reflections have dedicated voices.
	# Accentuate the opening crack only. The old pulse every few ticks
	# produced a second rhythm on top of the MG action.
	var automatic=Gear.PERIOD[k]>0
	var opening=not automatic or event[8]==1
	if automatic:vol+=1.15 if opening else -.35
	if opening and not screened and gap<15. and event[6]-last_weight>=2:
		var small=k in [Roster.COMPACT,Roster.US_COMPACT]
		emit(false,PRESSURE,vol-(15. if small else 9.6)-gap*.24,pitch*(1.24 if small else .95),pan*.68)
		last_weight=event[6]
	if opening and gap<116. and event[6]-last_tail>=3:
		var stone=near_wall(event[1]) or field.reflection!=Vector2.ZERO
		var trim=(8.7 if stone else 10.6)+(2. if screened else .0)
		var return_pan=clampf(-.75*pan+(.42 if tag&1 else -.42),-1.,1.)
		if field.reflection!=Vector2.ZERO:return_pan=field.pan(field.reflection,2.)
		emit(false,TAILS[int(stone)],vol-trim-gap*.018,pitch+.024*(tag%5-2),return_pan,true)
		last_tail=event[6]
	# Select one perspective per shot. Blending two phase-related cracks
	# used to double the voice cost and comb-filter the middle distance.
	# Hysteresis stops a stationary shooter from alternating between
	# the close and distant microphones on successive rounds.
	var cut=32.+float(tag%5-2)
	var far=gap>=cut
	if far_voice.has(key):far=gap>cut+(-3. if far_voice[key] else 3.)
	far_voice[key]=far
	var clip=remote if far or screened else bank[k][idx]
	if web!=null and automatic:
		var period=Gear.PERIOD[k]/(300.*clock_rate)
		return emit(front,clip,vol,pitch,pan,false,key,period,event[8])
	return emit(front,clip,vol,pitch,pan)
