shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
#include "res://src/rest_pose.gdshaderinc"
#include "res://src/locomotion.gdshaderinc"
// A ground projection of the interpolated posture. This soft shadow is also
// available in the Web and lightweight renderers without a shadow-map pass.
uniform float winter=0.;
uniform vec3 skies=vec3(1.,0.,0.);
uniform sampler2D pose_palette : filter_nearest, repeat_disable;
varying vec2 world;
varying vec4 shape;
varying vec2 cast_axis;
varying vec4 support_points;
varying vec3 knee_patch;
varying vec2 weight;
void vertex(){
	shape=INSTANCE_CUSTOM;
	cast_axis=mix(vec2(-.794,-1.018),vec2(-1.028,-1.315),winter);
	float height=shape.w;
	vec2 size=vec2(2.73+.58*(1.-smoothstep(.43,1.28,height)))+abs(cast_axis)*height;
	world=VERTEX.xz*size+cast_axis*(height*.49);
	VERTEX.xz=world;
	// Contacts use the same dense instance order as the pose rows. Move
	// the two shadow origins onto the stance when the soldier plants.
	vec2 stride=shape.xy*shape.z+vec2(-shape.y,shape.x)*.163;
	support_points=vec4(stride,-stride);
	weight=vec2(.0);
	knee_patch=vec3(.0);
	vec4 feet=texelFetch(pose_palette,ivec2(26,INSTANCE_ID),0);
	if(feet.x>.0 && height>1.1){
		vec4 pose=texelFetch(pose_palette,ivec2(1,INSTANCE_ID),0);
		float active_pose=(1.-pose.w)*smoothstep(1.1,1.44,height);
		float lead=2.*feet.y-1.;
		vec3 front=wall_base(feet,lead);
		vec3 back=wall_base(feet,-lead);
		float swing=(texelFetch(pose_palette,ivec2(27,INSTANCE_ID),0).a*255.-127.)/127.;
		vec2 seat=vec2(front.x,back.x)*active_pose;
		weight=seat*(1.-.72*max(vec2(swing,-swing),vec2(.0)));
		mat2 frame=mat2(shape.xy,vec2(-shape.y,shape.x))*1.14;
		vec2 toe=frame*cover_foot(lead,.5,front,.0).xz;
		vec2 heel=frame*cover_foot(-lead,.5,back,.0).xz;
		float low=smoothstep(.29,.72,pose.x);
		heel+=frame*wall_yaw(vec3(.175,0.,-.026*lead),back.z).xz*low;
		support_points.xy=mix(stride*lead,toe,seat.x);
		support_points.zw=mix(-stride*lead,heel,seat.y);
		knee_patch=vec3(frame*wall_yaw(vec3(.045,.0,-.194*lead),back.z).xz,weight.y*low);
	}else if(height>1.1){
		vec4 pose=texelFetch(pose_palette,ivec2(1,INSTANCE_ID),0);
		vec4 transfer=stance_sample(texelFetch(pose_palette,ivec2(28,INSTANCE_ID),0),1.);
		float strength=abs(transfer.x)*(1.-transfer.w)*(1.-pose.w)*smoothstep(1.1,1.44,height);
		if(strength>.001){
			vec4 custom=texelFetch(pose_palette,ivec2(17,INSTANCE_ID),0);
			vec4 alternate=texelFetch(pose_palette,ivec2(18,INSTANCE_ID),0);
			strength*=1.-clamp(dot(custom,vec4(1.))+alternate.x+alternate.y,0.,1.);
			float sit=smoothstep(.092,.91,pose.x);
			float lead=sign(transfer.x);
			mat2 frame=mat2(shape.xy,vec2(-shape.y,shape.x))*1.14;
			vec2 reach=vec2(kneel_reach(sit,0.),kneel_reach(sit,1.));
			weight=strength*smoothstep(vec2(.64),vec2(.98),reach);
			support_points.xy=mix(stride*lead,frame*vec2(.393,.176*lead),weight.x);
			support_points.zw=mix(-stride*lead,frame*vec2(-.417,-.176*lead),weight.y);
			knee_patch=vec3(frame*vec2(-.039,-.18*lead),weight.y);
		}
	}
}
float bone(vec2 p,vec2 a,vec2 b,float radius,float blur){
	vec2 ab=b-a;
	float u=clamp(dot(p-a,ab)/max(.0001,dot(ab,ab)),0.,1.);
	return 1.-smoothstep(radius-blur,radius+blur,length(p-a-u*ab));
}
void fragment(){
	vec2 dir=shape.xy;
	vec2 across=vec2(-dir.y,dir.x);
	float tall=shape.w;
	float lean=1.-smoothstep(1.47,1.9,tall);
	float flatness=1.-smoothstep(.41,1.28,tall);
	vec2 hip=cast_axis*tall*.49-dir*flatness*.26;
	vec2 neck=cast_axis*tall*.813+dir*(.064+.23*lean+.412*flatness);
	vec2 head=cast_axis*tall*.941+dir*(.093+.224*lean+.71*flatness);
	float aa=clamp(fwidth(world.x)+fwidth(world.y),.012,.224);
	float haze=.071+aa*.73;
	float limb=max(bone(world,support_points.xy-dir*flatness,hip,.128,haze),bone(world,support_points.zw-dir*flatness,hip,.128,haze));
	float torso=bone(world,hip-dir*.13,neck-dir*.18,.317,haze+.063);
	float shoulders=bone(world,neck+across*.206,neck-across*.206,.193,haze+.04);
	float cap=bone(world,neck,head,.176,haze+.05);
	float cast_mask=max(max(limb,cap),max(shoulders,torso));
	float shadow=cast_mask*dot(skies,vec3(.474,.118,.218));
	float root=1.-smoothstep(.06,.791+flatness*.213,length(world-dir*flatness*.16));
	float base=bone(world,-dir*.89,dir*.866,.329,.28)*flatness;
	float contact=max(root*root*.514,base*.447);
	if(weight.x+weight.y>.0){
		float toe=bone(world,support_points.xy-.09*dir,support_points.xy+.195*dir,.118,haze)*weight.x;
		float heel=bone(world,support_points.zw-.046*dir,support_points.zw+.09*dir,.105,haze)*weight.y;
		float pad=bone(world,support_points.zw,knee_patch.xy,.127,haze)*knee_patch.z;
		contact=max(contact,max(max(toe,heel)*.62,pad*.53));
	}
	ALBEDO=mix(vec3(.108,.105,.087),vec3(.189,.257,.368),winter);
	ALPHA=contact+shadow*(1.-contact);
}
