extends SceneTree
const Mixer=preload("res://src/field_audio.gd")

func _initialize():run.call_deferred()

func run():
	var host=Node.new()
	root.add_child(host)
	var mix=Mixer.new()
	mix.setup(host)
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
	AudioServer.remove_bus_effect(0,size)
	print("Busy voices, pause, restart and combined peak ",snappedf(linear_to_db(peak),.01)," dBFS PASS")
	host.queue_free()
	# Allow the audio thread to retire queued playbacks before exit.
	await create_timer(.3).timeout
	await process_frame
	quit()
