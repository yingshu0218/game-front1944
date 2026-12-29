extends SceneTree
const Mixer=preload("res://src/field_audio.gd")

class BrowserProbe:
	var times=[]
	var rates=[]
	func play(layer,_limit,_key,_amp,_rate,_pan,delay,gun,period,step):
		if layer==0:
			assert(gun==37*8+5 and step==2+times.size())
			times.append(delay)
			rates.append(period)
		return true

func check_timing(mix):
	var probe=BrowserProbe.new()
	var unit=RefCounted.new()
	var view={"focus":Vector2.ZERO,"yaw":0.,"zoom":5.,"actor":unit}
	var match_data={"contact_system":{"actors":{37:unit}},"events":[]}
	for i in 4:
		match_data.events.append(["shot",Vector2.ZERO,Vector2.ZERO,0,0,false,10+(i>>1),5,i+2,37])
	mix.web=probe
	for rate in [1.,.5,2.]:
		probe.times.clear()
		probe.rates.clear()
		mix.sync_clock(1.088,rate)
		mix.render(view,match_data,true)
		assert(probe.times.size()==4)
		for i in 4:
			assert(is_equal_approx(probe.times[i],.05*i/rate))
			assert(is_equal_approx(probe.rates[i],.05/rate))
	mix.web=null
	mix.stop()

func _initialize():run.call_deferred()

func run():
	var host=Node.new()
	root.add_child(host)
	var mix=Mixer.new()
	mix.setup(host)
	var clips=mix.combat_clips()
	assert(clips.size()==103)
	for extra in [Mixer.MORTAR,Mixer.GRAVEL,Mixer.Acoustics.TREAD,Mixer.Acoustics.DIVE]:assert(clips.count(extra)==1)
	for clip in clips:
		assert(not clip.stereo and clip.format==AudioStreamWAV.FORMAT_16_BITS)
		assert(clip.data.size()>0 and clip.data.decode_s16(0)==0 and clip.data.decode_s16(clip.data.size()-2)==0,clip.resource_path)
	check_timing(mix)
	# Resetting a match must not add another limiter in series.
	var size=AudioServer.get_bus_effect_count(0)
	Mixer.protect_output()
	assert(AudioServer.get_bus_effect_count(0)==size)
	var recorder=AudioEffectCapture.new()
	recorder.buffer_length=3.
	AudioServer.add_bus_effect(0,recorder)
	await create_timer(.09).timeout
	# A deliberately coherent burst exercises the true master output,
	# including simultaneous UI/environment and combat bus traffic.
	for i in Mixer.FORE:
		assert(mix.emit(true,Mixer.THUNDER[0],-1.,1.,.0)!=null)
	assert(mix.emit(true,Mixer.CLINK,-15.,1.,.0)==null)
	for i in Mixer.FORE:
		assert(mix.channels[i].stream==Mixer.THUNDER[0])
	assert(mix.emit(false,Mixer.THUNDER[1],-8.,1.,.3)!=null)
	assert(mix.emit(false,Mixer.TAILS[0],-9.,1.,-.3,true)!=null)
	var transient=AudioStreamPlayer.new()
	host.add_child(transient)
	transient.stream=Mixer.DETONATION[0]
	transient.volume_db=5.
	transient.play()
	await create_timer(.43).timeout
	var peak=.0
	var frames=recorder.get_buffer(recorder.get_frames_available())
	assert(frames.size()>1024 and recorder.get_discarded_frames()==0)
	for pair in frames:
		assert(pair.is_finite())
		peak=maxf(peak,maxf(absf(pair.x),absf(pair.y)))
	assert(peak>.5 and peak<=db_to_linear(Mixer.OUTPUT_CEILING+.05))
	mix.pause(true)
	assert(mix.emit(true,Mixer.CLINK,-15.,1.,.0)==null)
	mix.stop()
	assert(mix.emit(true,Mixer.CLINK,-15.,1.,.0)==mix.channels[0])
	mix.stop()
	# Even a saturated background pool must leave the material and
	# pass-by pools free.
	for i in Mixer.VOICES-Mixer.FORE:
		assert(mix.emit(false,Mixer.THUNDER[0],-55.,1.,.0)!=null)
	assert(mix.emit(false,Mixer.THUNDER[0],-55.,1.,.0)==null)
	for material in [Mixer.WOOD,Mixer.BRUSH,Mixer.CHIPS[0],Mixer.CHIPS[1],Mixer.PASSES[0]]:
		assert(mix.emit(false,material,-55.,1.,.0)!=null)
	mix.stop()
	AudioServer.remove_bus_effect(0,size)
	print("Busy voices, pause, restart and combined peak ",snappedf(linear_to_db(peak),.01)," dBFS PASS")
	host.queue_free()
	# Allow the audio thread to retire queued playbacks before exit.
	await create_timer(.3).timeout
	await process_frame
	quit()
