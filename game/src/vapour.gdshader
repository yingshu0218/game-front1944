shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// The same sample row, character seed and breath clock as the body shader.
uniform float elapsed=0.;
uniform sampler2D pose_palette:filter_nearest,repeat_disable;
uniform sampler2D flecks:repeat_enable,filter_linear_mipmap;
varying vec3 drift;
void vertex(){
	float id=INSTANCE_CUSTOM.y;
	int row=int(INSTANCE_CUSTOM.w);
	vec4 step0=texelFetch(pose_palette,ivec2(0,row),0);
	vec4 stance=texelFetch(pose_palette,ivec2(1,row),0);
	vec4 hands=texelFetch(pose_palette,ivec2(2,row),0);
	vec4 load0=texelFetch(pose_palette,ivec2(3,row),0);
	vec4 eyes=texelFetch(pose_palette,ivec2(6,row),0);
	float seed=fract(id*.618034+.321);
	float t=elapsed*(.937+.116*seed)+id*.857;
	float effort=load0.g;
	float age=fract((t*2.39+effort*1.1-.325)/TAU);
	float a=clamp(age/.354,.0,1.);
	float speed=step0.x;
	float run=step0.y;
	float sit=smoothstep(.092,.91,stance.x);
	vec4 action=texelFetch(pose_palette,ivec2(8,row),0);
	vec4 trail=texelFetch(pose_palette,ivec2(9,row),0);
	float low=stance.z;
	float turn=(eyes.x*255.-127.)/116.;
	float surge=load0.r*(255./127.)-1.;
	float gait=INSTANCE_CUSTOM.x-PI*mix(.615,.372,run);
	float bob=speed*mix(.024*cos(2.*gait+.05),-.043*cos(2.*gait+.23),run);
	float dip=(.023+.027*run)*speed+.068*action.y+.041*action.x+.033*trail.w;
	float hip=.909+(bob-dip)*(1.-.86*sit)-.396*sit-.126*low*(1.-sit)-.034*sin(PI*sit);
	float angle=.052+(.209*run+.085)*speed*(1.-.93*sit)+.139*action.x-.079*action.y+.065*(trail.x*(255./127.)-1.)+.035*effort+.161*sit+.288*low*(1.-.86*sit)+.13*sin(PI*sit)+.106*eyes.z;
	vec3 neck=vec3(-.044*sit-.043*low+.052*action.x-.072*action.y+.62*sin(angle),hip+.61*cos(angle),speed*cos(gait)*.05);
	float yaw=turn+.55*max(.0,(hands.w*255.-127.)/127.);
	vec3 heading=vec3(cos(yaw),0.,sin(yaw));
	vec3 origin=neck+vec3(.02,.068,0.)+heading*(.158+.29*a);
	origin+=vec3(-.32*speed*a*a,.214*a*a,.065*a*cos(t*4.7));
	vec3 right=INV_VIEW_MATRIX[0].xyz;
	vec3 up=INV_VIEW_MATRIX[1].xyz;
	vec3 scatter=right*VERTEX.x*(.09+.425*a)+up*VERTEX.y*(.072+.274*a);
	vec3 place=(MODEL_MATRIX*vec4(origin,1.)).xyz+scatter;
	place+=vec3(-.161,.02,.055)*a*a;
	VERTEX=(inverse(MODEL_MATRIX)*vec4(place,1.)).xyz;
	float cover=1.-smoothstep(.0,.32,stance.y+hands.z+stance.w);
	drift=vec3(seed+.031*a,a,cover*smoothstep(.0,.16,a)*(1.-smoothstep(.15,1.,a))*(.255+.17*effort));
}
void fragment(){
	vec2 d=UV*2.-1.;
	float f=texture(flecks,UV*.023+drift.x).r;
	float g=texture(flecks,UV*.065-drift.x).r;
	float cloud=1.-smoothstep(.126,1.02,length(d)+.379*(.5-f));
	ALBEDO=vec3(.873,.902,.941);
	ALPHA=cloud*drift.z*(.211+.866*f+.396*g);
}
