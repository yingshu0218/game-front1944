shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://src/fall_motion.gdshaderinc"
#include "res://src/dressing.gdshaderinc"
#include "res://src/rest_pose.gdshaderinc"
#include "res://src/locomotion.gdshaderinc"
#include "res://src/weapon_carry.gdshaderinc"
#include "res://src/handling.gdshaderinc"
#include "res://src/neck.gdshaderinc"
#include "res://src/lookout.gdshaderinc"
#include "res://src/ragdoll.gdshaderinc"
// Only used when even the full projected character is a few pixels high.
// This shares the exact meshes, instance indices and pose clock of the
// detailed view. Reconstruct the silhouette from endpoints, skipping the
// facial landmarks, weave, contact solvers and fine inertial adjustments.
uniform sampler2D pose_palette : filter_nearest, repeat_disable;
uniform vec3 weather=vec3(1.,0.,0.);
uniform float winter=0.;
varying float light;

mat3 spin(float a){
	float c=cos(a), s=sin(a);
	return mat3(vec3(c,0.,s),vec3(0.,1.,0.),vec3(-s,0.,c));
}
mat3 lean(float a){
	float c=cos(a), s=sin(a);
	return mat3(vec3(c,s,0.),vec3(-s,c,0.),vec3(0.,0.,1.));
}
void segment(inout vec3 p,inout vec3 normal,vec3 pivot,vec3 a,vec3 b,float span){
	vec3 axis=normalize(a-b);
	vec3 x=normalize(cross(axis,abs(axis.z)<.981?vec3(0.,0.,1.):vec3(1.,0.,0.)));
	vec3 z=cross(x,axis);
	vec3 d=p-pivot;
	p=a+x*d.x+(a-b)*(d.y/span)+z*d.z;
	normal=x*normal.x+axis*normal.y+z*normal.z;
}
void vertex(){
	int row=int(INSTANCE_CUSTOM.w);
	vec4 step0=texelFetch(pose_palette,ivec2(0,row),0);
	vec4 posture=texelFetch(pose_palette,ivec2(1,row),0);
	vec4 hand=texelFetch(pose_palette,ivec2(2,row),0);
	vec4 rescue=texelFetch(pose_palette,ivec2(23,row),0);
	float haul=rescue.g;
	float trail_body=rescue.b;
	float shoulder_up=rescue.a;
	float part=round(mod(UV.x,16.));
	float side=sign(UV.y);
	vec3 p=VERTEX, n=NORMAL;
	float fall=smoothstep(.005,.93,hand.z);
	vec3 contacts=vec3(0.);
	float ground=smoothstep(.012,.98,posture.y);
	float fold=smoothstep(.092,.91,posture.x);
	float sit=fold*(1.-ground);
	float work=posture.w*(1.-fall);
	float focus=smoothstep(.137,.956,hand.x)*(1.-fall)*(1.-work);
	vec3 impulse=firing_response(1.-hand.y,focus);
	float run=step0.y;
	float support=gait_support(run);
	float phase=INSTANCE_CUSTOM.x;
	float slide=sin(phase)*step0.x*(1.-fall);
	float action=floor(mod(INSTANCE_CUSTOM.z,8.));
	float crouch=posture.z*(1.-sit);
	float lateral=(step0.w*255.-127.)/127.;
	float forward=(texelFetch(pose_palette,ivec2(3,row),0).a*255.-127.)/127.;
	float walk_focus=focus*step0.x*(1.-ground);
	float cross_weight=abs(lateral)*walk_focus;
	float heading=1.;
	float drift=0.;
	float tilt=0.;
	float lie=0.;
	// Torso, arm, leg and shoulder. One channel is active at a time.
	vec4 pain=texelFetch(pose_palette,ivec2(21,row),0);
	vec2 response=texelFetch(pose_palette,ivec2(20,row),0).ba;
	float hurt_side=response.x*2.-1.;
	float same_side=step(.0,side*hurt_side);
	float effort=response.y;
	vec4 strike=texelFetch(pose_palette,ivec2(24,row),0);
	vec4 stain_data=texelFetch(pose_palette,ivec2(25,row),0);
	vec3 site=place_injury(VERTEX,part,hurt_side,round(strike.x*255.),stain_data);
	injury_state=stain_data*site.z;
	injury_uv=site.xy;
	float snap=texelFetch(pose_palette,ivec2(11,row),0).r;
	vec3 hit_turn=hit_rotation(strike,snap,hurt_side,ground);
	vec2 slip=grip_loss(strike,hurt_side,ground);
	float weak_leg=float(round(strike.x*255.)==2.)*strike.y;
	float elbow_loss=0.;
	float fatal=0.;
	float limp_run=0.;
	float trailing=0.;
	float settle_leg=0.;
	float reach_arm=0.;
	float load_leg=0.;
	if(hand.z>.001){
		vec4 hit=texelFetch(pose_palette,ivec2(10,row),0);
		vec4 detail=texelFetch(pose_palette,ivec2(14,row),0);
		float side0=mix(-1.,1.,detail.g);
		float code=round(detail.r*255.);
		float form=mod(code,8.);
		fatal=step(8.,code);
		contacts=fall_contacts(hand.z,form,fatal,hit.y,hit.z);
		limp_run=fatal*hit.z*float(form==3. || form==7.)*(1.-step(.5,texelFetch(pose_palette,ivec2(12,row),0).w));
		trailing=step(.0,side*side0);
		elbow_loss=float(form==6.)*smoothstep(.12,.78,hit.y)*smoothstep(.063,.435,hand.z);
		float upper=step(.0,-side*side0);
		settle_leg=(.355*float(form==0.)+.25*float(form==5.))*upper;
		reach_arm=.224*float(form==7.)*upper*(1.-fatal)-.091*float(form==1.);
		load_leg=float(form==5.)*upper;
		heading=mix(-1.,1.,step(.75,hit.w));
		drift=(.061+.031*float(form==3.))*hit.z*smoothstep(0.,.681,hand.z)+heading*.124*contacts.x;
		tilt=fall*side0*(.156+.42*step(.24,hit.w)*(1.-step(.76,hit.w)));
		lie=fall*side0*(1.+.49*float(form==4.));
	}
	// Use the same pose weights as the close rig. Only the fine-grained
	// contact solve is omitted for tiny projected silhouettes.
	vec4 legs=texelFetch(pose_palette,ivec2(17,row),0)*(1.-ground)*(1.-fall);
	vec4 other=texelFetch(pose_palette,ivec2(18,row),0)*(1.-fall);
	vec4 cap=texelFetch(pose_palette,ivec2(19,row),0);
	float jump=smoothstep(.0,.22,cap.g)*(1.-smoothstep(.74,1.,cap.g));
	float sideways=other.z*ground;
	float style=fract(INSTANCE_CUSTOM.y*.618034+.321);
	vec4 shelter=texelFetch(pose_palette,ivec2(15,row),0);
	vec4 feet=texelFetch(pose_palette,ivec2(26,row),0);
	vec3 sole=wall_base(feet,side);
	float active_base=(1.-fall)*(1.-work)*(1.-ground);
	vec4 edge_pose=texelFetch(pose_palette,ivec2(27,row),0);
	vec3 lip=edge_pose.rgb;
	vec4 ledge=texelFetch(pose_palette,ivec2(29,row),0);
	vec2 metric=max(vec2(.9),vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz)));
	float low_rest=shelter.b*active_base*(1.-smoothstep(.0,.94,shelter.g));
	float duck_lip=cover_fold(lip,max(.9,length(MODEL_MATRIX[1].xyz)),low_rest);
	float plant=max(other.x,sole.x*active_base);
	float top=cap.r*(255./127.);
	float brace_load=cover_weight(other.x,impulse.x,impulse.z);
	float placing=sin(3.141593*other.x)*focus;
	float support_y=(top+.087)/max(.9,length(MODEL_MATRIX[1].xyz));
	float free_base=(1.-work)*(1.-fall)*(1.-jump)*(1.-max(haul,trail_body));
	free_base*=1.-clamp(max(feet.x,other.x)+legs.x+legs.y+legs.z+legs.w+other.y,0.,1.);
	vec4 stance_data=texelFetch(pose_palette,ivec2(28,row),0);
	float lead_boot=stance_data.x*255.<126.5?-1.:1.;
	vec4 transfer=stance_sample(stance_data,free_base);
	float dive=transfer.y*(1.-transfer.z);
	float footing=(1.-work)*(1.-ground)*(1.-fall)*(1.-jump)*(1.-max(haul,trail_body))*(1.-max(plant,low_rest));
	vec4 decel=load_sample(texelFetch(pose_palette,ivec2(8,row),0),texelFetch(pose_palette,ivec2(9,row),0),step0.x,footing);
	float dip=gather_sink(fold,ground,transfer.w)*footing;
	vec2 catch0=prone_catch(posture.y,dive,transfer.z)*free_base;
	float gather=sin(PI*smoothstep(.055,.972,posture.y));
	float palm=floor_load(posture.y,transfer)*free_base;
	float underfoot=sit*transfer.w;
	float pace=step0.x*(1.-fall)*(1.-ground)*(1.-.93*fold*(1.-transfer.w));
	float sprint=run*pace*(1.-focus)*free_base;
	float flight=gait_flight(run);
	float dash=flight*pace*(1.-focus)*free_base;
	float swing_phase=phase-PI*support;
	float gather_leg=sin(PI*fold)*(1.-ground)*free_base*(1.-transfer.w);
	float stance_load=transfer.x*gather_leg*(smoothstep(.21,.64,fold)*2.-1.);
	float bob=gait_rise(swing_phase,flight,run)*(1.-.49*walk_focus);
	float landing=pace*smoothstep(.08,.97,cos(2.*swing_phase+.17+.32*flight));
	vec3 drive_step=gait_drive(swing_phase,transfer.w,pace,flight,posture.z,fold,focus,free_base);
	float rise=.909-.396*fold-.126*crouch*(1.-.58*run*pace)+((bob-.018-.015*run)*pace-.013*landing*flight)*(1.-.86*fold);
	rise+=.182*underfoot+.053*dive*gather-.056*gather_leg+drive_step.y;
	rise=mix(rise,.192,smoothstep(.19,.984,posture.y))+gather*(.029+.017*dive+.055*transfer.z);
	vec3 hip=vec3(drift-.044*sit,mix(rise,.185,contacts.x),.14*lie);
	hip.x+=dash*(.012-.012*sin(2.*swing_phase+.29))-.043*crouch+drive_step.x;
	hip.z+=(.047-.023*run)*pace*cos(swing_phase);
	hip.x+=gather*(.129+.041*dive-.075*transfer.z)-.058*gather_leg;
	hip.y-=.021*contacts.z+.043*walk_focus+.033*cross_weight;
	hip.z+=.052*walk_focus*lateral+.077*stance_load-gather*(.041+.057*palm);
	hip=mix(hip,vec3(.107,.735,.057*lead_boot),legs.y);
	hip=mix(hip,vec3(-.133,.405,.016),legs.z);
	hip=mix(hip,vec3(-.076,.489,.006),legs.w);
	hip=mix(hip,vec3(-.104,.43,-.055),other.y);
	hip=mix(hip,vec3(.016,.467,.091),jump);
	hip+=vec3(.042,.045,.112)*sideways;
	hip-=vec3(.0,.135-.091*sit,.081*hurt_side)*weak_leg*(1.-ground)*(1.-contacts.x);
	hip.y=mix(hip.y,clamp(support_y-.56,.379,.932),other.x);
	hip+=brake_weight(feet)*active_base;
	hip+=weight_shift_at(decel,transfer.x,fold,dip);
	hip+=vec3(.047*catch0.x-.016*catch0.y,-.034*catch0.x-.028*catch0.y,-.031*catch0.x);
	hip.x+=brace_load-.225*low_rest;
	hip.y-=.118*low_rest+.055*duck_lip;
	float shuffle=(edge_pose.a*255.-127.)/127.*active_base;
	hip.z+=(.026*other.x-.039*shuffle)*(feet.y*2.-1.)-.017*low_rest;
	hip=mix(hip,vec3(-.059,.455+.195*shoulder_up,.0),haul);
	hip=mix(hip,vec3(.0,.175+.052*shoulder_up,.0),trail_body);
	light=0.;
	float bow=-.06-(.129*run+.065)*pace-.179*sit-.288*crouch*(1.-.60*run*pace)-.09*focus-.256*work+drive_step.z;
	bow-=.277*gather_leg+.106*underfoot+(.053+.062*style)*sprint;
	bow-=dash*(.046*(1.-crouch)+.027*cos(2.*swing_phase-.28));
	bow=mix(bow,-1.322,chest_drop(posture.y,transfer));
	bow+=gather*(.062*(1.-dive)+.117*transfer.z-.114*dive);
	bow=mix(bow,-1.58*heading,contacts.y);
	float turn=mix(((.173+.086*style)*focus+(.09+.041*run)*cos(phase-.15)*pace)*(1.-ground),tilt,fall);
	turn+=.028*sprint*cos(phase-.35)+.095*palm;
	turn+=walk_focus*(.065*lateral-.073*slide);
	bow+=.088*walk_focus-.146*limp_run*sin(PI*smoothstep(.0,.452,hand.z));
	float edge=(texelFetch(pose_palette,ivec2(15,row),0).r*255.-127.)/127.*(1.-fall);
	turn+=.075*legs.x-.20*legs.y+.172*other.y-.11*legs.w;
	bow+=.26*sideways-.103*other.w+.074*legs.x-.271*legs.y-.135*legs.z+.208*legs.w-.18*other.y;
	bow=mix(bow,cover_bend(top,style)+.046*impulse.y-.014*impulse.z,other.x);
	turn+=other.x*(.039+.086*style);
	bow=mix(bow,-.76,jump);
	float roll=other.x*rest_bank(style,placing)+.398*edge-.344*jump+.057*legs.y-.09*other.y;
	bow+=heading*(.257*pain.x+.087*pain.z+.13*pain.w+.058*effort);
	roll+=.055*stance_load-.171*palm;
	bow+=(.047*decel.x-.178*decel.y-.052*abs(decel.z)-.111*dip)*(1.-.56*focus);
	bow+=-.085*catch0.x+.032*catch0.y;
	turn+=(.112*decel.z-.16*decel.w)*(1.-.84*focus);
	roll+=.243*decel.z-.079*transfer.x*decel.x-.061*catch0.x+.042*catch0.y;
	roll+=hurt_side*(.26*pain.y+.43*pain.w+.13*pain.x);
	bow+=hit_turn.x;
	turn+=hit_turn.y;
	roll+=hit_turn.z+hurt_side*elbow_loss*(.22+.12*fatal);
	float shield_head=rescue.r*(1.-work)*(1.-fall)*(1.-jump);
	float profile=floor(INSTANCE_CUSTOM.z*.125);
	vec2 refill=texelFetch(pose_palette,ivec2(20,row),0).rg;
	vec4 toss=texelFetch(pose_palette,ivec2(22,row),0);
	float throwing=toss.r*(1.-work)*(1.-fall)*(1.-jump);
	float transition=fract(INSTANCE_CUSTOM.z)*2.;
	vec2 bolt=bolt_track(transition)*focus;
	float wrist=bolt_contact(transition)*focus;
	float cycle_lean=(.21*wrist+.51*bolt.x+.28*bolt.y)*(1.-ground*.64);
	float unavailable=max(max(work,fall),max(jump,max(throwing,shield_head)));
	float handling=draw_in(refill,focus,unavailable,profile);
	float operate=handling*rack_travel(profile,refill.x)*(profile>=2.?1.:0.);
	float pocket=rear_grasp(profile,other.x,ground,focus,(1.-unavailable)*(1.-handling)*(1.-sideways));
	if(profile==1.)bolt=mix(bolt,loader_bolt(refill.x),handling);
	float study=check_hand(refill.x,profile)*handling;
	bow-=.24*shield_head*(1.-ground)+abs(study)*(.113-.103*ground);
	bow-=(.486-.294*handling)*low_rest+.171*duck_lip;
	turn+=(.088*study-.39*operate*handle_side(profile))*(1.-ground);
	roll+=.073*pocket-.047*operate;
	bow+=.049*pocket*(1.-ground);
	turn+=(.067*cycle_lean+.041*bolt.y*(1.-handling)+.022*impulse.y)*(1.-.79*ground);
	roll-=.081*study;
	roll-=.13*shield_head;
	bow=mix(bow,-.936+.218*shoulder_up,haul);
	bow=mix(bow,-heading*(1.526-.744*shoulder_up),trail_body);
	turn*=1.-.94*(haul+trail_body);
	roll*=1.-.86*(haul+trail_body);
	float can_carry=free_base*(1.-low_rest)*(1.-handling)*(1.-max(throwing,shield_head));
	vec4 carry=carry_weights(texelFetch(pose_palette,ivec2(30,row),0),can_carry,hand.x,posture.y);
	vec4 held_carry=carry*(1.-focus);
	int family=carry_by_kit[int(profile)];
	float burden=carry_mass(family);
	carry_shoulders(bow,turn,roll,held_carry,burden,pace,phase,forward);
	vec4 bore_tip;
	vec4 bore=bore_line(pose_palette,row,bore_tip);
	float mount=smoothstep(.34,.91,hand.x)*(1.-unavailable)*(1.-handling);
	vec4 caution=cover_response(pose_palette,row,(1.-unavailable)*(1.-ground)*(1.-handling),hand.x);
	vec4 traverse=lateral_step(pose_palette,row,(1.-unavailable)*(1.-ground)*(1.-handling));
	transfer_load(hip,roll,traverse,caution.x);
	vec4 glance_pose=personal_watch(pose_palette,row,fall,jump,throwing,handling,hand.x);
	watch_shoulders(bow,turn,roll,glance_pose,ground);
	cover_shoulders(bow,turn,roll,caution);
	mount_chest(bow,turn,mount,other.x,ground,sideways,style,top);
	float cs=cos(roll),sn=sin(roll);
	float shoulder_turn=turn*spine_alignment(focus,ground,fall,work,jump);
	mat3 chest=spin(turn-shoulder_turn)*mat3(vec3(1.,0.,0.),vec3(0.,cs,sn),vec3(0.,-sn,cs))*lean(bow)*spin(shoulder_turn+(.98-.49*mount)*sideways);
	hip+=seat_shoulder(bore,bore_tip,chest,profile,hip,mount,other.x,ground,pace,.068*edge,impulse.x);
	if(part>.5 && part<3.5){
		float rear=step(side,0.);
		float wave=side*slide;
		float r=fract(phase/6.2831853+.5*rear);
		float span=gait_span(run,posture.z)*(1.-focus*(.167+.265*abs(lateral)+.096*max(.0,-forward)));
		vec3 gait=gait_step(r,run,span,support,style);
		gait.y*=1.-.29*walk_focus-.22*cross_weight;
		vec4 anchor=texelFetch(pose_palette,ivec2(side>0.?4:5,row),0);
		vec4 pivot=texelFetch(pose_palette,ivec2(7,row),0);
		float narrow=flight*max(.0,forward)*(1.-focus);
		float toe_yaw,rocker;
		vec3 foot=walking_ankle(gait,anchor,pivot,side,step0.x,r,support,narrow,
			vec2(forward,lateral),posture.z,abs(lateral)*focus,(step0.z*255.-127.)/127.,
			1.-.47*cross_weight-1.42*max(.0,-forward)*walk_focus,toe_yaw,rocker);
		catch_step(foot,rocker,side,decel,transfer.x,run,anchor.w);
		float back=trailing_boot(side,transfer);
		float free_foot=1.-smoothstep(.0,.49,feet.x)*active_base;
		kneel_step(foot,rocker,side,back,fold,transfer.w,step0.x,ground,free_foot);
		stride_stop(foot,rocker,side,lead_boot,legs.y);
		float drag=slide_boot(posture.y,back,transfer);
		float clear_ground=sin(PI*drag);
		foot=mix(foot,vec3(-.846,.19,side*.21),drag);
		foot.y+=mix(.104,.016,back)*clear_ground;
		foot.z+=side*(.223-.149*back)*clear_ground;
		rocker=mix(rocker,-1.97,drag);
		vec3 pelvis=hip+vec3((.053-.018*dash)*side*cos(phase-.15)*pace,-.014*side*cos(swing_phase)*pace,.109*side);
		pelvis.x+=.048*side*decel.w;
		pelvis.y-=.019*side*decel.z;
		float slide_knee=smoothstep(.01,.91,drag);
		vec3 pole=mix(vec3(1.,.04,.086*side),vec3(.04,-.29,1.21*side),slide_knee);
		pole.z+=.24*decel.z+.15*side*dip;
		vec3 knee=joint(pelvis,foot,.444,.398,pole);
		knee=mix(knee,shin_contact(foot,side,slide_knee),back*(1.-transfer.w)*smoothstep(.64,.97,fold));
		knee=mix(knee,vec3(-.448,.108,.214*side),smoothstep(.27,.997,drag));
		knee.y=max(.092,knee.y);
		foot=mix(foot,vec3(-.15*side,.108,.195*side),legs.x);
		foot=mix(foot,vec3(.078-.067*side,.108,.31*side),legs.z);
		knee=mix(knee,vec3(.233,.479,.324*side),legs.z);
		foot=mix(foot,vec3(-.422,.223,.212*side),legs.w);
		knee=mix(knee,vec3(.0,.099,.183*side),legs.w);
		foot=mix(foot,vec3(mix(-.467,.383,rear),mix(.229,.108,rear),.215*side),other.y);
		knee=mix(knee,vec3(mix(-.042,.316,rear),mix(.096,.495,rear),.192*side),other.y);
		float toe_roll=rear_angle(hip.y,style)*sole.y;
		float lift_boot=shuffle_lift(edge_pose.a,sole.y)*plant;
		foot=mix(foot,cover_foot(side,style,sole,toe_roll),plant);
		foot.y+=.039*lift_boot;
		foot.y+=sole.x*(1.-sole.x)*active_base*mix(.176,.376,sole.y)*(1.-.86*step0.x);
		vec3 forward_knee=wall_yaw(vec3(1.,.06,.19*side),sole.z);
		knee=mix(knee,joint(pelvis,foot,.444,.398,forward_knee),plant*(1.-sole.y));
		knee=mix(knee,rear_knee(foot,hip.y,side,sole.z,lift_boot),sole.y*plant);
		foot=mix(foot,vec3(.35*side,.342,.35*side),jump);
		knee=mix(knee,vec3(.24+.22*side,.412,.294*side),jump);
		float laid=fall;
		float bend_leg=(.18+.82*same_side)*pain.z+.39*pain.x;
		settle_leg+=.345*bend_leg;
		foot=mix(foot,vec3(drift-heading*(.80-settle_leg)+.15*wave,.137,side*.214+.05*lie),laid);
		foot.y+=.265*limp_run*trailing*sin(PI*smoothstep(.185,.821,hand.z));
		foot.x-=.131*weak_leg*same_side*ground*(1.-fall);
		knee=mix(knee,vec3(drift-heading*(.411-.58*settle_leg)+.1*wave,.156+.224*load_leg+.239*bend_leg,(.246+.33*settle_leg)*side+.078*lie),laid);
		foot=mix(foot,mix(vec3(-.733,.122,.485),vec3(-.843,.209,-.123),rear),sideways);
		knee=mix(knee,mix(vec3(-.217,.274,.464),vec3(-.443,.111,-.12),rear),sideways);
		foot.x=mix(foot.x,-.358*wave-.048*side,haul*shoulder_up);
		foot=mix(foot,vec3(-heading*(.741-.05*side),.103,side*.206),trail_body);
		float tuck=(legs.w+(1.-rear)*other.y)*(1.-plant);
		float pitch_weight=(1.-clamp(legs.x+legs.y+legs.z+legs.w+other.y,0.,1.))*(1.-plant)*(1.-jump);
		rocker=rocker*pitch_weight-1.145*tuck+toe_roll*plant;
		toe_yaw=mix(toe_yaw,sole.z+.169*side,plant);
		lateral_ankle(foot,toe_yaw,rocker,side,traverse);
		vec2 ramp=ramp_step(MODEL_MATRIX,foot)*(1.-laid)*(1.-jump);
		foot.y+=ramp.x;
		knee.y+=ramp.x*.42;
		if(traverse.x>.0){
			vec3 lateral_pole=wall_yaw(vec3(1.,.06,.39*side),traverse.w);
			knee=mix(knee,joint(pelvis,foot,.444,.398,lateral_pole),traverse.x);
		}
		rocker+=ramp.y*mix(pitch_weight,1.,traverse.x);
		if(part<1.5){
			mat3 boot=spin(toe_yaw)*lean(mix(rocker,-1.47*heading,laid));
			p=foot+boot*(p-vec3(0.,.107,.111*side));
			n=boot*n;
		}else if(part<2.5){
			segment(p,n,vec3(0.,.486,.111*side),knee,foot,.379);
		}else{
			segment(p,n,vec3(0.,.917,.111*side),hip+vec3(0.,0.,.109*side),knee,.431);
		}
	}else{
		bool upper=upper_neck(part,round(UV2.x),VERTEX.y);
		if(part<.5 && !upper){
			p=hip+chest*(p-vec3(.0,.917,0.));
			n=chest*n;
		}else if((part>5.5 && part<6.5) || upper){
			mat3 look=spin(.215*study+.139*decel.z+.094*decel.w)*lean(limp_run*neck_lag(hand.z)+bow*mix(.19,1.,fall)-shield_head*mix(.36,.58,ground)-.321*abs(study));
			look=spin(watch_turn(glance_pose,ground))*look*lean(watch_pitch(glance_pose,ground));
			look=spin(.81*caution.z+.07*caution.w)*look*lean(.083*caution.y-.18*caution.x);
			vec3 neck=chest*NECK_REST;
			vec3 cheek=chest*vec3(.0,.516,.193)+vec3(.086,.074,-.161+.014*style);
			cheek+=vec3(-.033,.032,-.012)*cycle_lean;
			cheek=mix(cheek,chest*shoulder_pocket(ground)+stock_vector(profile)+vec3(.142-stock_length(profile),-.018,-.088),mount);
			neck=mix(neck,cheek,focus*(1.-handling));
			look=head_rotation(look,lean(-.18)*cant_gun(.145),mount);
			vec3 socket_pos=head_socket(hip,chest,hip+neck);
			if(!upper)p-=SKULL_PIVOT;
			attach_head(p,n,upper,socket_pos,look,chest);
		}else{
			vec3 holder=hip+chest*vec3(.284,.294+.102*sit,.124);
			float gun_arc=smoothstep(.082,.805-.211*dive,posture.y);
			holder+=carry_stride(phase,sprint,style);
			holder.y+=.018*dash*cos(2.*swing_phase+.42);
			holder+=carry_load(decel,dip);
			float gun_cant;
			float yaw=-.679+.42*turn-(.26+.096*style)*sprint-(.122*decel.w+.059*decel.z);
			float pitch0=-.405+.245*sit+.201*sprint+.108*decel.x-.067*decel.y+.048*dip;
			carry_gun(holder,yaw,pitch0,gun_cant,carry,family,burden,hip,chest,turn,phase,pace,run,style,decel);
			holder=mix(holder,vec3(.843,.165,.312)+cradle_offset(gather,dive,catch0),gun_arc);
			holder=mix(holder,hip+chest*vec3(.0,.516,.193)+vec3(.294-.029*impulse.x-.019*impulse.y+.008*impulse.z,.091-.05*ground,-.076),focus);
			holder.y=mix(holder.y,support_y,other.x*focus)+.081*placing;
			vec3 fitted=hip+chest*shoulder_pocket(ground)+stock_vector(profile);
			holder=mix(holder,fitted+vec3(-.029*impulse.x+.008*impulse.z,.0,.0),mount);
			holder+=throwing*vec3(-.073,-.097+.14*ground,-.153);
			vec3 loading=loading_angles(profile,ground,refill.x,lip);
			yaw=mix(yaw,.0,max(focus,gun_arc));
			pitch0=mix(pitch0,sight_pitch(pose_palette,row)+barrel_rise(impulse,profile,other.x,cycle_lean)+.073*placing,max(focus,gun_arc));
			pitch0=mix(pitch0,.069,palm*(1.-focus));
			float stock_rise=draw_stock(holder,yaw,pitch0,caution,shelter.gb);
			pass_lip(holder,yaw,pitch0,lip,max(.9,length(MODEL_MATRIX[1].xyz)),shelter.b*active_base*(1.-jump),stock_rise,focus,active_base*(1.-jump)*(1.-throwing));
			float free_grip=(1.-unavailable)*(1.-ground)*(1.-handling);
			clear_wall(holder,yaw,pitch0,lip,ledge,metric,profile,stock_rise,(hip+chest*vec3(.0,.516,.193)).y,free_grip);
			holder=mix(holder,loading_rest(hip,chest,ground,profile),handling);
			holder+=vec3(-.175,.117,.052*handle_side(profile))*operate;
			mat3 orient=spin(mix(yaw,loading.x,handling))*lean(mix(pitch0,loading.y,handling)+1.03*jump)*cant_gun(loading.z*handling+gun_cant*(1.-focus));
			holder.y+=slip.x*(.45-.37*ground);
			orient=spin(slip.y)*orient*lean(slip.x);
			holder+=stock_seat(orient,mat3(1.),profile,other.x)*focus*(1.-mount)*(1.-unavailable)*(1.-handling)*(1.-sideways);
			float rest=smoothstep(.34,.97,other.x)*smoothstep(.74,.99,shelter.g);
			rest_gun(holder,orient,profile,top,metric,lip,ledge,rest*focus*free_grip);
			seat_bore(bore,bore_tip,profile,holder,orient);
			if(part<5.5){
				float right=step(.0,side);
				vec3 a=hip+chest*vec3(.0,.516,.227*side);
				a+=mix(vec3(.091,.029,.007),vec3(-.005,.026,-.022),right)*mount;
				vec3 grip=mix(vec3(.29,-.048,-.02),vec3(-.017,-.032,.05),right);
				grip=grip_site(grip,profile,right,pocket);
				grip=carry_socket(grip,profile,right,held_carry);
				if(right<.5)grip=fore_end(grip,a,holder,orient,profile,mount,metric,lip,ledge);
				if(profile==1. && right>.5) {
					grip=cycle_hand(grip,bolt,wrist);
				}
				if(handling>.0)grip=mix(grip,working_hand(grip,profile,right,refill.x,ground,bolt),handling);
				vec3 b=holder+orient*grip;
				if(UV.x>15.5)b=a+vec3(-side*.315*slide,-.52,.04*side);
				float clear_hand=free_grip*(1.-right)*(1.-smoothstep(.45,.88,hand.x));
				clear_hand*=1.-smoothstep(.04,.53,max(caution.x,caution.y));
			vec4 touch=catch_wall(a,ledge,lip,metric,feet.x,shelter.g,shelter.b,UV.x>15.5?0.:clear_hand*offhand_plant(profile,INSTANCE_CUSTOM.y));
				b=plant_grip(b,touch);
				float hand_load=palm*(1.-handling)*(1.-unavailable)*(1.-smoothstep(.095,.62,hand.x));
				b=mix(b,planted_palm(side,transfer),hand_load*(UV.x>15.5?1.:1.-right));
				b=mix(b,hip+vec3(.459,-.233,.21*side),work);
				float lag=.224*trailing+limp_run*(.085-.066*trailing);
				b=mix(b,trailing_wrist(a,side,hand.z,lag),limp_run*smoothstep(.059+.25*lag,.285+.25*lag,hand.z));
				b=mix(b,hip+vec3((.44+reach_arm)*heading,-.083,.371*side),mix(fall,smoothstep(.145+lag,.68+lag,hand.z),limp_run));
				b.x+=.175*elbow_loss*(1.-same_side);
				b=mix(b,hip+chest*vec3(.201,.13,side*.067),pain.x+same_side*(pain.y+pain.w));
				b=mix(b,hip+chest*vec3(.174,.26+.191*pain.w,hurt_side*.16),(1.-same_side)*(pain.y+pain.w));
				b=mix(b,hip+vec3(-heading*.204,.06,hurt_side*.15),same_side*pain.z);
				vec3 arc_point=mix(vec3(.184,-.31,-.149),vec3(-.316,.337,.206),toss.g);
				arc_point=mix(arc_point,vec3(.513,.226,.045),toss.b);
				arc_point=mix(arc_point,vec3(.456,-.316,-.197),toss.a);
				b=mix(b,a+arc_point,throwing*right);
				float shelter_arm=shield_head*(1.-right)*(1.-throwing);
				b=mix(b,a+chest*vec3(.034,.256,.059),shelter_arm);
				b=mix(b,vec3(.603+.121*shoulder_up,.234+.346*shoulder_up,.255*side),haul);
				b=mix(b,vec3(-.069*heading,.158+.075*shoulder_up,.339*side),trail_body);
				b.y=max(.095,b.y);
				vec3 joint0=(a+b)*.5+vec3(-.111,-.197,.084*side);
				vec3 pole=mix(vec3(-.18,-.98,-.31),vec3(-.51,-.89,.59+.41*style),right);
				pole=elbow_plane(pole,right,mount*(1.-wrist),ground,style);
				carry_arm(b,pole,a,right,held_carry,burden,phase,run);
				pole+=right*vec3(-.38,.38,.32)*bolt.y;
				pole+=vec3(-.42,.34,side*.59)*rack_weight(profile,right,refill.x)*handling;
				pole=mix(pole,vec3(.24,-.99,-.69),pocket*(1.-right));
				pole=mix(pole,vec3(-.41,-.91,-.58),touch.w);
				joint0=mix(joint0,joint(a,b,.316,.329,pole),max(max(focus,handling),max(max(touch.w,hand_load),carry_amount(held_carry)))*(1.-unavailable));
				joint0=mix(joint0,a+chest*vec3(.223,.11,-.167),shelter_arm);
				joint0.y=max(.082,mix(joint0.y,.092,catch0.y*(1.-right)*(1.-handling)*(1.-throwing)*.79));
				if(part<4.5)segment(p,n,vec3(.0,1.433,.232*side),a,joint0,.298);
				else segment(p,n,vec3(.0,1.135,.232*side),joint0,b,.302);
			}else if(part<7.5){
				float tag=round(UV2.x);
				light=tag==24.?1.:0.;
				if(tag>=26.)handle_part(p,n,tag,profile,refill.x,handling,ground,bolt);
				if(profile<=1.)p.yz*=.844;
				if(light>.5)p=vec3(UV2.y,.036,0.)+(p-vec3(UV2.y,.036,0.))*hand.y*focus;
				vec3 pos=mix(holder+orient*p,hip+chest*vec3(-.29,.095,-.23)+lean(1.19)*p,work);
				if(tag==32.)sling_contact(pos,metric,ledge,lip,other.x*focus*free_grip);
				vec3 sling=mix(vec3(drift,.074,.55*lie),vec3(-.12*heading,.141+.071*shoulder_up,.37*sign(lie)),trail_body);
				sling=mix(sling,vec3(.86,.074,.46),elbow_loss*(1.-trail_body));
				float drift_yaw=tilt+2.35*(fract(float(row)*.618034)-.5);
				mat3 released=spin(drift_yaw*(1.-trail_body))*cant_gun(1.52*sign(lie));
				p=mix(pos,sling+released*p,mix(fall,smoothstep(.06,.514,hand.z),limp_run));
				n=orient*n;
			}else{
				float show_item=part>8.5?1.-step(.5,action):step(.5,action)*(1.-step(1.5,action));
				p=vec3(.65,.073,.22)+p*show_item*work*(1.-haul);
			}
		}
	}
	if(hand.z>.0)physical_pose(p,n,row,part,side,round(UV2.x),VERTEX,NORMAL,pain,texelFetch(pose_palette,ivec2(12,row),0).x,hurt_side);
	VERTEX=p;
	NORMAL=n;
}
void fragment(){
	vec3 tone=COLOR.rgb*(.94-.086*weather.y);
	tone=wound_colour(tone,.0,injury_state,injury_uv);
	ALBEDO=tone;
	ROUGHNESS=1.;
	EMISSION=.084*tone+vec3(.018,.021,.027)*winter+light*vec3(1.,.51,.055);
}
