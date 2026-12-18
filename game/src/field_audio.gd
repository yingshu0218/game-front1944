extends RefCounted
## There are separate voices for the foreground and for the surrounding field.
## Events, never a looping audio timeline, determine the start of every sound.
const Materials=preload("res://src/grenades.gd")
const Roster=preload("res://src/roster.gd")
const ROOT="res://assets/foley/"
const PAN=[-.76,-.43,.0,.43,.76]
const FORE=12
const VOICES=40
const THUNDER=[preload("res://assets/foley/steel0.wav"),preload("res://assets/foley/steel1.wav")]
const BURST=preload("res://assets/foley/bloom.wav")
const ECHO=preload("res://assets/foley/valley.wav")
const PASSES=[preload("res://assets/foley/pass0.wav"),preload("res://assets/foley/pass1.wav")]
const CHIPS=[preload("res://assets/foley/chip0.wav"),preload("res://assets/foley/chip1.wav")]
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
var falls=[]
var channels=[]
var bus_names=[]
var cursor=[0,FORE]
var mix_paused=false
var followed_pulses=0
var heard_cycles=0
var heard_falls=0
var last_front=null
var last_pulse=-1
var variations={}
# The brighter voice has a shorter envelope. Give it a little more room
# against the other actors, and keep the sustained lower voice in balance.
const LOUDNESS=[.0,-.8,-1.,.35,-1.6,-2.1,-1.7,-2.1]
const TAKES=[3,3,3,5,3,5,3,3]

func setup(parent):
	for k in 8:
		var set0=[]
		for j in TAKES[k]:set0.append(load(ROOT+"report_%d_%d.wav"%[k,j]))
		bank.append(set0)
		distant.append(load(ROOT+"far_%d.wav"%k))
	for j in 2:
		accents.append(load(ROOT+"accent_%d.wav"%j))
		falls.append(load(ROOT+"fall_%d.wav"%j))
	for i in PAN.size():
		var label="Field_%d"%i
		bus_names.append(label)
		if AudioServer.get_bus_index(label)>=0:continue
		var b=AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(b,label)
		AudioServer.set_bus_send(b,"Master")
		var pan=AudioEffectPanner.new()
		pan.pan=PAN[i]
		AudioServer.add_bus_effect(b,pan)
	for i in VOICES:
		var voice=AudioStreamPlayer.new()
		voice.playback_type=AudioServer.PLAYBACK_TYPE_STREAM
		parent.add_child(voice)
		channels.append(voice)

func stop():
	for voice in channels:voice.stop()
	cursor=[0,FORE]
	variations.clear()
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
	for c in channels:c.stream_paused=held

func emit(fore,clip,volume,pitch,pan):
	var layer=0 if fore else 1
	var channel=cursor[layer]
	var c=channels[channel]
	cursor[layer]=(channel+1)%FORE if fore else FORE+(channel+1-FORE)%(VOICES-FORE)
	c.stream=clip
	c.pitch_scale=pitch
	c.volume_db=volume
	c.bus=bus_names[clampi(2+roundi(2.*pan),0,4)]
	c.play()
	return c

func armor_mix(view,e):
	var offset=e[1]-view.focus
	var range0=offset.length()
	if range0>155.:return
	var front=range0<13. and view.zoom<32.
	var pan=0. if front else offset.rotated(view.yaw).x/maxf(5.,maxf(view.zoom*.55,range0))
	var loss=clampf(.23*range0,.0,23.)+(0. if front else 3.5)
	if e[0]=="tank_bloom":
		armor_counts[2]+=1
		emit(front,BURST if range0<63. else ECHO,-6.45-loss,1.02 if e[2] else .929,pan)
	elif e[7]=="main":
		armor_counts[0]+=1
		emit(front,THUNDER[e[3]] if range0<52. else ECHO,-3.15-loss,.975+.011*((e[6]+e[3])%6),pan)
	else:
		var kit=7 if e[3]==0 else 5
		var takes=bank[kit]
		var clip=takes[armor_counts[1]%takes.size()] if range0<33. else distant[kit]
		armor_counts[1]+=1
		emit(front,clip,-10.34-loss,.836+.013*((e[6]*7)%9),pan)

# The flight clock triggers the sonic pass and the surface sound separately.
# A single close impact cannot silence all passing rounds in the same tick.
func flyby(view,clock,path,near):
	if clock-last_pass<.15:return
	var axis=(Vector2(near.x,near.z)-view.focus).rotated(view.yaw)
	var lateral=Vector2(path.end.x-path.muzzle.x,path.end.z-path.muzzle.z).rotated(view.yaw).normalized().x
	var pan=clampf(axis.x*.51+lateral*.48,-1.,1.)
	emit(false,PASSES[path.seed_value&1],-10.8-axis.length()*2.,.92+.027*(path.seed_value%8),pan)
	last_pass=clock

