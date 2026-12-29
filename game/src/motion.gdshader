shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
#include "res://src/fall_motion.gdshaderinc"
#include "res://src/dressing.gdshaderinc"
#include "res://src/rest_pose.gdshaderinc"
#include "res://src/locomotion.gdshaderinc"
#include "res://src/weapon_carry.gdshaderinc"
#include "res://src/handling.gdshaderinc"
#include "res://src/neck.gdshaderinc"
#include "res://src/lookout.gdshaderinc"
#include "res://src/ragdoll.gdshaderinc"
uniform float winter=0.;
uniform vec3 weather=vec3(1.,0.,0.);
uniform float elapsed=0.;
uniform sampler2D pose_palette:filter_nearest,repeat_disable;
uniform sampler2D flecks:repeat_enable,filter_linear_mipmap;
varying vec3 cloth_coord;
varying float fabric;
varying float soil;
varying float identity;
varying vec3 local;
varying float damp;
varying float grime;
varying float category;
const float TWOPI=6.28318530718;

// Local +X is forward. Matrices rotate rigid sections around anatomical joints.
mat3 pitch(float a){
	float c=cos(a),s=sin(a);
	return mat3(vec3(c,s,0.),vec3(-s,c,0.),vec3(0.,0.,1.));
}
mat3 twist(float a){
	float c=cos(a),s=sin(a);
	return mat3(vec3(c,0.,s),vec3(0.,1.,0.),vec3(-s,0.,c));
}
mat3 roll(float a){
	float c=cos(a),s=sin(a);
	return mat3(vec3(1.,0.,0.),vec3(0.,c,s),vec3(0.,-s,c));
}
void bone(inout vec3 p,inout vec3 n,vec3 origin,vec3 a,vec3 b,float span){
	vec3 y=normalize(a-b);
	vec3 x=normalize(cross(y,abs(y.z)<.981?vec3(0.,0.,1.):vec3(1.,0.,0.)));
	mat3 basis=mat3(x,y,cross(x,y));
	vec3 d=p-origin;
	d.y*=clamp(length(a-b)/span,.87,1.34);
	p=basis*d+a;
	n=basis*n;
}
// Ground stroke at constant speed, then a flexed recovery with zero
// vertical speed at the ends. Used for opposite elbow / knee pairs.
float pull_stroke(float x){
	float back=smoothstep(.48,.97,x);
	return .22175-.887*min(.5,x)+.4435*back-.029*sin(TWOPI*clamp((x-.5)*2.,0.,1.));
}
void vertex(){
	vec3 p=VERTEX,n=NORMAL;
	float limb=round(mod(UV.x,16.));
	float side=sign(UV.y);
	bool medic=UV.x>15.5;
	float mat_id=round(UV2.x);
	bool upper=upper_neck(limb,mat_id,VERTEX.y);
	float id=INSTANCE_CUSTOM.y;
	// Packed game class shares the instance stream with the pose flag.
	float profile=floor(INSTANCE_CUSTOM.z*.125);
	float role=floor(mod(INSTANCE_CUSTOM.z,8.));
	bool dig=role==1.;
	bool porter=role==2.;
	bool brace=role==3.;
	bool ducking=role==4.||role==5.;
	float phase=INSTANCE_CUSTOM.x;
	int row=int(INSTANCE_CUSTOM.w);
	vec4 motion=texelFetch(pose_palette,ivec2(0,row),0);
	vec4 rescue=texelFetch(pose_palette,ivec2(23,row),0);
	float haul=rescue.g;
	float trail_body=rescue.b;
	float shoulder_up=rescue.a;
	vec4 layer=texelFetch(pose_palette,ivec2(1,row),0);
	vec4 hands=texelFetch(pose_palette,ivec2(2,row),0);
	vec4 pulse=texelFetch(pose_palette,ivec2(3,row),0);
	vec4 attention=texelFetch(pose_palette,ivec2(6,row),0);
	vec4 step_data=texelFetch(pose_palette,ivec2(7,row),0);
	vec4 weight_shift=texelFetch(pose_palette,ivec2(8,row),0);
	vec4 trail=texelFetch(pose_palette,ivec2(9,row),0);
	vec4 shelter=texelFetch(pose_palette,ivec2(15,row),0);
	vec4 exchange=texelFetch(pose_palette,ivec2(16,row),0);
	vec3 follow=(trail.xyz*255.-vec3(127.))/127.;
	float head_turn=(attention.x*255.-127.)/116.;
	float reply=attention.y;
	float passing=attention.z;
	float pivot=step_data.x;
	float check=(step_data.w*255.-127.)/127.;
	float surge=pulse.r*(255./127.)-1.;
	float effort=pulse.g;
	float stress=pulse.b;
	float forward=pulse.a*(255./127.)-1.;
	float walk=motion.x;
	float run=motion.y;
	float swivel=motion.z*(255./127.)-1.;
	float slide=motion.w*(255./127.)-1.;
	// Separate clocks for balance loss, pelvic contact, shoulder contact and
	// the last settling motion. All are functions of one interpolated sample.
	vec4 arrival=texelFetch(pose_palette,ivec2(10,row),0);
	vec4 reaction=texelFetch(pose_palette,ivec2(11,row),0);
	vec4 care=texelFetch(pose_palette,ivec2(12,row),0);
	vec4 contact_pose=texelFetch(pose_palette,ivec2(13,row),0);
	float fall=hands.z;
	float down=smoothstep(.005,.93,fall);
	float recoil0=reaction.r;
	float glance0=(reaction.g*255.-127.)/127.;
	float shrink=reaction.b;
	float parting=reaction.a;
	float shallow=care.x;
	float guard=care.y;
	float tend=care.z;
	float returning=step(.5,care.w);
	// Torso, arm, leg and shoulder. One channel is active at a time.
	vec4 pain=texelFetch(pose_palette,ivec2(21,row),0);
	vec2 response=texelFetch(pose_palette,ivec2(20,row),0).ba;
	float hurt_side=response.x*2.-1.;
	float same_side=step(.0,side*hurt_side);
	float wince_lag=response.y;
	float alive=contact_pose.w;
	float helper_turn=(contact_pose.z*255.-127.)/127.;
	// Variant, loaded side, weight protection and the next glance.
	vec4 movement=texelFetch(pose_palette,ivec2(14,row),0);
	float falling_side=mix(-1.,1.,movement.y);
	float code=round(movement.r*255.);
	float form=mod(code,8.);
	float fatal=step(8.,code);
	vec3 contacts=fall_contacts(fall,form,fatal,arrival.y,arrival.z);
	float curl=float(form==0.);
	float sitting=float(form==1.);
	float kneefirst=float(form==2.);
	float stumble=float(form==3.);
	float shoulderfall=float(form==4.);
	float folded=float(form==5.);
	float lowfall=float(form==6.);
	float outreach=float(form==7.);
	float decline=1.-returning;
	float lower=smoothstep(.0,.96,fall);
	float travel_in=arrival.z;
	float already_low=smoothstep(.12,.78,arrival.y);
	float side_fall=1.-smoothstep(.06,.38,abs(arrival.w-.5));
	float forward_fall=step(.75,arrival.w);
	float fall_dir=mix(-1.,1.,forward_fall);
	float variation=fract(id*.581314+.17);
	float kneeling=arrival.x*(1.-already_low);
	// A recovery uses a plant, a push and a knee-under-hip transition.
	// Avoid replaying the initial collapse in reverse.
	float up=returning*(1.-fall);
	float planting=smoothstep(.015,.25,up)*(1.-smoothstep(.57,.915,up));
	float knee_in=sin(PI*smoothstep(.19,.984,up));
	float buckle=(1.-.49*fatal)*smoothstep(.0,.159,fall)*(1.-smoothstep(.19,.54,fall))*(1.-already_low)*(1.-returning);
	float slump=.029*variation-.048*kneeling-.014*travel_in;
	// A seated collapse loads the pelvis before the back. A knee or a palm
	// can interrupt the descent; a prone body has no vertical drop to replay.
	float knee_brake=(1.-.84*fatal)*(kneefirst+curl)*sin(PI*smoothstep(.034,.725,fall))*decline;
	float drift_roll=shoulderfall*smoothstep(.31,.928,fall);
	float catch_arm=outreach*sin(PI*smoothstep(.155,.88,fall))*decline*(1.-fatal);
	float loss=sin(PI*smoothstep(.09,.72,fall))*decline;
	float sitting_load=sitting*loss*(1.-.63*fatal);
	float rolling=(.48*shoulderfall+.21*curl+.165*stumble)*sin(PI*smoothstep(.11,.9,fall))*decline;
	float hips_down=mix(contacts.x,1.-smoothstep(.32,.954,up),returning);
	float chest_down=mix(contacts.y,1.-smoothstep(.155,.78,up),returning);
	float curve=sin(PI*smoothstep(.061,.676,fall))*(1.-returning);
	float impact=contacts.z*decline;
	float settle_head=(1.-fatal)*sin(PI*smoothstep(.772+slump,.992+slump,fall))*(1.-returning);
	float sprawl=falling_side*(.079+.28*side_fall+.117*travel_in+.14*variation+.25*drift_roll+.10*stumble);
	float knee_draw=.32*curl+.21*folded+.126*kneefirst+.122*lowfall;
	float clutch=guard*(.45+.55*smoothstep(.06,.81,alive));
	float effort_lift=alive*(1.-guard)*(.047+.085*lowfall);
	float side_roll=side_fall*smoothstep(.3,.859,fall);
	float brace_hit=(1.-already_low)*(1.-returning)*sin(PI*smoothstep(.013,.534,fall));
	float prone_input=layer.y;
	float prone=smoothstep(.012,.98,prone_input);
	vec4 strike=texelFetch(pose_palette,ivec2(24,row),0);
	vec4 stain_data=texelFetch(pose_palette,ivec2(25,row),0);
	vec3 site=place_injury(VERTEX,limb,hurt_side,round(strike.x*255.),stain_data);
	injury_state=stain_data*site.z;
	injury_uv=site.xy;
	vec3 hit_turn=hit_rotation(strike,recoil0,hurt_side,prone);
	vec2 slip=grip_loss(strike,hurt_side,prone);
	float weak_leg=float(round(strike.x*255.)==2.)*strike.y;
	float sag=weak_leg*(1.-prone)*(1.-hips_down);
	float slack=fatal*decline;
	float limp_run=slack*travel_in*(stumble+outreach);
	float elbow_loss=lowfall*already_low*smoothstep(.063,.435,fall);
	float rising=max(0.,-follow.z);
	float fold=smoothstep(.092,.91,layer.x);
	float sit=mix(fold,layer.x,porter?1.:0.)*(1.-smoothstep(.44,.84,fall));
	sit=max(sit,knee_in*.89);
	float sink=smoothstep(.055,.972,prone_input);
	float gather=sin(PI*sink);
	float knee_bend=sin(PI*sit)*(1.-prone);
	float push=weight_shift.x*(1.-prone);
	float stop_load=weight_shift.y*(1.-prone);
	float bank=(weight_shift.b*255.-127.)/127.;
	float change=(weight_shift.a*255.-127.)/127.;
	float low=layer.z*(1.-prone)*(1.-down);
	// A local startle is independent of a work pose. Its upper-body
	// motion can also play while the lower body is already kneeling.
	float startle=ducking?layer.a*(1.-down)*(1.-.84*prone):0.;
	float away=startle*(role==4.?-1.:1.);
	float work=ducking?0.:layer.a*(1.-down);
	// The eyes move first, followed by the shoulders and finally the hands.
	// Keep the focus blend independent of the brief action accents.
	float ready=hands.x*(1.-down)*(1.-smoothstep(.0,.68,work));
	// Timing variation curves through the endpoints, so adjacent actors
	// do not reach the apex together and a mid-lift reversal stays continuous.
	float seed=fract(id*.618034+.321);
	ready+=.69*(seed-.5)*ready*(1.-ready);
	float attention_pose=smoothstep(.012,.664,ready);
	float align_body=smoothstep(.066,.812,ready);
	float aim=smoothstep(.137,.956,ready);
	float settled=smoothstep(.48,.984,ready);
	// Both grips close before the stock seats, and stay closed through
	// small corrections. Recoil and pointing do not release the fingers.
	float join_pose=smoothstep(.095,.62,ready)*(1.-smoothstep(.0,.36,fall));
	float driven=aim*(1.-prone);
	float transition=fract(INSTANCE_CUSTOM.z)*2.;
	vec2 bolt=bolt_track(transition)*aim;
	float wrist_curve=bolt_contact(transition)*aim;
	float cycle_lean=(.21*wrist_curve+.51*bolt.x+.28*bolt.y)*(1.-prone*.64);
	float beat=1.-hands.y;
	vec3 impulse=firing_response(beat,aim);
	float kick=impulse.x;
	float echo=impulse.y;
	float recovery=impulse.z;
	float flinch=brace?work:0.;
	float interrupt=(1.-smoothstep(.07,.92,aim))*(1.-prone);
	float glance_turn=glance0*(.45+.55*interrupt);
	float reflect=parting*(.25+.75*interrupt);
	float reflex=(.61*shrink+.32*recoil0)*(1.-prone)*(1.-down);
	float signal_motion=(hands.w*(255./127.)-1.)*(1.-work)*(1.-aim)*(1.-prone)*(1.-down);
	float wave=smoothstep(.02,1.,signal_motion);
	float living=(1.-work)*(1.-prone)*(1.-down);
	float edge_roll=(shelter.r*255.-127.)/127.*living;
	float offer=exchange.g*living*(1.-aim);
	float partner_look=(exchange.r*255.-127.)/127.*living*(1.-aim);
	float listen=exchange.b*living;
	float poised=exchange.a*living;
	// Settle onto the heels and fold below the cap. A brief startle
	// should not lift a crouched body out of this resting position.
	float low_rest=shelter.b*(1.-smoothstep(.0,.94,shelter.g))*(brace?(1.-prone)*(1.-down):living);
	// These are continuous, mutually blended body silhouettes. No timing
	// comes from the render frame, so a distant actor keeps the same feet.
	vec4 base_shape=texelFetch(pose_palette,ivec2(17,row),0)*living;
	vec4 alternate=texelFetch(pose_palette,ivec2(18,row),0)*(1.-work)*(1.-down);
	vec4 wall_data=texelFetch(pose_palette,ivec2(19,row),0);
	float tall=base_shape.x;
	float lunge=base_shape.y;
	float squat=base_shape.z;
	float paired=base_shape.w;
	float resting=alternate.x*(1.-prone);
	// Lift out of the tuck, set the fore-end down, then bring the cheek in.
	// Body weight and arm recoil have different attack and return times.
	vec4 feet=texelFetch(pose_palette,ivec2(26,row),0);
	vec3 sole=wall_base(feet,side);
	float planted_wall=max(resting,sole.x*living);
	float wall_swing=4.*sole.x*(1.-sole.x)*living;
	float bearing=smoothstep(.34,.97,resting)*smoothstep(.74,.99,shelter.g);
	float laying=sin(PI*resting)*aim;
	float forward_load=cover_weight(resting,kick,recovery);
	float reverse_knee=alternate.y*(1.-prone);
	float on_side=alternate.z*prone;
	float rolling_shot=alternate.w*living;
	float top=wall_data.r*(255./127.);
	float over=wall_data.g;
	float jump=smoothstep(.0,.22,over)*(1.-smoothstep(.74,1.,over))*(1.-down);
	float airborne=smoothstep(.06,.42,over)*(1.-smoothstep(.62,.939,over));
	float scale_y=max(.9,length(MODEL_MATRIX[1].xyz));
	vec4 edge_pose=texelFetch(pose_palette,ivec2(27,row),0);
	vec3 lip=edge_pose.rgb;
	vec4 ledge=texelFetch(pose_palette,ivec2(29,row),0);
	vec2 metric=vec2(max(.9,length(MODEL_MATRIX[0].xyz)),scale_y);
	float duck_lip=cover_fold(lip,scale_y,low_rest);
	float wall_height=wall_data.a*(255./127.);
	float above=(wall_height-(wall_height-.19)*airborne)/scale_y;
	float wall_x=(wall_data.b*255.-127.)/(70.*scale_y);
	sit*=1.-jump;
	float wall_turn=(shelter.a*255.-127.)/127.*living*(1.-aim);
	float close_in=max(abs(wall_turn),low_rest)*(1.-offer);
	float over_wall=shelter.b*shelter.g*living*aim;
	float strap=smoothstep(.02,1.,-signal_motion);
	float job=porter||brace?0.:work;
	float speed=walk*(1.-down);
	float upright=(1.-prone)*(1.-down)*(1.-work)*(1.-aim);
	float checking=(movement.a*255.-127.)/127.*upright;
	float sore=movement.b*upright*(1.-smoothstep(.03,.82,abs(signal_motion)));
	float squeeze_body=passing*upright;
	float tuck=check*squeeze_body;
	float shift=(step_data.b-step_data.g)*pivot;
	float brake=max(0.,-surge);
	float step_bend=sin(phase);
	float side_wave=cos(phase);

	float stillness=down*(1.-alive);
	float local_clock=stillness>.999 ? 0. : elapsed;
	float t=local_clock*(.937+.116*seed)+id*.857;
	float calm=(1.-speed)*(1.-work)*(1.-prone)*(1.-down)*(1.-aim);
	float labor=sin(t*(dig?4.7:3.85));
	// Short movements to check on a person, with time spent holding still.
	float care_wave=sin(1.78*t+.41*sin(2.69*t));
	float assist_change=smoothstep(.13,.96,care_wave);
	float ease=tend*(.72+.28*assist_change);
	labor=mix(labor,.32+.33*assist_change,tend);
	float breath_phase=t*2.39+effort*1.1;
	float pant=sin(breath_phase)*.62+sin(2.*breath_phase-.46)*.38;
	float breathing=(.011+.006*low+.017*effort)*pant*(1.-down)*(1.-speed*.63)*(1.-aim*.51);
	// A subtle weight transfer never resets at the beginning of a new action.
	float poise=driven*(.71*sin(breath_phase-.23)+.29*sin(1.46*t+.31));
	float accent=(.80+.19*seed)*echo-.163*recovery;
	poise*=1.-.72*bearing;
	breathing*=1.-.52*bearing;
	// Arms trail a pelvis shifting across the support leg. Heel contact
	// causes loading, extension and push-off with a short flight on runs.
	float support=gait_support(run);
	float swing_phase=phase-PI*support;
	float flight=gait_flight(run);
	float load=cos(swing_phase);
	float favour=sore*speed*smoothstep(-.38,.79,falling_side*load);
	float pant_guard=sore*(.78+.22*sin(breath_phase));
	float style=.84+.26*seed;

	vec4 toss=texelFetch(pose_palette,ivec2(22,row),0);
	float throwing=toss.r*(1.-work)*(1.-down)*(1.-jump);
	float shield_head=rescue.r*(1.-work)*(1.-down)*(1.-jump)*(1.-throwing);
	vec2 refill=texelFetch(pose_palette,ivec2(20,row),0).rg;
	float unavailable=max(max(work,down),max(jump,max(throwing,shield_head)));
	float handling=draw_in(refill,aim,unavailable,profile);
	float operate=handling*rack_travel(profile,refill.x)*(profile>=2.?1.:0.);
	float pocket=rear_grasp(profile,resting,prone,aim,(1.-unavailable)*(1.-handling)*(1.-on_side));
	// Carry the stepping leg through a low run. When speed drops to zero
	// the same foot stays forward while the opposite knee takes the load.
	float free_base=(1.-work)*(1.-down)*(1.-jump)*(1.-max(haul,trail_body));
	free_base*=1.-clamp(max(feet.x,resting)+tall+lunge+squat+paired+reverse_knee,0.,1.);
	vec4 stance_data=texelFetch(pose_palette,ivec2(28,row),0);
	float lead_boot=stance_data.x*255.<126.5?-1.:1.;
	vec4 transfer=stance_sample(stance_data,free_base);
	float dive=transfer.y*(1.-transfer.z);
	float footing=living*(1.-jump)*(1.-max(haul,trail_body))*(1.-max(planted_wall,low_rest));
	vec4 decel=load_sample(weight_shift,trail,speed,footing);
	float dip=gather_sink(sit,prone,transfer.w)*footing;
	vec2 catch0=prone_catch(prone_input,dive,transfer.z)*free_base;
	float palm=floor_load(prone_input,transfer);
	float brace_arm=palm*free_base;
	float trunk=chest_drop(prone_input,transfer);
	float underfoot=sit*transfer.w;
	float travel=speed*(1.-prone)*(1.-.93*(sit-underfoot))*(1.-pivot);
	float running=run*travel;
	float sprint=running*free_base*(1.-aim)*(1.-handling);
	float dash=flight*travel*free_base*(1.-aim)*(1.-handling);
	float can_carry=free_base*(1.-max(close_in,low_rest))*(1.-handling)*(1.-max(throwing,shield_head));
	vec4 carry=carry_weights(texelFetch(pose_palette,ivec2(30,row),0),can_carry,ready,prone_input);
	vec4 held_carry=carry*(1.-aim);
	int family=carry_by_kit[int(profile)];
	float burden=carry_mass(family);
	float gather_leg=knee_bend*free_base*(1.-transfer.w);
	float stance_load=transfer.x*gather_leg*(smoothstep(.21,.64,sit)*2.-1.);
	float gathered=aim*(1.-prone)*(1.-down)*(1.-work);
	float walk_focus=gathered*travel;
	float side_base=abs(slide)*gathered;
	float back_step=max(.0,-forward)*walk_focus;
	float crossing=side_base*travel;
	float crawl=speed*prone;
	float crawl_wave=sin(phase-.03);
	float twist_crawl=cos(phase-.08);
	float reach_swing=cos(phase-.15)*travel;
	float weight=(.047-.023*run)*travel*load+.024*calm*sin(t*.97)+.021*slide-.02*swivel;
	// Double-support rise in a walk, suspension and landing in a run.
	float bob=travel*gait_rise(swing_phase,flight,run);
	bob*=1.-.49*walk_focus;
	float landing=travel*smoothstep(.08,.97,cos(2.*swing_phase+.17+.32*flight));
	vec3 drive_step=gait_drive(swing_phase,transfer.w,travel,flight,low,sit,aim,free_base);
	float compression=(.018+.015*run)*travel+.013*landing*flight+.023*abs(swivel);
	weight+=.079*shift+.046*tuck+.055*knee_bend*(1.-align_body)*(1.-free_base);
	weight+=.077*stance_load+.022*transfer.x*sit*(1.-prone);
	compression+=.047*squeeze_body+.021*abs(shift)+.041*push+.016*trail.w;
	// Lead with the hips on the way down. On the way up load the planted leg
	// before the trunk comes upright. The knee stays down through the reach.
	compression+=.044*walk_focus+.039*crossing+.023*back_step;
	weight+=.033*load*crossing+.023*slide*walk_focus;
	float hip_y=.909+breathing*.32+(bob-compression)*(1.-.86*sit)-.396*sit-.126*low*(1.-sit)*(1.-.58*running);
	hip_y+=.182*underfoot+.053*dive*gather-.022*gather_leg+drive_step.y;
	hip_y-=.034*knee_bend+.025*max(change,.0)*(1.-prone);
	hip_y=mix(hip_y,.192+.036*crawl*sin(2.*phase-.67),smoothstep(.19,.984,prone_input));
	hip_y+=gather*(.029+.017*dive+.055*transfer.z);
	// Flex through the elbows on landing. Settle only after the ribs arrive.
	hip_y-=.028*dive*sin(PI*smoothstep(.67,.997,prone_input));
	hip_y-=buckle*(.139-.096*arrival.x);
	hip_y-=.078*reflex+.045*reflect+.044*ease;
	hip_y-=.118*low_rest+.055*duck_lip;
	// Carry the weight down from the original base of support, even as the
	// legs are freed to fold. The outside hip makes the first ground contact.
	hip_y=min(hip_y,mix(.946,mix(.946-.404*arrival.x,.216,already_low),smoothstep(.0,.25,fall)));
	hip_y=mix(hip_y,.177+.039*side_fall+.018*(1.-forward_fall),hips_down);
	hip_y-=.021*impact;
	hip_y+=.025*planting-.054*favour-.016*pant_guard;
	hip_y-=.047*knee_brake+.026*sitting_load;
	hip_y+=.034*catch_arm+.019*clutch+.017*effort_lift;
	float fore=-.044*sit-.043*low-.044*job+.052*push+drive_step.x;
	fore+=dash*(.012-.012*sin(2.*swing_phase+.29));
	fore-=.158*low_rest;
	fore+=.047*back_step-.039*walk_focus;
	fore+=knee_bend*(.028+.115*rising)+.129*gather-.031*crawl*sin(phase*2.);
	fore+=gather_leg*(.147*rising-.086)+gather*(.041*dive-.075*transfer.z);
	float cross_weight=weight*(1.-prone)+.068*crawl*twist_crawl+.024*sit*(1.-prone)*(1.-align_body)-gather*(.041+.057*palm);
	float coast=.198*travel_in*smoothstep(.0,.681,fall);
	fore+=.158*coast*stumble-.119*sitting_load-.08*knee_brake+.068*catch_arm;
	fore+=travel_in*.07*loss*(1.-already_low);
	fore+=.308*coast+fall_dir*.124*hips_down-.084*buckle+.091*ease-.032*reflex;
	fore+=fall_dir*(.074*curve-.035*impact)-.069*planting;
	cross_weight-=falling_side*(.049*sore+.061*favour);
	vec3 hip=vec3(fore,hip_y,cross_weight*(1.-down)+falling_side*(.084*curve+(.097+.09*side_fall)*hips_down)-.07*glance_turn);
	hip.z+=falling_side*(.129*rolling+.105*drift_roll);
	// The planted feet support different centres of mass. A crouch has
	// two flat soles. A double kneel loads both knees, never the heels.
	hip=mix(hip,vec3(.006,.894+.003*pant,.0),.90*tall);
	hip=mix(hip,vec3(.107,.735+.004*pant,.057*lead_boot),lunge);
	hip=mix(hip,vec3(-.133,.405+.006*pant,.016),squat);
	hip=mix(hip,vec3(-.076,.489+.004*pant,.006),paired);
	hip=mix(hip,vec3(-.104,.43+.004*pant,-.055),reverse_knee);
	hip+=vec3(.042,.045,.112)*on_side;
	hip+=vec3(-.06,-.058,.056)*rolling_shot;
	hip=mix(hip,vec3(.016,.58-.139*airborne,.091),jump);
	// Shift onto the other foot. Keep both soles planted through the dip.
	hip.y-=sag*(.135-.091*sit);
	hip.z-=hurt_side*.081*sag;
	float torso_angle=-.052-(.129*run+.065)*travel-.102*push-.048*max(.0,follow.x)+drive_step.z;
	torso_angle+=.017*landing-.035*effort-.161*sit-.288*low*(1.-.86*sit)*(1.-.60*running)+breathing-.26*flinch;
	torso_angle-=.103*squeeze_body+.044*reply+.041*abs(shift)+.13*knee_bend;
	torso_angle+=.025*cycle_lean+.038*accent-.41*job*(.69+.31*labor);
	torso_angle-=align_body*(.11-.055*sit)+.004*poise;
	if(porter)torso_angle=mix(torso_angle,-.04-.37*sit,work);
	torso_angle-=.147*gather_leg+.106*underfoot+(.053+.062*seed)*sprint;
	// The load comes forward after impact. Let the chest follow the
	// pelvis with a delay instead of rotating the rifle with the knees.
	torso_angle-=dash*(.046*(1.-low)+.027*cos(2.*swing_phase-.28));
	torso_angle=mix(torso_angle,-1.322+.038*crawl*cos(phase*2.),trunk);
	torso_angle+=gather*(.062*(1.-dive)+.117*transfer.z-.114*dive);
	torso_angle+=.124*buckle*(1.-travel_in)-.169*curve*(1.-already_low);
	torso_angle-=.224*reflex+.099*reflect+.346*ease+.071*brace_hit;
	torso_angle-=.198*knee_brake+.131*sitting_load+.094*pant_guard+.092*favour;
	torso_angle-=(.29*stumble+.174*outreach+.12*travel_in-.153*limp_run)*loss*(1.-already_low);
	torso_angle-=startle*(.204-.076*sit);
	float recline=1.579+.019*side_fall-.018*forward_fall;
	torso_angle=mix(torso_angle,-fall_dir*recline,chest_down);
	torso_angle+=fall_dir*(.041*impact-.027*sin(PI*smoothstep(.56+slump,.782+slump,fall))*decline);
	torso_angle+=fall_dir*(.037*shallow+.124*guard+.188*planting)-.223*knee_in;
	// Opposed rotation. At right contact the right hip is forward while
	// that shoulder is trailing. Delayed rotation keeps the pack from locking.
	torso_angle+=fall_dir*(.103*effort_lift+.037*clutch);
	float yaw=((.09+.041*run)*reach_swing*style+.159*swivel+.152*slide+.051*calm*sin(t*1.06)+.135*job*labor)*(1.-down);
	yaw+=.165*crawl*twist_crawl+.113*gather;
	yaw+=.463*tuck+.138*head_turn*upright-.066*shift;
	yaw+=.049*sin(t*1.12+.87)*calm*(.4+effort);
	yaw+=align_body*(1.-.84*prone)*(.173+.086*seed+.022*accent)+.006*poise;
	// A planted sole drives the pelvis. Carry only part of that rotation
	// through the chest, keeping both wrists on the same animated frame.
	yaw+=.028*sprint*cos(phase-.35)+.095*brace_arm;
	yaw-=walk_focus*(.086*reach_swing+.097*slide);
	torso_angle+=walk_focus*(.091*run+.048*landing)+.068*back_step;
	if(porter)yaw*=.26;
	float tilt_body=.085*swivel-.042*load*travel+.022*slide+.135*tuck+.05*shift;
	tilt_body+=walk_focus*(.038*load-.046*slide)+.034*back_step*load;
	tilt_body+=.055*stance_load-.051*brace_arm+.012*sprint*load;
	tilt_body+=.152*crawl*crawl_wave-.12*palm;
	yaw+=.431*glance_turn+falling_side*.167*brace_hit+tend*(.082-.164*assist_change);
	yaw+=.153*checking-.11*falling_side*favour;
	float bolt_hold=wrist_curve;
	if(profile==1.) {
		bolt=mix(bolt,loader_bolt(refill.x),handling);
		bolt_hold=mix(wrist_curve,loader_grasp(refill.x),handling);
	}
	float study=check_hand(refill.x,profile)*handling;
	torso_angle-=.24*shield_head*(1.-prone);
	tilt_body-=.13*shield_head;
	yaw+=throwing*(.37*toss.g-.68*toss.b)*(1.-.56*prone);
	torso_angle+=throwing*(.19*toss.b-.069*toss.g);
	yaw+=.115*away;
	tilt_body+=.142*away;
	yaw=mix(yaw,sprawl,smoothstep(.16,.88,fall));
	yaw+=falling_side*(rolling+.17*sitting_load+.111*knee_brake);
	yaw+=.081*helper_turn+.117*falling_side*planting;
	tilt_body+=falling_side*.151*curve+.082*glance_turn+.043*ease;
	tilt_body=mix(tilt_body,falling_side*(.099+.79*side_roll+.133*seed+.126*guard),chest_down);
	tilt_body+=falling_side*(.146*curve-.095*impact+.193*rolling+.192*drift_roll);
	tilt_body+=falling_side*(.32*already_low+.23*side_fall)*loss;
	tilt_body+=falling_side*(.105*pant_guard-.118*favour+.18*curl*chest_down-.084*folded*chest_down);
	// The pelvis stays over the planted feet. The ribcage moves first;
	// the neck and both hand targets inherit its offset.
	tilt_body+=.398*edge_roll+.064*partner_look;
	yaw+=.28*partner_look-.116*edge_roll+.38*wall_turn;
	torso_angle-=.093*abs(wall_turn)+.084*over_wall;
	torso_angle-=.11*poised+.486*low_rest+.045*listen;
	torso_angle=mix(torso_angle,-.111,tall);
	torso_angle=mix(torso_angle,-.458,lunge);
	torso_angle=mix(torso_angle,-.501,squat);
	torso_angle=mix(torso_angle,-.112,paired);
	torso_angle=mix(torso_angle,-.535,reverse_knee);
	torso_angle+=.261*on_side-.102*rolling_shot;
	torso_angle=mix(torso_angle,cover_bend(top,seed)+.046*echo-.014*recovery,resting);
	// Pivot the weapon inboard on a reload without lifting the helmet.
	torso_angle+=.294*handling*low_rest-.171*duck_lip-abs(study)*(.064-.06*prone);
	yaw+=(.088*study-.39*operate*handle_side(profile))*(1.-prone);
	// Brace with the forward shoulder, then roll the elbows inward as
	// the load transfers from the palms onto a planted weapon.
	tilt_body+=.073*pocket-.047*operate;
	torso_angle+=.049*pocket*(1.-prone);
	tilt_body-=.081*study;
	yaw+=resting*(.039+.086*seed);
	yaw+=(.067*cycle_lean+.041*bolt.y*(1.-handling)+.026*accent)*(1.-.79*prone);
	tilt_body+=resting*rest_bank(seed,laying);
	hip+=brake_weight(feet)*living;
	// Brake at the hips, let the shoulders travel on, then absorb the
	// remaining descent on the off hand and forearm in that order.
	hip+=weight_shift_at(decel,transfer.x,sit,dip);
	hip+=vec3(.047*catch0.x-.016*catch0.y,-.034*catch0.x-.028*catch0.y,-.031*catch0.x);
	torso_angle+=(.047*decel.x-.178*decel.y-.052*abs(decel.z)-.111*dip)*(1.-.56*aim);
	torso_angle+=-.085*catch0.x+.032*catch0.y;
	yaw+=(.112*decel.z-.16*decel.w)*(1.-.84*aim);
	tilt_body+=.243*decel.z-.079*transfer.x*decel.x-.061*catch0.x+.042*catch0.y;
	hip.x+=forward_load-.067*low_rest;
	float shuffle=(edge_pose.a*255.-127.)/127.*living;
	hip.z+=(.026*resting-.039*shuffle)*(feet.y*2.-1.)-.017*low_rest;
	yaw+=.075*tall-.20*lunge+.172*reverse_knee-.11*paired;
	tilt_body+=.057*lunge-.09*reverse_knee+.10*rolling_shot*slide;
	torso_angle=mix(torso_angle,-.94+.291*airborne,jump);
	yaw=mix(yaw,-.49*airborne,jump);
	tilt_body-=.344*jump;
	torso_angle+=fall_dir*(.257*pain.x+.087*pain.z+.13*pain.w+.058*wince_lag);
	tilt_body+=hurt_side*(.26*pain.y+.43*pain.w+.13*pain.x);
	yaw+=hurt_side*(.19*pain.w+.08*pain.z+.062*wince_lag);
	torso_angle+=hit_turn.x;
	torso_angle-=.146*limp_run*sin(PI*smoothstep(.0,.452,fall));
	yaw+=hit_turn.y;
	tilt_body+=falling_side*.16*limp_run*sin(PI*smoothstep(.03,.715,fall));
	tilt_body+=hit_turn.z+hurt_side*elbow_loss*(.22+.12*slack);
	// A limp body settles under its own weight, with a single small
	// rotation after the shoulder has made contact.
	tilt_body+=falling_side*slack*(.071+.113*variation)*smoothstep(.58,.927,fall);
	// Ground drag is a coupled pose. Shift load onto a bent rear leg,
	// lift the upper back of the casualty and leave both heels on the snow.
	float tug=.012*cos(phase*2.)*walk*shoulder_up;
	hip=mix(hip,vec3(-.059,.455+.195*shoulder_up+tug,.025*load),haul);
	hip=mix(hip,vec3(.0,.175+.052*shoulder_up,.0),trail_body);
	torso_angle=mix(torso_angle,-.936+.218*shoulder_up+.033*load,haul);
	torso_angle=mix(torso_angle,-fall_dir*(1.526-.744*shoulder_up),trail_body);
	yaw*=1.-.94*(haul+trail_body);
	tilt_body*=1.-.86*(haul+trail_body);
	carry_shoulders(torso_angle,yaw,tilt_body,held_carry,burden,travel,phase,forward);
	vec4 bore_tip;
	vec4 bore=bore_line(pose_palette,row,bore_tip);
	float mount=smoothstep(.34,.91,ready)*(1.-unavailable)*(1.-handling);
	vec4 caution=cover_response(pose_palette,row,(1.-unavailable)*(1.-prone)*(1.-handling),ready);
	vec4 traverse=lateral_step(pose_palette,row,(1.-unavailable)*(1.-prone)*(1.-handling));
	transfer_load(hip,tilt_body,traverse,caution.x);
	vec4 glance_pose=personal_watch(pose_palette,row,down,jump,throwing,handling,aim);
	watch_shoulders(torso_angle,yaw,tilt_body,glance_pose,prone);
	cover_shoulders(torso_angle,yaw,tilt_body,caution);
	mount_chest(torso_angle,yaw,mount,resting,prone,on_side,seed,top);
	float shoulder_turn=yaw*spine_alignment(align_body,prone,down,work,jump);
	mat3 chest=twist(yaw-shoulder_turn)*roll(tilt_body)*pitch(torso_angle)*twist(shoulder_turn+(.98-.49*mount)*on_side);
	// The point of support is read from the finite wall cap. Carry the
	// torso and both hands as one frame, then solve the legs to the floor.
	float cap_hip=(top+.087)/scale_y-(chest*vec3(.0,.516,.193)).y-.091;
	hip.y=mix(hip.y,clamp(cap_hip,.379,.932),resting);
	vec3 center=hip+vec3(-.013*accent*(1.-prone),breathing*.62+.004*shallow+.014*side_roll,.004*poise);
	center+=vec3(.043*poised,-.026*abs(edge_roll),.068*edge_roll);
	vec3 shift_mount=seat_shoulder(bore,bore_tip,chest,profile,center,mount,resting,prone,travel,.068*edge_roll,kick);
	hip+=shift_mount;
	center+=shift_mount;
	vec3 waist=vec3(0.,.917,0.);
	// A shared animation frame for the head, hands and rigid accessory.
	// Keep it in character space. Recover from a turn over the last part
	// of the lift, independently of foot placement or shoulder compression.
	float target_yaw=.118*swivel*(1.-.54*settled)+.005*poise;
	float cycle_sway=.017*sin(breath_phase-.55)*align_body;
	float face_advance=.053*swivel*(1.-settled);
	float axial_sway=cycle_sway*(1.-.61*settled)*(1.-.87*bearing);
	axial_sway+=walk_focus*(.012*sin(phase-.43)+.019*slide-.011*load);
	mat3 axis_frame=twist(target_yaw+axial_sway);
	vec3 anchor_body=center+chest*vec3(.0,.516,.193);
	vec3 focus_at=anchor_body+axis_frame*vec3(.288+.019*seed-.021*prone,.091+.004*poise-.049*prone,-.076+.008*seed+.026*prone);
	focus_at+=vec3(-.016*landing,.009*load+.006*echo,-.012*load)*walk_focus;
	focus_at+=vec3(-.011*accent,.008*echo,-.006*accent);
	focus_at+=vec3(-.029,.005,-.036)*rolling_shot;
	focus_at.y=mix(focus_at.y,(top+.087)/scale_y+.003*echo,resting);
	focus_at+=vec3(-.041,.081,-.027)*laying;
	vec3 fitted=center+chest*shoulder_pocket(prone)+axis_frame*stock_vector(profile);
	focus_at=mix(focus_at,fitted,mount);
	float seat=sin(PI*smoothstep(.48,1.,ready));
	if(limb>.5 && limb<3.5){
		// During support the ankle travels backwards at the same speed as the
		// root moves forward. Toe-off and heel strike bound a curved swing.
		float r=fract(phase/TWOPI+(side<0.?.5:0.));
		float span=gait_span(run,layer.z);
		span*=1.-gathered*(.167+.265*abs(slide)+.096*max(.0,-forward));
		vec3 gait=gait_step(r,run,span,support,seed);
		gait.y*=1.-.39*sore*step(.0,falling_side*side);
		gait.y*=1.-.29*walk_focus-.22*crossing;
		vec4 anchor=texelFetch(pose_palette,ivec2(side>0.?4:5,row),0);
		float narrow=flight*max(.0,forward)*(1.-gathered);
		float toe_yaw,foot_tilt;
		vec3 foot=walking_ankle(gait,anchor,step_data,side,speed,r,support,narrow,
			vec2(forward,slide),low,side_base,swivel,1.-.47*crossing-1.42*back_step,toe_yaw,foot_tilt);
		catch_step(foot,foot_tilt,side,decel,transfer.x,run,anchor.w);
		float rear=side<0.?1.:0.;
		float back=trailing_boot(side,transfer);
		float free_foot=1.-smoothstep(.0,.49,feet.x)*living;
		kneel_step(foot,foot_tilt,side,back,sit,transfer.w,speed,prone,free_foot);
		// Separate endpoint pairs for each stance before solving the knee.
		// The two crouching heels stay flat, unlike the rear foot of a kneel.
		foot=mix(foot,vec3(-.15*side,.108,.195*side),tall);
		stride_stop(foot,foot_tilt,side,lead_boot,lunge);
		foot=mix(foot,vec3(.078-.067*side,.108,.31*side),squat);
		foot=mix(foot,vec3(-.422,.223,.212*side),paired);
		foot=mix(foot,vec3(mix(-.467,.383,rear),mix(.229,.108,rear),.215*side),reverse_knee);
		float toe_roll=rear_angle(hip.y,seed)*sole.y;
		float lift_boot=shuffle_lift(edge_pose.a,sole.y)*planted_wall;
		foot=mix(foot,cover_foot(side,seed,sole,toe_roll),planted_wall);
		foot.y+=wall_swing*mix(.044,.094,sole.y)*(1.-.86*speed)+.039*lift_boot;
		float sole_flat=clamp(tall+squat+planted_wall,0.,1.);
		// The wall owns both joints once the boot is planted. A two-knee
		// firing silhouette must not fold a shin under the forward foot.
		float free_pair=paired*(1.-planted_wall);
		float free_reverse=reverse_knee*(1.-planted_wall);
		foot_tilt=mix(foot_tilt,0.,sole_flat);
		foot_tilt=mix(foot_tilt,-1.03,free_pair);
		foot_tilt=mix(foot_tilt,-1.08*(1.-rear),free_reverse);
		foot_tilt+=toe_roll*planted_wall;
		toe_yaw=mix(toe_yaw+side*(.351*squat+.139*lunge),sole.z+.169*side,planted_wall);
		float rc=fract(phase/TWOPI+(side>0.?.5:0.));
		float fold_leg=clamp(.5+pull_stroke(rc)*2.23,0.,1.)*speed;
		float shoe_drag=slide_boot(prone_input,back,transfer);
		float slide_knee=smoothstep(.01,.91,shoe_drag);
		float clear_ground=sin(shoe_drag*PI);
		float return_leg=sin(PI*smoothstep(.5,.996,rc))*speed;
		vec3 crawling=vec3(-.846+.352*fold_leg,.19+.084*return_leg,side*(.21+.171*fold_leg));
		foot=mix(foot,crawling,shoe_drag);
		foot.y+=mix(.104,.016,back)*clear_ground;
		foot.z+=side*(.223-.149*back)*clear_ground;
		foot_tilt=mix(foot_tilt,-1.97+.19*return_leg,shoe_drag);
		foot=mix(foot,mix(vec3(-.733,.122,.485),vec3(-.843,.209,-.123),rear),on_side);
		// The first leg clears the cap before the trailing foot leaves.
		float lift_time=smoothstep(.105+.164*rear,.382+.126*rear,over)*(1.-smoothstep(.584+.121*rear,.866+.077*rear,over));
		vec3 over_foot=vec3(mix(.364,-.422,rear)+.132*(over-.5),.108+lift_time*mix(.351,.253,rear),side*(.207+.193*lift_time)+.137*airborne);
		// Stay above the cap while either boot is over its footprint.
		float above_cap=1.-smoothstep(.46,.66,abs(wall_x-over_foot.x));
		over_foot.y=max(over_foot.y,(above+.139)*above_cap*lift_time);
		foot=mix(foot,over_foot,jump);
		foot_tilt=mix(foot_tilt,-.66*rear+.326*lift_time,jump);
		float trail_leg=step(.0,falling_side*side);
		float slide0=smoothstep(.235+.154*trail_leg,.791+.146*trail_leg,fall);
		// The knee cannot stay on its mark once the torso passes it.
		slide0=mix(slide0,smoothstep(.106+.08*trail_leg,.595+.225*trail_leg,fall),limp_run);
		slide0=mix(slide0,1.-smoothstep(.03+.1*trail_leg,.522+.25*trail_leg,up),returning);
		float tucked_leg=mix(trail_leg,1.-trail_leg,folded+curl);
		float split=.786+.034*seed-(.094+.106*variation+.082*side_fall)*trail_leg;
		split-=knee_draw*tucked_leg+.114*curl+.098*kneefirst*trail_leg;
		split+=.065*stumble*trail_leg;
		float bend_leg=(.18+.82*same_side)*pain.z+.39*pain.x;
		split=max(.24,split-.362*bend_leg);
		float fan_legs=.119*tucked_leg*(lowfall+kneefirst)+.135*curl+.132*outreach*trail_leg;
		vec3 heel0=hip+twist(sprawl*.72)*vec3(-fall_dir*split,.0,side*(.142+.092*trail_leg+.059*side_fall+fan_legs));
		heel0.z+=side*.097*bend_leg;
		heel0.y=.114+.061*bend_leg+.03*forward_fall+.011*trail_leg+.053*curl*tucked_leg;
		foot=mix(foot,vec3(-.48,.193,side*.17),knee_brake*tucked_leg*.71);
		foot.x+=.094*sitting_load*(1.-trail_leg);
		float catch_step=travel_in*forward_fall*(1.-slack)*(1.-trail_leg)*(1.-kneeling)*(1.-already_low)*decline;
		foot.x=mix(foot.x,max(foot.x,.394),catch_step*smoothstep(.0,.287,fall));
		foot.y+=.105*catch_step*sin(PI*smoothstep(.0,.29,fall));
		foot=mix(foot,heel0,slide0);
		foot.y+=.038*trail_leg*sin(PI*slide0);
		// A final passive swing at the knee, never another stride.
		float heel_up=limp_run*trail_leg*sin(PI*smoothstep(.185,.821,fall));
		foot.y+=.265*heel_up;
		foot.x-=.095*heel_up;
		foot.x-=.131*weak_leg*same_side*prone*(1.-down);
		foot.z+=side*(.109*weak_leg*same_side*prone+.089*slack*slide0*trail_leg);
		foot_tilt=mix(foot_tilt,mix(1.237,-1.84,forward_fall)+.14*side,slide0);
		foot=mix(foot,vec3(-fall_dir*(.741-.05*side),.103,side*.206),trail_body);
		vec3 pelvis=hip+vec3((.053-.018*dash)*side*reach_swing-.041*side*crawl*twist_crawl,-.014*side*load*travel,.109*side);
		pelvis.x+=.048*side*decel.w;
		pelvis.y-=.019*side*decel.z;
		pelvis.x-=side*crossing*(.048+.035*reach_swing);
		pelvis.z+=.023*crossing*load;
		pelvis.y+=.073*side_roll*(1.-2.*trail_leg);
		vec3 pole=mix(vec3(1.,.04,.086*side),vec3(.04,-.29,1.21*side),slide_knee);
		pole.z+=.24*decel.z+.15*side*dip;
		vec3 loose_knee=vec3(.0,mix(.29+.46*trail_leg,-.31,forward_fall),side*(.87+.33*trail_leg));
		loose_knee+=vec3(.68*side_roll,-.19*side_roll,.27*falling_side*side_roll);
		loose_knee=mix(loose_knee,vec3(.078,1.33,.31*side),folded*tucked_leg);
		loose_knee=mix(loose_knee,vec3(.31,.03,-falling_side*1.24),.87*curl);
		loose_knee.z+=side*(.6*kneefirst+.38*outreach);
		loose_knee=mix(loose_knee,vec3(.05,1.55,side*.55),bend_leg);
		pole.z+=walk_focus*(.156*side+.28*slide);
		pole.z+=side*(.823*squat+.327*lunge+.253*resting+.91*jump);
		pole.y+=.246*squat+.275*lift_time;
		pole.x+=.38*lunge+.192*resting;
		pole=mix(pole,loose_knee,smoothstep(.15,.80,fall));
		pole=mix(pole,vec3(1.,-.7,.39*side),knee_brake*(.29+.66*tucked_leg));
		pole.z+=.51*side*same_side*sag;
		vec3 forward_knee=wall_yaw(vec3(1.,.06,.19*side),sole.z);
		pole=mix(pole,forward_knee,planted_wall*(1.-sole.y)*(1.-jump));
		lateral_ankle(foot,toe_yaw,foot_tilt,side,traverse);
		pole=mix(pole,wall_yaw(vec3(1.,.06,side*.39),traverse.w),traverse.x);
		vec2 ramp=ramp_step(MODEL_MATRIX,foot)*living*(1.-jump);
		foot.y+=ramp.x;
		foot_tilt+=ramp.y*(1.-shoe_drag);
		vec3 knee=joint(pelvis,foot,.444,.398,pole);
		// Rear knee keeps a contact patch until both arms take the load.
		vec3 pad=shin_contact(foot,side,slide_knee);
		float normal_knee=1.-clamp(squat+paired+reverse_knee+planted_wall+jump,0.,1.);
		knee=mix(knee,rear_knee(foot,hip.y,side,sole.z,lift_boot),sole.y*planted_wall*(1.-jump)*(1.-traverse.x));
		knee=mix(knee,pad,back*(1.-transfer.w)*smoothstep(.64,.97,sit)*(1.-smoothstep(.22,.62,fall))*normal_knee);
		knee=mix(knee,vec3(.01,.096,.18*side),free_pair);
		knee=mix(knee,vec3(-.042,.096,.192),free_reverse*(1.-rear));
		vec3 track=vec3(-.448+.379*fold_leg,.108+.096*return_leg,side*(.214+.303*fold_leg));
		knee=mix(knee,track,smoothstep(.27,.997,shoe_drag)*(1.-down));
		knee=mix(knee,mix(vec3(-.217,.274,.464),vec3(-.443,.111,-.12),rear),on_side);
		knee.y=max(.092-.024*sole.y*planted_wall*(1.-jump),knee.y);
		float knee_plant=(1.-slack)*smoothstep(.27,.384,fall)*(1.-smoothstep(.53,.773,fall));
		float contact_leg=max(knee_brake*tucked_leg,knee_plant*forward_fall*(1.-trail_leg)*decline*(1.-already_low));
		knee.y=mix(knee.y,.099+.022*trail_leg,contact_leg*.94);
		knee.y+=.081*knee_in*(1.-trail_leg);
		if(limb<1.5){
			float swivel_boot=mix(toe_yaw,.07*side+.25*side*prone,max(sit*(1.-planted_wall)*(1.-traverse.x),prone));
			mat3 boot=twist(mix(swivel_boot,sprawl*.72+.43*side,slide0))*pitch(foot_tilt)*roll(.27*side*slide0);
			p=foot+boot*(p-vec3(0.,.107,.111*side));
			n=boot*n;
		} else if(limb<2.5){
			bone(p,n,vec3(0.,.486,.111*side),knee,foot,.379);
		} else {
			bone(p,n,vec3(0.,.917,.111*side),pelvis,knee,.431);
		}
	} else if(limb>8.5){
		p*=dig||porter||brace?0.:smoothstep(.1,.6,work)*(1.-haul);
		p+=vec3(.69,.018,.51);
	} else if((limb>5.5 && limb<6.5) || upper){
		// The eyes lead the change of direction. A glance has a hold between
		// the outward and return movements. The pack stays with the torso.
		float glance=smoothstep(.52,.96,sin(.946*t))*tanh(7.*cos(.51*t));
		glance*=1.-smoothstep(.0,.18,abs(glance_pose.x)+abs(glance_pose.y)+glance_pose.z);
		float look=(.32*calm*glance+.26*swivel+.021*speed*cos(phase)+stress*.071*sin(t*2.94))*(1.-attention.a);
		look+=head_turn*.82*upright-.285*tuck;
		look+=.56*wave+.245*strap;
		float nod=-.23*strap-.04*stress-.04*effort+.021*sin(t*2.39)+.033*calm*cos(t*1.56)-.12*job-.23*flinch;
		nod+=-.176*reply+.055*attention.w-.048*squeeze_body-.083*brake*upright;
		float level=(.71+.11*aim+.165*prone)*(-torso_angle)*(1.-down)+nod;
		level-=.036*landing+.032*push-.044*trail.w+.065*gather;
		level+=.019*sprint*cos(2.*swing_phase-.55)-.074*gather_leg;
		look+=-.086*reach_swing+.139*decel.z+.094*decel.w;
		vec3 base=SKULL_PIVOT;
		// Blend toward the same line of attention in standing and kneeling.
		// A different neck offset is needed once the chest nears the ground.
		// Keep the bind pivot fixed. Only move the animated neck frame.
		float attentive=attention_pose*(1.-smoothstep(.0,.383,fall));
		look=mix(look,-yaw+target_yaw+face_advance,attentive);
		level=mix(level,-torso_angle-.067+.019*accent+.003*pant+.061*cycle_lean,attentive);
		level+=.166*buckle-.113*curve;
		level=mix(level,fall_dir*(.035-.121*impact),smoothstep(.46,.93,fall));
		look=mix(look,falling_side*(.45+.56*forward_fall+.17*seed),smoothstep(.29,.92,fall));
		// Track the nearby actor with the eyes first. A small delayed nod
		// carries the head through impact after the shoulders come to rest.
		look+=.846*checking+falling_side*(.178*rolling+.31*lowfall*down-.176*curl*down);
		level-=.09*pant_guard+.07*favour+.08*knee_brake;
		look+=1.13*glance_turn+.11*falling_side*brace_hit+.26*helper_turn;
		level-=.216*reflex+.218*reflect+.128*shrink+.108*brace_hit;
		level+=fall_dir*(.121*settle_head-.082*guard-.071*shallow)+.112*planting;
		level-=tend*(.223-.106*assist_change);
		level-=.356*startle;
		look+=.14*away;
		look+=tend*(.117*care_wave-.073);
		look+=.76*partner_look+.227*wall_turn;
		level-=.28*listen+.257*low_rest+.096*abs(wall_turn)+.107*duck_lip;
		level-=.321*abs(study)*(1.-.49*prone);
		look+=.215*study;
		level+=fall_dir*(.151*pain.x+.06*pain.z+.077*wince_lag);
		look+=hurt_side*(.24*pain.y-.31*pain.w+.08*wince_lag);
		level-=.124*strike.y*(1.-prone)+.086*recoil0;
		look-=.66*hit_turn.y;
		level+=limp_run*neck_lag(fall);
		level-=fall_dir*.096*slack*sin(PI*smoothstep(.41,.798,fall));
		look+=falling_side*slack*(.156+.134*seed)*smoothstep(.64,.972,fall);
		level-=shield_head*mix(.36,.58,prone);
		look-=.21*shield_head;
		level=mix(level,.14-.23*shoulder_up,haul);
		level=mix(level,.28*fall_dir,trail_body);
		look+=.81*caution.z+.07*caution.w;
		level+=.083*caution.y-.18*caution.x;
		attentive*=1.-max(max(caution.x,caution.y),min(1.,abs(caution.z)*2.));
		look+=watch_turn(glance_pose,prone);
		level+=watch_pitch(glance_pose,prone);
		mat3 neck=twist(look)*pitch(level)*roll(-.168*edge_roll+.037*calm*sin(.74*t)+.039*reply-.066*tuck-.48*tilt_body+.028*attentive+.11*down*falling_side);
		if(!upper){
			p-=base;
			float width=.925+.126*seed;
			float depth=.962+.075*fract(id*.238);
			float jaw=.848+.226*fract(id*.487+.2);
			float brow=.954+.067*fract(id*.515);
			float width_face=width*mix(jaw,1.,smoothstep(.03,.116,p.y));
			// Shape keys share one continuous skin surface with attached landmarks.
			float cheekbone=fract(id*.2147)-.5;
			float long_face=fract(id*.461+.347)-.5;
			float ridge=fract(id*.331+.28)-.5;
			float expressive=fract(id*.2449+.153)-.5;
			float squint=fract(id*.2791+.12);
			bool face=mat_id==1. || mat_id==4. || mat_id==7. || mat_id==8. || mat_id==9. || mat_id==10. || mat_id==11. || mat_id==14. || mat_id==15. || mat_id==18. || mat_id==19.;
			p.z*=face?width_face:mix(.99,width,.28);
			float exhale=clamp(.05+.70*effort+.39*stress+.10*job,0.,1.)*(.54+.46*sin(breath_phase+.13))*(1.-down)+.51*shallow;
			if(face){
				float human=fract(id*.618);
				float az=abs(p.z);
				p.z*=1.+cheekbone*.123*exp(-pow(abs(p.y-.105)*28.,2.));
				float jawline=1.-smoothstep(.016,.143,p.y);
				p.x+=.018*long_face*jawline+.006*cheekbone*smoothstep(.04,.083,az);
				p.y+=.018*long_face*jawline;
				p.x+=(.018*ridge+.0038*sign(p.z)*expressive)*smoothstep(.125,.164,p.x)*smoothstep(.076,.1,p.y)*(1.-smoothstep(.123,.167,p.y));
				p.y+=.006*expressive*(p.z/.102);
				p.y+=.0018*sign(p.z)*smoothstep(.01,.038,az)*smoothstep(.111,.126,p.y)*cheekbone;
				float eyes=fract(id*.249+.034)-.5;
				float eye_line=.135;
				// A fast close and softer reopening, with unsynchronised intervals.
				float tick=fract(local_clock/(3.21+1.91*human)+id*.457);
				float blink=smoothstep(.936,.954,tick)*(1.-smoothstep(.958,.998,tick));
				float narrowed=clamp(.042+.114*attention_pose+.121*kick+.121*squint+.182*stress+.054*effort+.081*abs(swivel)+blink+.99*down-.316*alive+.49*reflex+.097*reply+.092*weather.y,0.,.995);
				float gaze=clamp(.56*swivel+.52*glance*calm+.215*tanh(4.*sin(1.89*t))*calm+head_turn*.69,-1.,1.)*(1.-down);
				gaze*=1.-.94*attention_pose;
				if(mat_id==11.){
					p.z+=.0048*gaze;
					p.x-=.0021*sign(p.z)*gaze;
				}
				if(mat_id==4. || mat_id==11.){
					p.y=eye_line+(p.y-eye_line)*(1.-narrowed);
					p.x-=blink*.004;
				}
				if(mat_id==14.)p.y-=.0056*narrowed;
				if(mat_id==18.)p.y-=.0038*narrowed;
				if(mat_id==19.)p.y+=.0031*narrowed;
				if(mat_id==8.){
					p.y+=(1.-stillness)*.0017*sin(1.96*t)+.002*eyes+(.22*stress+.11*eyes)*(.041-abs(p.z))*(-1.)-.0028*stress;
					p.y+=.0033*wave-.0029*reply+.0052*expressive;
					p.y+=.0028*sin(1.02*t+sign(p.z)*.73)*calm;
				}
				if(mat_id==9. || mat_id==10.){
					p.z*=1.02+.185*eyes-.055*exhale;
					p.y+=.0058*expressive*smoothstep(.007,.03,abs(p.z))+.0019*reply;
					p.y-=.0038*stress*smoothstep(.006,.026,abs(p.z));
					if(mat_id==10.){
						float open=exhale*(1.-smoothstep(.012,.029,abs(p.z)));
						p.y=.062+(p.y-.062)*(1.+2.48*open)-.004*open;
						p.x+=open*.005;
					}
					else if(p.y<.062)p.y-=.009*exhale;
				}
				if(mat_id==1.){
					float lips=1.-smoothstep(.019,.032,abs(p.z));
					p.y-=.008*exhale*(1.-smoothstep(.055,.067,p.y))*lips;
					p.y-=.0038*stress*smoothstep(.006,.026,abs(p.z))*(1.-smoothstep(.024,.047,abs(p.z)))*(1.-smoothstep(.0,.012,abs(p.y-.062)));
					p.x+=.014*(human-.5)*smoothstep(.124,.141,p.x)*smoothstep(.073,.10,p.y);
				}
				if(mat_id==4. || mat_id==8. || mat_id==11. || mat_id==14. || mat_id==15. || mat_id==18. || mat_id==19.)p.z*=brow;
				p.x*=depth;
			}
		}
		// A short final nod follows the hands. The cheek settles without
		// inheriting the rapid motion of the hands or the sway of a backpack.
		vec3 anchor=center+chest*(base-waist);
		vec3 pin=focus_at+axis_frame*vec3(-.202+.014*seed-.033*cycle_lean+.018*prone,-.017+.032*cycle_lean-.009*accent,-.085+.006*seed-.012*cycle_lean);
		vec3 comb=focus_at+axis_frame*vec3(.142-stock_length(profile)-.042*cycle_lean,
			-.018+.042*cycle_lean,-.088-.012*cycle_lean);
		pin=mix(pin,comb,mount);
		float connect=smoothstep(.205,.959,ready)*(1.-smoothstep(.0,.40,fall));
		pin+=vec3(-.039,.026,-.014)*laying+vec3(.016,-.012,.014)*bearing;
		anchor=mix(anchor,pin,connect)+vec3(.012,.014,.006)*seat;
		mat3 intent=twist(target_yaw+axial_sway+face_advance+.61*glance_turn)*
			pitch(-.054+.005*pant+.018*accent+.045*cycle_lean-.029*seat-.145*reflex-.139*reflect)*
			roll(.012+.022*seed+.084*tilt_body-.023*cycle_lean);
		intent=intent*pitch(-.125*mount)*roll(.145*mount);
		float locked=attentive*(1.-smoothstep(.01,.65,work))*(1.-handling);
		anchor.y-=.036*stillness;
		vec3 socket_pos=head_socket(center,chest,anchor);
		attach_head(p,n,upper,socket_pos,head_rotation(chest*neck,intent,locked),chest);
	} else if(limb>3.5) {
		float lead=step(.0,side);
		float heft=burden>0.?1.:0.;
		float short_form=(family==SHORT_RIFLE || family==SMG)?1.:0.;
		float motion_arc=sight_pitch(pose_palette,row)+barrel_rise(impulse,profile,bearing,cycle_lean)+.073*laying;
		float pitch0=mix(-.405-.057*heft+.109*short_form+.245*sit+.043*sin(t*2.)+.041*side_wave*speed,.006+.006*poise+motion_arc,aim);
		// Hands follow the shoulder arc a little late. One transform drives
		// both hand sockets and the carried prop for the whole stride.
		float sway=cos(phase-.39)*travel*style;
		float weight_lag=sin(2.*swing_phase-.61)*travel;
		float free_arm=(1.-aim)*(1.-work)*(1.-down);
		float yaw0=mix(-.679-.114*short_form+.061*heft-.065*speed-.062*sway,.0,aim);
		pitch0+=(-.098*push+.108*decel.x-.067*decel.y+.023*weight_lag+.048*dip+.154*wave)*free_arm;
		yaw0-=(.122*decel.w+.059*decel.z)*free_arm;
		// The same short arc draws both wrists in as the torso tucks.
		yaw0-=.36*close_in+.13*low_rest;
		pitch0+=.207*close_in-.296*low_rest;
		yaw0-=(.195+.096*seed-.044*heft)*sprint;
		pitch0+=sprint*(.201-.009*weight_lag-.024*sway);
		pitch0-=dash*(.032*side_wave+.031*sin(t*2.));
		float lift_arc=sin(PI*aim);
		vec3 approach=vec3(.284,1.211+.102*sit+.058*short_form,.124);
		vec3 held=focus_at+axis_frame*vec3(-.029*kick+.008*recovery,.002*poise-.004*heft,0.);
		approach+=vec3(-.057,.068,-.041)*close_in;
		approach-=vec3(.07,.09,.0)*low_rest;
		vec3 holder=center+chest*(approach-waist);
		holder+=carry_stride(phase,sprint,seed);
		holder=mix(holder,center+chest*vec3(.179,.333,.216),jump);
		vec3 lift_path=vec3(.064*lift_arc-.016*seat,.024*lift_arc-.009*seat,.025*lift_arc);
		holder+=(vec3(-.034*sway-.027*push,.016*weight_lag+.019*surge-.014*landing,-.033*sway)+carry_load(decel,dip))*free_arm;
		// Elbows absorb the impact while both grips stay on one rigid rifle.
		holder.y+=dash*(.018*cos(2.*swing_phase+.42)-.016*weight_lag+.014*landing);
		float gun_cant;
		float port_pitch=.0;
		carry_gun(holder,yaw0,port_pitch,gun_cant,carry,family,burden,center,chest,yaw,phase,travel,run,seed,decel);
		// The ordinary pitch already includes the aim blend. Finish that
		// same blend for the carried portion, without dipping through idle.
		float drawn=carry_amount(carry);
		pitch0=pitch0*(1.-drawn)+port_pitch*(1.-aim)+(.006+.006*poise+motion_arc)*aim*drawn;

		float elbow_r=fract(phase/TWOPI);
		float arm_pull=pull_stroke(elbow_r)*speed;
		float arm_return=sin(PI*smoothstep(.5,.996,elbow_r))*speed;
		vec3 cradle=vec3(.843+.71*arm_pull,.165+.137*arm_return+.209*aim,.312-.112*aim);
		cradle+=cradle_offset(gather,dive,catch0);
		cradle+=vec3(-.028*kick,.012*echo+.004*pant,-.008*echo)*aim;
		float transfer_prop=smoothstep(.082,.805-.211*dive,prone_input);
		holder=mix(mix(holder,cradle,transfer_prop),held,aim)+lift_path*(1.-.8*prone);
		holder+=vec3(-.045*reflex,-.064*shrink-.086*reflect-.062*recoil0,.073*glance_turn);
		vec3 loading=loading_angles(profile,prone,refill.x,lip);
		holder+=throwing*vec3(-.073,-.097+.14*prone,-.153);
		float turn_prop=mix(mix(yaw0+.42*yaw*(1.-drawn),target_yaw+axial_sway,aim),-.035-.094*arm_pull,transfer_prop*(1.-aim));
		float incline=mix(pitch0,.014+.07*arm_return,transfer_prop*(1.-aim));
		incline=mix(incline,.069,brace_arm*(1.-aim));
		float stock_rise=draw_stock(holder,turn_prop,incline,caution,shelter.gb);
		pass_lip(holder,turn_prop,incline,lip,scale_y,shelter.b*living*(1.-jump),stock_rise,aim,living*(1.-jump)*(1.-throwing));
		float free_grip=(1.-unavailable)*(1.-prone)*(1.-handling);
		clear_wall(holder,turn_prop,incline,lip,ledge,metric,profile,stock_rise,anchor_body.y,free_grip);
		holder=mix(holder,loading_rest(center,chest,prone,profile),handling);
		holder+=vec3(-.175,.117,.052*handle_side(profile))*operate;
		turn_prop=mix(mix(turn_prop,-.38,jump),loading.x,handling);
		incline=mix(incline,loading.y,handling);
		incline=mix(incline,.82,jump);
		incline+=slip.x;
		turn_prop+=slip.y;
		holder.y+=slip.x*(.45-.37*prone);
		mat3 prop=twist(turn_prop)*pitch(incline-.039*lift_arc+.007*seat)*roll(.285*on_side+loading.z*handling+gun_cant*(1.-aim));
		holder+=stock_seat(prop,axis_frame,profile,bearing)*settled*(1.-mount)*(1.-unavailable)*(1.-handling)*(1.-on_side);
		rest_gun(holder,prop,profile,top,metric,lip,ledge,bearing*aim*free_grip);
		seat_bore(bore,bore_tip,profile,holder,prop);
		vec3 tool=hip+vec3(.552+.081*labor,-.086-.118*labor,-.055);
		mat3 tool_rot=pitch(.42+.345*cos(t*4.7));
		if(limb<5.5){
			float squeeze=passing*upright*(.72-.28*check*side);
			vec3 shoulder=center+chest*(vec3(0.,1.433,.232*side)-waist);
			shoulder+=vec3(.041*squeeze,.059*squeeze-.011*landing,-.043*side*squeeze);
			shoulder+=vec3(-side*.029*sway,-.014*weight_lag,.026*bank)*free_arm;
			vec3 clavicle=mix(vec3(.048,.021,-.006),vec3(-.022,.048,-.022),lead);
			clavicle+=vec3(-.013*accent,.006*echo,.003*side*poise);
			clavicle+=lead*vec3(-.014*kick-.011*echo-.029*bolt.y,.009*echo+.022*cycle_lean,.013*cycle_lean);
			shoulder+=axis_frame*clavicle*align_body*(1.-.68*prone);
			shoulder+=axis_frame*mix(vec3(.043,.008,.013),vec3(.017,-.022,.0),lead)*mount;
			float palm_lock=join_pose*(1.-work);
			float bulky=family==HEAVY_MG?1.:0.;
			vec3 offset_a=vec3(.276+.042*seed+.024*heft-.072*short_form-.064*prone,-.053-.009*heft,-.021);
			offset_a+=bulky*vec3(.087,-.018,.021);
			// Draw the palm back at contact so the fore-end rests on the lip.
			offset_a+=bearing*vec3(-.069,.018,.012);
			// Choose a reachable grip along the fore-end before solving
			// the elbow. Use the gun at rest so recoil carries the palm
			// with it instead of sliding the fingers on every shot.
			vec3 neutral=focus_at+axis_frame*offset_a-shoulder;
			float axial=dot(neutral,axis_frame[0]);
			vec3 lateral=neutral-axis_frame[0]*axial;
			float span_left=sqrt(max(.0,.659*.659-dot(lateral,lateral)));
			offset_a.x=max(.115,offset_a.x-max(.0,axial-span_left));
			vec3 offset_b=vec3(-.017+.016*short_form,-.031-.034*short_form-.015*heft,.05);
			vec3 rest=mix(vec3(.269+.037*heft-.009*short_form,-.029-.018*heft,-.047),vec3(.012,-.047,.041),lead);
			vec3 socket=mix(rest,mix(offset_a,offset_b,lead),palm_lock);
			socket=grip_site(socket,profile,lead,pocket);
			socket=carry_socket(socket,profile,lead,held_carry);
			if(lead<.5)socket=fore_end(socket,shoulder,holder,prop,profile,mount,metric,lip,ledge);
			vec3 hand=prop*socket+holder;
			if(!medic)palm_lock=max(palm_lock,max(.84*sprint,brace_arm*lead)*(1.-throwing));
			palm_lock=max(palm_lock,carry_amount(held_carry));
			palm_lock*=1.-(1.-lead)*smoothstep(.0,.48,held_carry.w);
			if(medic)hand=shoulder+vec3(.119+.115*travel*run-.314*side*sway+.146*squeeze,-.585+(.192+.167*run)*travel+.084*sit+.244*squeeze-.096*side*sway,.046*side-.055*side*reach_swing);
			hand.y+=squeeze*.051;
			if(profile==1. && lead>.5){
				hand=holder+prop*cycle_hand(socket,bolt,wrist_curve);
			}
			vec3 target=hip+vec3(.478+.104*sin(t*3.85+side),-.287-.12*sin(t*3.85+side),.133*side);
			if(tend>.0){
				float ex=contact_pose.x*1.58;
				float ez=(contact_pose.y*255.-127.)/127.;
				vec3 at_side=vec3(ex-(.30+.055*lead)+.039*care_wave,.261+.091*lead+.036*assist_change,ez+side*(.117+.043*assist_change));
				vec3 support_palm=vec3(.379,.517,.152);
				float shift_hand=lead*smoothstep(.47,.98,care_wave)*.84;
				target=mix(target,mix(at_side,support_palm,shift_hand),tend);
			}
			if(dig)target=tool+tool_rot*vec3(0.,mix(-.127,.211,lead),.05*side);
			if(porter)target=vec3(.012,.819-.64*sit,.349*side);
			if(brace)target=lead>.5?center+chest*vec3(.119,.787,.216):hip+vec3(.371,.024,-.183);
			if(side>.0){
				vec3 signal_hand=shoulder+vec3(.182+.042*sin(5.2*t),.396+.018*sin(4.7*t),.267+.046*sin(5.5*t));
				hand=mix(hand,signal_hand,wave);
				// A low hand-off cue arcs from the chest to the partner.
				vec3 pass_hand=shoulder+vec3(.275+.213*poised,.118-.164*poised,.218-.124*poised);
				hand=mix(hand,pass_hand,offer);
				palm_lock*=1.-offer;
				hand+=sin(PI*wave)*vec3(.18,-.086,.164);
				hand=mix(hand,center+chest*vec3(.226,.412+.043*sin(8.*t),.158),strap);

			}
			vec3 resting_palm=vec3(.367+.039*lead,.49+.053*lead,.167*side);
			target=mix(target,resting_palm,reflect*(1.-tend));
			hand=mix(hand,target,work);
			// The free palm draws in on the guarded stride. Keep both elbows
			// available for named tasks and the assisting partner.
			vec3 cradle_arm=center+chest*vec3(.241,.174+.039*breathing,side*.033);
			hand=mix(hand,cradle_arm,pant_guard*(1.-lead)*.9);
			palm_lock*=1.-pant_guard*(1.-lead);
			// Reach the palm past the front knee first, settle onto the forearm,
			// pull across it, then use that hand to help lift the chest.
			float rc=fract(phase/TWOPI+(side<0.?.5:.0));
			float folded_arm=sin(PI*smoothstep(.5,.999,rc))*speed;
			vec3 crawl_hand=vec3(.836+pull_stroke(rc)*speed,.092+.154*folded_arm,.301*side);
			if(!medic && side>.5)crawl_hand=holder+vec3(.015,-.029,.034);
			float hands_free=medic||side<0.?1.:0.;
			// Unload the fore-end before impact, keep the firing hand on
			// the grip. Do not pry a hand loose during aimed fire or reload.
			float palm_support=brace_arm*hands_free*(1.-join_pose)*(1.-handling)*(1.-throwing);
			hand=mix(hand,crawl_hand,smoothstep(.52,.951,prone_input)*(1.-join_pose));
			hand=mix(hand,planted_palm(side,transfer),palm_support);
			palm_lock*=1.-palm_support;
			// Resolve both hands from the same local track as the removable parts.
			// A vault, protective reflex or casualty pose still owns the arms.
			if(handling>.0){
				vec3 palm=working_hand(socket,profile,lead,refill.x,prone,bolt);
				hand=mix(hand,holder+prop*palm,handling);
				palm_lock=mix(palm_lock,1.,handling);
			}
			// The support hand can leave only a lowered gun. It never
			// chases aim changes, cycles or the individual shots of a burst.
			float clear_hand=free_grip*(1.-lead)*(1.-max(max(wave,offer),strap))*(1.-smoothstep(.45,.88,ready));
			clear_hand*=1.-smoothstep(.04,.53,max(caution.x,caution.y));
			vec4 touch=catch_wall(shoulder,ledge,lip,metric,feet.x,shelter.g,shelter.b,medic?0.:clear_hand*offhand_plant(profile,id));
			shoulder+=vec3(.041,-.008,-.009)*touch.w;
			hand=plant_grip(hand,touch);
			palm_lock*=1.-touch.w;
			float plant_hand=(1.-lead)*jump*smoothstep(.121,.313,over)*(1.-smoothstep(.607,.797,over));
			vec3 cap_hand=vec3(clamp(wall_x,-.33,.784),above+.047,-.237);
			hand=mix(hand,cap_hand,plant_hand);
			palm_lock*=1.-plant_hand;
			float slow_hand=step(.0,falling_side*side);
			float lag=slow_hand*(.145+.079*fatal)*(1.-already_low);
			lag+=limp_run*(.085-.066*slow_hand);
			float palm_down=smoothstep(.145+lag,.68+lag,fall);
			// The nearer forearm stays on the snow as the other elbow
			// slides clear. A conscious soldier can still briefly brace.
			float give_way=smoothstep(.047+.118*(1.-same_side),.54+.167*(1.-same_side),fall);
			palm_down=mix(palm_down,give_way,lowfall*already_low);
			vec3 loose=hip+twist(sprawl)*vec3(fall_dir*(.26+.316*slow_hand),.0,side*(.413+.081*seed));
			loose.y=.083+.019*slow_hand+.026*impact;
			// Distinct final silhouettes with front/rear hands on different
			// arcs. These local offsets also work with a mirrored support leg.
			vec3 rest_offset=vec3(.0);
			rest_offset+=vec3(.19,.015,-side*.15)*lowfall;
			rest_offset+=vec3(.265*(1.-slow_hand),0.,side*.032)*outreach;
			rest_offset+=vec3(.147*slow_hand,0.,side*.074)*stumble;
			rest_offset+=vec3(-.126,.0,side*(.042+.107*slow_hand))*folded;
			rest_offset+=vec3(.135*slow_hand,.0,side*.122)*sitting;
			rest_offset+=vec3(.151*(1.-slow_hand),.029,-side*.107)*kneefirst;
			loose+=twist(sprawl)*rest_offset;
			loose.z+=side*slack*(.073+.117*variation)*(1.-slow_hand);
			loose.x+=.175*elbow_loss*(1.-same_side);
			loose=mix(loose,hip+twist(sprawl)*vec3(-.538-.148*slow_hand,-.096,-falling_side*(.236+.106*slow_hand)),curl);
			loose=mix(loose,hip+twist(sprawl)*vec3(-.852,-.106,-falling_side*.112),shoulderfall*slow_hand);
			loose.y=max(.082,loose.y);
			// A short unsuccessful attempt to brace, then the weight flows
			// through the elbow. One hand stays nearer the torso if conscious.
			vec3 support_point=hip+twist(sprawl*.84)*vec3(fall_dir*(.596-.07*side_fall),0.,side*.392);
			support_point.y=.089;
			support_point.x+=.24*catch_arm;
			support_point.z+=side*.063*catch_arm;
			float reaching=(1.-slow_hand)*sin(PI*smoothstep(.153,.883,fall))*(1.-already_low)*(1.-fatal)*decline;
			reaching*=1.-.82*same_side*float(round(strike.x*255.)==1.);
			vec3 near_chest=center+chest*vec3(.207,.276+.033*shallow,.082*side);
			near_chest.y=max(.152+.116*side_fall,near_chest.y);
			vec3 protected_point=near_chest;
			protected_point=mix(protected_point,hip+twist(sprawl)*vec3(.683,.027,side*.185),lowfall);
			protected_point=mix(protected_point,center+chest*vec3(.201,.121,.016),folded+sitting);
			protected_point.y=max(.119,protected_point.y);
			loose=mix(loose,protected_point,clutch*mix(slow_hand,1.-slow_hand,folded+shoulderfall));
			loose.x-=.061*clutch*fall_dir*(1.-slow_hand);
			hand+=vec3(.096*curve,-.105*buckle,.106*side*curve);
			// Bring the opposite hand across the body. The affected arm
			// folds in; the free hand can still support the upper body.
			vec3 across_arms=center+chest*vec3(.22,.265+.047*wince_lag,hurt_side*.208);
			vec3 arm_fold=center+chest*vec3(.21,.134,-hurt_side*.072);
			vec3 hold_shoulder=center+chest*vec3(.147,.464,hurt_side*.153);
			vec3 hold_belly=center+chest*vec3(.206,.093+.073*same_side,.062*side);
			vec3 hold_leg=hip+twist(sprawl)*vec3(-fall_dir*.202,.063+.081*wince_lag,hurt_side*.149);
			loose=mix(loose,hold_belly,pain.x);
			loose=mix(loose,mix(across_arms,arm_fold,same_side),pain.y);
			loose=mix(loose,mix(hold_shoulder,arm_fold,same_side),pain.w);
			loose=mix(loose,hold_leg,pain.z*same_side);
			loose.y=max(.095,loose.y);
			float let_go=slack*(1.-already_low)*smoothstep(.059+.25*lag,.285+.25*lag,fall);
			hand=mix(hand,trailing_wrist(shoulder,side,fall,lag),let_go);
			hand=mix(hand,loose,palm_down);
			hand=mix(hand,support_point,reaching*(.66+.23*forward_fall));
			hand=mix(hand,support_point,catch_arm*(.56+.39*slow_hand));
			// The lead palm catches the snow, then the forearm folds. A
			// limp arm instead trails the shoulder and slides out to rest.
			vec3 plant=vec3(.817+.305*travel_in,.083,side*.34);
			float plant_weight=smoothstep(.32,.49,fall)*(1.-smoothstep(.585,.806,fall));
			hand=mix(hand,plant,plant_weight*forward_fall*(1.-slow_hand)*(1.-already_low)*(1.-fatal)*decline);
			hand.y=max(hand.y,.078*smoothstep(.34,.58,fall));
			palm_lock*=1.-smoothstep(.123,.43,fall);
			vec3 push_point=vec3(.335+.095*forward_fall,.085,.355*side);
			hand=mix(hand,push_point,planting*(1.-.55*slow_hand));
			vec3 pole=mix(vec3(-.89+wave*.48,-.77,(.435-.236*squeeze)*side),vec3(-.42,-1.,.352*side),prone);
			carry_arm(hand,pole,shoulder,lead,held_carry,burden,phase,run);
			pole+=vec3(-.21*travel,0.,.29*side*wave);
			// A pole per arm keeps the two elbow arcs asymmetric and avoids
			// a straight-arm singularity while changing level or turning.
			vec3 tucked=mix(vec3(-.18,-.98,-.33+.108*sit+.156*seed),vec3(-.51,-.89,.59+.41*seed),lead);
			tucked=mix(tucked,vec3(-.36,-1.,side*(.28+.029*lead)),prone);
			tucked+=lead*(vec3(-.26,.24,.29)*bolt.x+vec3(-.42,.235,.19)*bolt.y);
			tucked+=vec3(.068*accent,.029*pant,-.043*accent*side);
			tucked+=vec3(-.088,.023,.163*side)*lift_arc;
			tucked=elbow_plane(tucked,lead,mount*(1.-bolt_hold),prone,seed);
			pole=mix(pole,axis_frame*tucked,align_body);
			pole=mix(pole,vec3(-.68,-.97,side*.18),.73*close_in);
			pole+=vec3(.209,-.187,-.148*side)*over_wall*lead;
			pole+=vec3(.133,-.19,.31*side)*squat;
			pole+=vec3(.112,.23,.49*side)*lunge;
			pole.z+=.52*side*on_side;
			pole+=mix(vec3(.22,-.13,-.091),vec3(-.12,.13,.24),lead)*bearing*(1.-.83*mount);
			pole+=vec3(-.15,.18,-.06)*laying*(1.-lead);
			pole=mix(pole,vec3(-.433,.037,-.58),plant_hand);
			pole=mix(pole,vec3(-1.,-.251,.786*side),let_go);
			pole=mix(pole,vec3(-.29*fall_dir,-.76,1.19*side),palm_down);
			pole+=vec3(-.13,-.25,side*.4)*(tend+planting);
			pole+=vec3(.17,-.49,.39*side)*catch_arm;
			pole+=same_side*vec3(-.31,-.36,.18*side)*abs(slip.x);
			// The supporting hand keeps the gun. The opposite elbow leads
			// while winding up, then extends and folds back into the grip.
			float free_throw=throwing*lead;
			vec3 arc_point=mix(vec3(.184,-.31,-.149),vec3(-.316,.337,.206),toss.g);
			arc_point=mix(arc_point,vec3(.513,.226,.045),toss.b);
			arc_point=mix(arc_point,vec3(.456,-.316,-.197),toss.a);
			arc_point.y+=.105*prone;
			hand=mix(hand,shoulder+arc_point,free_throw);
			pole=mix(pole,vec3(-.38,.22-toss.b,.81),free_throw);
			// Fold the supporting arm against the helmet. The grip hand
			// retains the stock; the shielding elbow leads the descent.
			float shelter_arm=shield_head*(1.-lead);
			vec3 temple=shoulder+chest*vec3(.034,.256,.059);
			hand=mix(hand,temple,shelter_arm);
			pole=mix(pole,chest*vec3(.85,-.13,-.62),shelter_arm);
			palm_lock*=1.-free_throw-shelter_arm;
			// The grip travels with the shoulder line. The forearms stay
			// outside the helmet and the elbows spread under the load.
			vec3 grip_line=vec3(.603+.121*shoulder_up,.234+.346*shoulder_up,.255*side);
			hand=mix(hand,grip_line,haul);
			pole=mix(pole,vec3(-.54,-.54,.87*side),haul);
			hand=mix(hand,vec3(-.069*fall_dir,.158+.075*shoulder_up,.339*side),trail_body);
			palm_lock*=1.-haul;
			vec3 reach=hand-shoulder;
			float excess=max(0.,length(reach)-.611);
			shoulder+=reach*(min(.059,excess)*palm_lock/max(.001,length(reach)));
			reach=hand-shoulder;
			hand=shoulder+reach*min(1.,mix(.663,.638,palm_lock)/max(.001,length(reach)));
			pole=mix(pole,vec3(-.56,-.78,.76*side),palm_support);
			pole+=vec3(-.17*decel.y,.117*decel.x,.137*decel.w)*free_arm;
			pole+=vec3(-.12,-.25,.33*side)*catch0.y;
			pole+=walk_focus*vec3(.091*reach_swing,-.076*landing,.127*side+.083*slide);
			pole=mix(pole,vec3(-.69,-.61,side*(.56+.42*abs(study))),handling);
			pole+=lead*handling*vec3(-.21,.37,.26)*bolt_hold;
			float racking=rack_weight(profile,lead,refill.x)*handling;
			pole+=vec3(-.42,.34,side*.59)*racking;
			pole=mix(pole,vec3(.24,-.99,-.69),pocket*(1.-lead));
			pole=mix(pole,vec3(-.41,-.91,-.58),touch.w);
			vec3 elbow=joint(shoulder,hand,.316,.329,pole);
			elbow.y=mix(elbow.y,.092,catch0.y*(1.-lead)*(1.-handling)*(1.-throwing)*.79);
			// A planted sleeve follows the floor, without dragging the wrist
			// with it. Limit the correction to the soft part of the mesh.
			float contact_weight=smoothstep(.78,.996,prone_input)*palm_lock*(1.-lift_arc);
			elbow.y-=min(.064,max(0.,elbow.y-.087))*contact_weight;
			elbow.y=max(.081,elbow.y);
			// A planted elbow travels backward as the shoulder moves over it.
			vec3 on_ground=vec3(crawl_hand.x-.275,.095+.156*folded_arm,.328*side);
			elbow=mix(elbow,on_ground,.65*prone*(1.-palm_support)*(1.-aim)*(1.-down)*(1.-free_throw-shelter_arm));
			if(mat_id==16.){
				float along=clamp((.801-p.y)/.089,0.,1.1);
				float close=(1.-lead*max(wave,offer))*(1.-.61*job)*(1.-.81*prone)*(1.-.61*down)*(1.-palm_support);
				float release=4.*bolt_hold*(1.-bolt_hold);
				float thumb=profile<1.5?handling*stroke_window(refill.x,vec4(.50,.621,.743,.80)):0.;
				close=mix(close,.89-lead*(.52*release+.34*thumb),palm_lock)*(1.-plant_hand);
				close=mix(close,.96-.88*toss.b,free_throw)*(1.-.91*shelter_arm);
				// Index alongside the receiver at low ready. The index
				// curls independently, the other fingers retain their grip.
				float index_finger=smoothstep(.024,.035,VERTEX.x)*lead;
				float indexed=(1.-smoothstep(.51,.935,ready))*(1.-handling)*(1.-unavailable);
				close*=1.-index_finger*(.72*indexed+.145*kick);
				close*=1.-touch.w;
				close=mix(close,.66,racking);
				p.x+=touch.w*along*.43*VERTEX.x;
				if(medic)close*=.43;
				// Blend the fingertips from a relaxed curl to an open hand.
				p.z-=side*(.015+.072*close)*sin(along*1.69);
				p.y+=.076*close*along*along;
				p.x-=.006*along;
				mat_id=1.;
			}
			if(mat_id==17.){
				p.x+=.018*wave*lead;
				p.z+=.021*side*wave*lead;
				mat_id=1.;
			}
			if(mat_id==25.) {
				mat3 grip=pitch(-.52+.83*toss.g-.94*toss.b)*roll(-.12);
				p=hand+normalize(hand-elbow)*.064+grip*VERTEX;
				n=grip*NORMAL;
			}
			else if(limb<4.5)bone(p,n,vec3(0.,1.433,.232*side),shoulder,elbow,.298);
			else {
				vec3 relative=p-vec3(.0,.833,.227*side);
				vec3 hand_normal=n;
				bone(p,n,vec3(0.,1.135,.232*side),elbow,hand,.302);
				// Separate wrist from forearm during the push. Palm and fingers
				// turn towards the ground while the elbow passes above them.
				float planted=max(palm_support,hands_free*prone*(1.-folded_arm)*(1.-join_pose)*(1.-work)*(1.-down));
				planted=max(planted,max(planting*(1.-slow_hand),reaching)*(1.-smoothstep(.11,.29,hand.y)));
				float skin=(mat_id==1.)?1.:0.;
				if(skin*palm_lock>.001){
					// Blend the cuff into a separately oriented palm. Fingers
					// keep their pose as the forearm twists under the elbow.
					mat3 hand_frame=prop*pitch(mix(.13,1.10+.17*wrist_curve-.27*short_form,lead))*roll(mix(-1.29,.23,lead));
					hand_frame*=pitch(.54*racking+.235*pocket*(1.-lead))*roll(-side*.84*racking);
					float active_palm=profile<1.5?lead:(belt_fed(profile)?1.:1.-lead);
					hand_frame=hand_frame*roll(-side*(.83*abs(study)*active_palm*(1.-bolt_hold)+.92*bolt.x*lead*bolt_hold));
					float w=palm_lock*(1.-smoothstep(.007,.053,relative.y));
					p=mix(p,hand+hand_frame*relative,w);
					n=normalize(mix(n,hand_frame*hand_normal,w));
				}
				if(touch.w*skin>.001) {
					// The wrist stays connected to the cuff as the fingers
					// spread on the face, then hook over the top.
					float reach_angle=.46+1.37*smoothstep(.24,.552,shelter.g);
					vec2 face=wall_inward(lip);
					vec3 x=vec3(-face.y,0.,face.x);
					vec3 y=vec3(-face.x*sin(reach_angle),-cos(reach_angle),-face.y*sin(reach_angle));
					mat3 press=mat3(x,y,cross(x,y));
					float w=touch.w*(1.-smoothstep(.003,.051,relative.y));
					p=mix(p,hand+press*relative,w);
					n=normalize(mix(n,press*hand_normal,w));
				}
				if(planted*skin>.001){
					mat3 palm_frame=mat3(vec3(0.,0.,1.),vec3(-.947,.321,0.),vec3(-.321,-.947,0.));
					float w=planted*(1.-smoothstep(.003,.051,relative.y));
					p=mix(p,hand+palm_frame*relative,w);
					n=normalize(mix(n,palm_frame*hand_normal,w));
				}
			}
		} else if(limb<7.5){
			// The prop and both wrists use the same local coordinate frame.
			if(mat_id==24.){
				vec3 pin=vec3(UV2.y,.036,0.);
				bool rapid=profile==3.||profile==5.||profile==6.||profile==7.;
				float age=beat*(rapid?1.74:(profile==4.?2.:3.85));
				float flash=(1.-smoothstep(.17,1.27,age))*aim*(1.-work);
				float flicker=.84+.26*fract(seed+floor(elapsed*8.)*.386);
				p=pin+(p-pin)*flash*flicker;
			}
			bool webbing=mat_id==32.;
			if(webbing) {
				mat_id=23.;
				float loose=clamp(-p.y*5.,0.,1.);
				p.z+=loose*loose*(.014*sin(t*4.1)+.042*sway-.027*push);
				p.y+=loose*(.017*weight_lag+.046*stop_load+.14*prone);
			}
			// Set it beside a downed actor or park it on the pack during a task.
			if(mat_id>=26.) {
				handle_part(p,n,mat_id,profile,refill.x,handling,prone,bolt);
				mat_id=22.;
			}
			if(profile<=1.)p.yz*=.844;
			float busy=brace?0.:smoothstep(.085,.77,work);
			mat3 slung=chest*twist(-.58)*pitch(1.19);

			float drop_yaw=(seed-.5)*2.35+sprawl*.59+.41*curve;
			mat3 fallen_frame=twist(mix(drop_yaw,.035*falling_side,trail_body))*roll(falling_side*(1.46+.18*seed));
			// Keep the item rigid as the fingers release. Its centre has a
			// separate short slide and settles before the trailing sleeve.
			float release=smoothstep(.171-.063*fatal-.048*limp_run,.73-.132*fatal-.108*already_low-.084*limp_run,fall);
			release=mix(release,1.-smoothstep(.41,.938,up),returning);
			vec3 landing_spot=vec3(.011+.28*coast+.087*curve,.074+.024*impact,(.51+.121*variation)*falling_side);
			// A low rifle is already in front of the elbows. Let it tip
			// onto the snow instead of sliding back through the torso.
			landing_spot=mix(landing_spot,vec3(.78+.16*seed,.074,.408+.115*variation),lowfall*already_low);
			landing_spot.x+=slack*travel_in*.19*smoothstep(.49,.91,fall);
			// Keep the sling by the injured soldier’s trailing hand while moving.
			landing_spot=mix(landing_spot,vec3(-.12*fall_dir,.141+.071*shoulder_up,.37*falling_side),trail_body);
			vec3 carry_at=mix(holder,center+chest*vec3(-.294,.096,-.233),busy);
			vec3 axis_x=normalize(mix(mix(prop[0],slung[0],busy),fallen_frame[0],release));
			vec3 axis_y=mix(mix(prop[1],slung[1],busy),fallen_frame[1],release);
			vec3 axis_z=normalize(cross(axis_x,axis_y));
			mat3 rigid=mat3(axis_x,cross(axis_z,axis_x),axis_z);
			// The muzzle contacts the ground before the stock.
			vec3 origin=mix(carry_at,landing_spot,release);
			origin.y=max(origin.y,(.068+.57*abs(axis_x.y))*smoothstep(.06,.322,release)*(1.-trail_body));
			p=origin+rigid*p;
			if(webbing)sling_contact(p,metric,ledge,lip,resting*aim*free_grip);
			n=rigid*n;
		} else {
			p*=dig?smoothstep(.22,.69,work):0.;
			p=tool+tool_rot*p;
			n=tool_rot*n;
		}
	} else {
		// The strapped pack lags slightly behind shoulder rotation.
		float pack=(1.-smoothstep(-.215,-.146,p.x))*smoothstep(.91,1.08,p.y);
		float trail_load=sin(2.*swing_phase-.89)*travel;
		float settle_lag=follow.x-(push-stop_load);
		p.y+=pack*((.017+.005*run)*trail_load+.016*landing-.027*settle_lag+.037*change+.023*crawl*twist_crawl);
		p.z-=pack*(.059*follow.y+.038*travel*cos(phase-.63)+.022*tuck+.054*bank-.033*crawl*crawl_wave);
		p.x+=pack*(.032*decel.y-.028*decel.x);
		p.y-=pack*.026*catch0.y;
		p.x+=pack*(.032*settle_lag+.017*trail_load-.019*stop_load);
		// Keep the lower coat with the hip turn, easing into the chest.
		float skirt=(1.-smoothstep(.867,1.211,p.y))*(1.-pack);
		mat3 counter=twist(-.32*reach_swing*skirt)*pitch(.117*travel*skirt);
		p=waist+counter*(p-waist);
		n=counter*n;
		p=center+chest*(p-waist);
		n=chest*n;
	}
	if(limb<8.5)p.y=max(.005,p.y);
	if(fall>.0)physical_pose(p,n,row,limb,side,round(UV2.x),VERTEX,NORMAL,pain,texelFetch(pose_palette,ivec2(12,row),0).x,hurt_side);
	// UV2.y marks netted M1 shells only. No net on the smooth helmets.
	identity=limb==6. && mat_id==3.?UV2.y*(.46+.54*seed):seed;
	damp=effort;
	grime=fract(id*.421)*.57+.29*stress+.38*prone;
	category=limb;
	local=VERTEX;
	cloth_coord=VERTEX+vec3(seed*2.5,.0,seed);
	fabric=mat_id;
	soil=.24*(1.-smoothstep(.06,.68,p.y));
	vec3 color=COLOR.rgb;
	if(mat_id==1. || mat_id==9. || mat_id==14. || mat_id==15. || mat_id==18. || mat_id==19.)color*=mix(vec3(.59,.53,.49),vec3(1.12,1.14,1.14),sqrt(seed));
	if(mat_id==8.)color*=.83+.59*seed;
	if(mat_id==4. || mat_id==11. || mat_id==14.)n=normalize(n*.69+chest*vec3(.31,-.02,0.));
	if(mat_id==7.)color*=.7+.63*seed;
	if(mat_id==2. || mat_id==3. || mat_id==12.)color*=mix(vec3(.82,.85,.86),vec3(1.15,1.096,1.05),fract(id*.347));
	COLOR=vec4(color,1.);
	VERTEX=p;
	NORMAL=n;
}
void fragment(){
	vec2 uv=cloth_coord.xy+cloth_coord.z*vec2(.73,.266);
	float grain=texture(flecks,uv*1.52).r-.5;
	float rough=texture(flecks,uv*.357).r-.5;
	float broad=texture(flecks,uv*.086).r-.5;
	float patina=texture(flecks,uv*.028).r-.5;
	float fleck=clamp(rough*.72+grain*.58+broad*.69+patina*.46,-.6,.6);
	vec3 tone=COLOR.rgb;
	float v=local.y;
	float z=abs(local.z);
	float rim=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	float gloss=.0;
	float ar=1.;
	float bounced=.074;
	if(fabric>20.5){
		float edge=pow(1.-clamp(dot(NORMAL,VIEW),.0,1.),2.);
		float grainline=sin(local.y*475.+local.x*14.+broad*11.)*(1.-smoothstep(.47,2.,fwidth(local.y)*475.));
		if(fabric<21.5){
			tone*=.96+.36*rough+.21*broad+.117*grainline;
			tone+=vec3(.087,.054,.024)*edge;
			gloss=.146; ar=.58;
		} else if(fabric<22.5){
			tone*=.87+.34*rough+.23*grain;
			tone+=vec3(.057,.066,.073)*edge+vec3(.072,.063,.043)*smoothstep(.225,.52,fleck);
			gloss=.29; ar=.42;
		} else {
			tone*=.95+.31*rough+.24*grain;
			ar=.88;
		}
	} else if(abs(fabric-2.)<.1 || abs(fabric-12.)<.1){
		// In local rest coordinates the material grain moves with the cloth.
		// Fade the finest weave before it exceeds the pixel footprint.
		vec2 spool=vec2(uv.x*1.04+uv.y*.35,uv.y-uv.x*.19)*vec2(1560.,2350.);
		vec2 dif=fwidth(spool);
		vec2 twill=sin(spool)*(1.-smoothstep(vec2(.7),vec2(3.2),dif));
		float warp=dot(twill,vec2(.041,.045));
		float scale=(fabric>11.5?1.32:1.);
		float fold=sin(v*108.+local.z*35.+2.1*sin(v*54.+local.x*30.)+patina*3.);
		float pinch=category>1.5?1.-smoothstep(.0,.13,min(abs(v-.51),abs(v-1.11))):1.-smoothstep(.0,.16,abs(v-1.11));
		pinch+=.23*step(1.5,category);
		float crease=(.036+.089*pinch)*(.45*fold-.56*pow(abs(min(fold,.0)),3.));
		tone*=.947+scale*(warp+.17*grain+.268*rough+.298*broad+.19*patina)+crease;
		// Darken recesses below the arms, behind straps, waist and cuff lines.
		if(category<.5){
			float hollow=smoothstep(.103,.222,z)*smoothstep(1.244,1.42,v);
			float collar=1.-smoothstep(.094,.189,length(vec2(local.x,local.z)*vec2(.95,1.)));
			float pockets=1.-smoothstep(.028,.114,abs(v-.949));
			tone*=1.-.164*hollow-.19*collar*smoothstep(1.37,1.483,v)-.148*pockets;
			tone*=1.-damp*.167*smoothstep(1.19,1.51,v)*(1.-smoothstep(.04,.18,z));
		}
		if(category<.5 && v>1.113 && local.x>.098){
			float path=.152-.026*smoothstep(1.11,1.42,v);
			float stitch=1.-smoothstep(.012,.036,abs(z-path));
			tone*=1.-stitch*.134;
		}
		float spots=smoothstep(.113,.514,-fleck+.22*-broad);
		tone=mix(tone,vec3(.236,.186,.121),spots*(.53*grime+.077));
		tone+=vec3(.032,.024,.016)*smoothstep(.12,.328,fleck)+rim*.033;
	} else if(abs(fabric-3.)<.1){
		// Scuffed painted metal. The mesh curves around the crown.
		float scratches=smoothstep(.226,.42,grain+.46*rough);
		tone*=.944+.312*rough+.395*broad+.276*grain+.278*patina;
		tone=mix(tone,vec3(.55,.516,.42),scratches*(.25+.23*grime));
		if(category>5.5 && identity>.56 && v>1.718 && v<1.88 && tone.r<.69){
			vec2 net=vec2(atan(local.z,local.x)*2.86479,v*21.);
			float fibers=min(abs(fract(net.x+net.y)-.5),abs(fract(net.x-net.y)-.5));
			float d=clamp(fwidth(fibers),.012,.23);
			tone*=.55+.45*smoothstep(.021,.088+d,fibers);
			tone+=vec3(.072,.064,.043)*(1.-smoothstep(.015,.048+d*.5,fibers));
		}
		ar=.76;
		gloss=.041;
	} else if(abs(fabric-6.)<.1){
		float scratch=smoothstep(.128,.45,rough+grain*.47);
		tone*=.93+grain*.219+broad*.3+rough*.275;
		tone+=vec3(.021,.017,.013)*rim+vec3(.081,.061,.041)*scratch;
		if(category<2.5)tone+=vec3(.05,.037,.026)*smoothstep(.062,.21,local.x);
		ar=.71;
		gloss=.031;
	} else if(abs(fabric-1.)<.1){
		tone*=.967+.225*grain+.166*rough+.101*broad;
		if(v>1.527) {
			float sideburn=smoothstep(.064,.094,z)*.042;
			float chin=(1.-smoothstep(1.555+sideburn,1.613+sideburn,v))*smoothstep(-.032,.073,local.x);
			float lip=1.-smoothstep(.0,.011,abs(v-1.586));
			float moustache=(1.-smoothstep(.0,.012,abs(v-1.604)))*(1.-smoothstep(.013,.031,z));
			float stubble=clamp(chin+.7*moustache-lip*(1.-smoothstep(.01,.038,z)),0.,1.)*(.09+.50*fract(identity*3.71))*(.92+.40*rough+.27*grain);
			vec2 pore_cell=(vec2(local.z,v)+local.x*vec2(.74,-.35))*816.;
			vec2 freq=fwidth(pore_cell);
			float pores=(fract(52.982*fract(dot(floor(pore_cell),vec2(.06711,.005837))))-.5)*(1.-smoothstep(.42,1.67,max(freq.x,freq.y)));
			tone=mix(tone,vec3(.18,.157,.142),clamp(stubble*(.93+1.07*pores),.0,.84));
			float front=smoothstep(.04,.089,local.x);
			float maturity=fract(5.62*identity+.084);
			float bag=1.-smoothstep(.002,.006,abs(v-(1.645+27.*(z-.042)*(z-.042))));
			bag*=1.-smoothstep(.009,.025,abs(z-.042));
			float line=1.-smoothstep(.0008,.0043,abs(z-.024-.295*(1.61-v)));
			float smile=line*(1.-smoothstep(.005,.022,abs(v-1.602)));
			float cheek=1.-smoothstep(.012,.045,length(vec2(v-1.63,z-.062)));
			float mud=smoothstep(.07,.35,-broad-rough*.91+.36*pores);
			tone=mix(tone,vec3(.218,.16,.10),front*cheek*mud*(.16+.72*grime));
			tone*=1.-(.154+.297*maturity)*front*(.63*bag+.51*smile);
			tone+=front*cheek*vec3(.054,.013,.0);
			float smear=smoothstep(.13,.38,patina*.94+broad+rough*.46+grain*.52);
			tone=mix(tone,vec3(.237,.164,.115),(.17+.37*grime)*smear);
			float upper=smoothstep(1.605,1.719,v);
			tone*=1.-.32*upper;
			tone+=vec3(.036,.004,.0)*damp*(1.-smoothstep(.0,.036,abs(v-1.63)));
			bounced=.126+rim*.021;
			tone+=vec3(.027,.011,.003)*rim;
		}
		gloss=.018+.044*damp;
		ar=.84-.14*damp;
	} else if(abs(fabric-4.)<.1 || abs(fabric-11.)<.1) {
		tone*=abs(fabric-4.)<.1?.644:.794;
		bounced=.091;
		gloss=.046;
		ar=.59;
	} else if(abs(fabric-8.)<.1 || abs(fabric-7.)<.1){
		tone*=.865+.49*rough+.44*grain;
	}
	float earth=clamp(soil*(1.164+1.3*fleck+grime*.72),0.,.61);
	tone=mix(tone,vec3(.316,.256,.184),earth);
	float wet=weather.y*(1.-winter*.84);
	float frost=0.;
	vec3 facing=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	float above=smoothstep(.11,.87,facing.y);
	float uniform_piece=1.-step(.4,abs(fabric-2.));
	if(winter>.5){
		if(abs(fabric-1.)<.1 && v>1.527) {
			float flush=1.-smoothstep(.012,.036,abs(v-1.63));
			tone=mix(tone,tone*vec3(1.084,.933,.931),flush*.69);
			bounced+=.065;
		}
		if(uniform_piece>.5 || abs(fabric-12.)<.1 || abs(fabric-3.)<.1 || abs(fabric-6.)<.1){
			float deposit=smoothstep(.12,.48,broad*.53+rough*.716+grain*.671+patina*.53+.082*weather.y);
			float weight0=smoothstep(1.117,1.517,v);
			float wear=1.-smoothstep(.0,.285,v);
			float brim=step(1.704,v)*(1.-smoothstep(1.716,1.756,v));
			frost=clamp((.111+.478*deposit)*above*weight0+.32*deposit*(brim+wear),.0,.823);
			if(category>6.5)frost*=.14;
			float cut=uniform_piece*step(.6,v);
			tone=mix(tone,tone*vec3(.785,.852,.93),cut);
			tone=mix(tone,vec3(.84,.881,.911),frost);
			ar=mix(ar,.68,frost);
			gloss+=frost*.135;
		}
	}else{
		tone*=vec3(.992,1.,1.037);
	}
	float sky_fill=smoothstep(.04,.91,facing.y)*.056;
	tone*=1.-.052*uniform_piece;
	tone+=vec3(.091,.134,.168)*rim*(.317+.79*sky_fill)*(.55+.45*winter);
	bounced+=sky_fill*.66;
	if(fabric>1.5 && fabric<3.5 || abs(fabric-12.)<.1){
		tone*=1.-wet*(.124+.071*rough);
		gloss+=wet*.133;
		ar-=wet*(fabric>2.5?.22:.077);
		tone+=wet*rim*vec3(.032,.052,.065);
	}
	tone=wound_colour(tone,fleck,injury_state,injury_uv);
	ALBEDO=max(tone,vec3(.004));
	ROUGHNESS=ar;
	SPECULAR=gloss;
	EMISSION=tone*bounced+frost*vec3(.043,.061,.079);
	if(abs(fabric-24.)<.1) {
		ALBEDO=vec3(.0);
		SPECULAR=.0;
		EMISSION=vec3(1.,.093,.018)+COLOR.rgb*vec3(.29,1.14,1.26);
	}
}
