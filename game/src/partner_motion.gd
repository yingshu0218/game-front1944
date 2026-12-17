extends RefCounted
## A short, paired motion event tied to a real relay decision. IDs are
## roster indices. Motion is interrupted locally, never queued for playback.
const GIVE=1
const ACK=2
const SPAN=11

static func can_pair(m,t):
	if m.refill_left or m.refilling or m.bolt>=0 or m.cast or t<m.shoulder_until:return false
	return not m.lost and m.wounded<=0. and m.down<.01 and m.hand==0 and not m.helping and m.job==0 and m.evade==0 and m.farewell_until<=t and m.hesitate<=t and m.stagger_until<=t and not m.yielding and m.motion.y<.22 and m.work_pose<.1

static func pair(s,u):
	var t=s.tick
	var actor=-1
	var receiver=-1
	var best=INF
	for i in u.people.size():
		var a=u.people[i]
		if a.relay_role!=s.Relay.SUPPORT or not can_pair(a,t) or a.edge or (a.seat>=0 and not a.settled) or a.mark>=0 or a.watching>=0 or a.lift>.58 or t-a.cue_start<28:continue
		for j in u.people.size():
			var b=u.people[j]
			if b.relay_side!=u.relay.moving_side or not can_pair(b,t) or t-b.cue_start<18:continue
			var d=a.at.distance_to(b.at)
			var score=absf(d-3.6)+.43*minf(i,3.)+.54*a.stride
			if i==u.lead:score-=.92
			if d>8. or d<1.2 or score>=best or not s.sight.clear(a.at,b.at):continue
			actor=i
			receiver=j
			best=score
	if actor<0:return
	var a=u.people[actor]
	var b=u.people[receiver]
	a.cue_peer=receiver
	b.cue_peer=actor
	a.cue_start=t
	b.cue_start=t
	a.cue_role=GIVE
	b.cue_role=ACK
	a.next_scan=maxi(a.next_scan,t+8)
	s.behavior.corner.signals+=1

static func sample(s,u,m):
	m.previous_cue=m.cue
	var age=s.tick-m.cue_start
	var weight=Vector4.ZERO
	if m.cue_role!=0 and age<SPAN and m.cue_peer>=0:
		var partner=u.people[m.cue_peer]
		if not can_pair(m,s.tick) or not can_pair(partner,s.tick) or partner.cue_role==0 or partner.cue_start!=m.cue_start or m.relay_side<0 or partner.relay_side<0 or u.retreat>0. or m.mark!=-1 or m.watching!=-1:
			m.cue_role=0
		else:
			var sender=m.cue_role==GIVE
			var clock=float(age)-(0. if sender else 2.)
			var turn=clampf(angle_difference(m.heading,m.at.direction_to(partner.at).angle()),-1.,1.)
			var glance=smoothstep(.0,2.,clock)*(1.-smoothstep(4.,8.,clock))
			var hand=smoothstep(.0,3.,clock)*(1.-smoothstep(5.,8.,clock))
			var nod=smoothstep(1.,3.,clock)*(1.-smoothstep(3.,5.,clock))
			var shift=smoothstep(2.,5.,clock)*(1.-smoothstep(5.,8.,clock))
			weight=Vector4(turn*glance,hand if sender else .0,nod if not sender else .0,shift)
	else:m.cue_role=0
	for k in 4:m.cue[k]=move_toward(m.cue[k],weight[k],.53)