func strike(view,clock,path):
	var delta=Vector2(path.end.x,path.end.z)-view.focus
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
	var pitch=[.84,1.04,.73,.94,.96][path.material]+.021*(path.seed_value%10)
	var gain=-10.7 if hard else (-16. if path.material==Materials.LEAVES else -12.7)
	emit(false,CHIPS[int(hard or path.material==Materials.TIMBER)],gain-.71*gap,pitch,side)
	last_chip=clock

func thrown_sound(view,e):
	var offset=e[1]-view.focus
	var d=offset.length()
	var pan=offset.rotated(view.yaw).x/maxf(5.,maxf(view.zoom*.5,d))
	if e[0]=="blast":
		emit(true,DETONATION[e[3]] if d<56. else ECHO,-5.7-minf(22.,d*.245),.955+.027*(e[6]%5),pan)
	elif e[0]=="bounce" and d<32.:
		emit(false,CLINK if e[3] else CHIPS[0],-12.-.38*d,1.08 if e[3] else .72,pan)
	elif e[0]=="toss" and d<19.:
		emit(false,THROW,-10.-d*.65,1.23,pan)

func render(view,sim,enabled):
	if not enabled or sim.events.is_empty():return
	var room=[]
	var follow=view.actor if view.zoom<16. else null
	var focus=view.focus
	for e in sim.events:
		var kind=e[0]
		if kind=="tank_bloom" or (kind=="vehicle_shot" and e.size()>7):
			armor_mix(view,e)
			continue
		if kind in ["toss","bounce","blast"]:
			thrown_sound(view,e)
			continue
		if kind not in ["shot","cycle","drop"]:continue
		var tag=e[9] if kind=="shot" else e[2]
		var front=follow!=null and sim.contact_system.actors.get(tag)==follow
		var offset=e[1]-focus
		var gap=offset.length()
		# Keep distant reports audible from the receiving end too. A
		# far-off fight elsewhere still leaves the local voices free.
		if not front and gap>minf(126.,view.zoom+82.):
			if kind!="shot" or e[2].distance_squared_to(focus)>22.*22.:continue
		var pan=0. if front else offset.rotated(view.yaw).x/maxf(5.,maxf(view.zoom*.55,gap))
		if kind=="cycle":
			if not front and gap>6.:continue
			emit(front,accents[int(e[4])],-9.2 if front else -24.-gap,.98+.009*(tag%5),pan)
			heard_cycles+=1
		elif kind=="drop":
			if front or gap<25.:
				var weight=e[5].strength if e.size()>5 else 1.
				var pitch=1.12-.17*weight+.014*(tag%6)
				emit(front,falls[e[4]],(-7.5 if front else -13.-gap*.36)-11.*(1.-weight),pitch,pan)
				heard_falls+=1
		elif front:
			last_front=play_report(e,0.,0.,true,0.)
			last_pulse=e[6]
			followed_pulses+=1
		else:
			room.append([gap,e,pan])
	# In big battles keep a bounded number of spatially distinct voices.
	# Sorting by distance never changes the foreground sound or simulation.
	if room.is_empty():return
	room.sort_custom(func(a,b):return a[0]<b[0])
	var sides=[0,0]
	var limit=2 if follow!=null else 3
	var level=-15.4 if follow!=null else -11.8
	for item in room:
		var side=int(item[2]>.0)
		if sides[side]>=limit:continue
		play_report(item[1],item[0],item[2],false,level-2.5*sides[side])
		sides[side]+=1
		if sides[0]+sides[1]>=limit*2:break

func play_report(event,gap,pan,front,level):
	var k=event[7]
	var tag=event[9]
	# Per-actor and per-costume, so even a costume change is safe.
	var key=tag*8+k
	var n=bank[k].size()
	var idx=variations.get(key,tag%n)
	variations[key]=(idx+1)%n
	var pitch=.967+.007*((event[6]*7+tag*5+event[8]*3+idx)%11)
	var vol=(-5.8 if front else level-minf(13.,.213*gap)-.09*maxf(.0,gap-86.))+LOUDNESS[k]
	var sample0=bank[k][idx] if gap<34. else distant[k]
	return emit(front,sample0,vol,pitch,pan)
