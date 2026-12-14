extends SceneTree
# Test audio against actual simulation events with a fixed, non-interactive camera.
const Model=preload("res://src/simulation.gd")
const Mixer=preload("res://src/field_audio.gd")
const CameraState=preload("res://src/street.gd")
const Org=Model.Roster
class View:
	var zoom=3.
	var actor
	var focus=Vector2.ZERO
	var yaw=.0
func _initialize():
	run.call_deferred()
func run():
	var mix0=Mixer.new()
	var owner0=Node.new()
	root.add_child(owner0)
	mix0.setup(owner0)
	var files={}
	for variants in mix0.bank:
		for clip in variants:
			assert(clip.get_length()>.55 and clip.mix_rate==32000 and not clip.stereo)
			var key=clip.data.hex_encode().sha256_text()
			assert(not files.has(key))
			files[key]=1
	assert(files.size()==28 and mix0.distant.size()==8)
	assert(mix0.accents[0]!=mix0.accents[1] and mix0.falls.size()==2)
	for k in 8:
		assert(mix0.bank[k].size()==(5 if k in [3,5] else 3))
		var key=mix0.distant[k].data.hex_encode().sha256_text()
		assert(not files.has(key))
		files[key]=1
	var heard=[]
	for k in [0,1,2,3,4,5,6,7]:
		var s=Model.new()
		s.start(Model.LAB,300,0,781)
		var stage=CameraState.new()
		stage.setup(s,0)
		var field=View.new()
		var t=int(k in [1,3,5])
		var actor=stage.squads[t].people[stage.FIRST[stage.ORDER.find(k)]]
		assert(actor.kit==k)
		field.actor=actor
		mix0.stop()
		var distinct={}
		var cycles=0
		for i in 156:
			if i%14==1:await process_frame
			stage.advance(s)
			field.focus=actor.at
			var before=mix0.followed_pulses
			var ct=mix0.heard_cycles
			mix0.render(field,s,false)
			assert(mix0.followed_pulses==before and mix0.heard_cycles==ct)
			mix0.render(field,s,true)
			if s.tick==actor.fired:
				var c=mix0.last_front
				assert(c.playing and c.bus=="Field_2" and c.stream in mix0.bank[k])
				assert(mix0.last_pulse==s.tick)
				distinct[c.stream]=true
			if k==1 and s.tick-actor.fired in [4,9] and actor.lift>.92 and actor.hit_tick<actor.fired and actor.stride<.15:
				assert(mix0.heard_cycles>ct)
				cycles+=1
			s.events.clear()
			if stage.victor>=0:break
		if k==1:assert(cycles>=2)
		assert(actor.exchanges==mix0.followed_pulses and distinct.size()==mini(5 if k in [3,5] else 3,actor.exchanges))
		heard.append(mix0.followed_pulses)
		var channel=mix0.last_front
		mix0.pause(true)
		assert(channel.stream_paused)
		mix0.pause(false)
		assert(not channel.stream_paused)
	# Exercise the polyphony cap, opposite sides and filtering for distant voices.
	mix0.stop()
	var first=mix0.play_report(["shot",null,null,0,0,false,12,1,1,17],0.,.0,true,.0)
	var sample0=first.stream
	for i in 126:
		var c=mix0.play_report(["shot",null,null,0,0,false,12,i%8,1,i],54.,-1. if i%2==0 else 1.,false,-13.)
		assert(c.bus==("Field_0" if i%2==0 else "Field_4"))
		assert(c.stream==mix0.distant[i%8] and c.volume_db<first.volume_db-18.)
	assert(first.playing and first.stream==sample0 and first.stream in mix0.bank[1])
	mix0.stop()
	for c in mix0.channels:assert(not c.playing)
	print("FIELD AUDIO PASS near & far variants ",files.size()," live pulses per profile ",heard," mute, pause, pan, distant voices, isolated foreground and reset")
	await create_timer(.6).timeout
	owner0.queue_free()
	await process_frame
	await create_timer(.27).timeout
	quit()
