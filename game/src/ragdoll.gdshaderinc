// Same articulation for the close mesh, the distant mesh and a released
// rifle. Points are packed in instance-local space by ranks.gd.
uniform sampler2D body_palette : filter_nearest, repeat_disable;
vec3 joint_at(int row_id,int index0) {
	return texelFetch(body_palette,ivec2(index0,row_id),0).xyz;
}
vec3 reliable_direction(vec3 v,vec3 fallback) {
	return dot(v,v)>.000001 ? normalize(v) : fallback;
}
mat3 spine_frame(vec3 axis,vec3 across) {
	vec3 y=reliable_direction(axis,vec3(0.,1.,0.));
	vec3 ref=abs(y.z)<.96 ? vec3(0.,0.,1.) : vec3(1.,0.,0.);
	vec3 x=reliable_direction(cross(y,across),normalize(cross(y,ref)));
	return mat3(x,y,cross(x,y));
}
mat3 along_frame(vec3 axis,vec3 across) {
	vec3 x=reliable_direction(axis,vec3(1.,0.,0.));
	vec3 ref=abs(x.z)<.96 ? vec3(0.,0.,1.) : vec3(0.,1.,0.);
	vec3 y=reliable_direction(cross(across,x),normalize(cross(ref,x)));
	return mat3(x,y,cross(x,y));
}
void physical_pose(inout vec3 pos,inout vec3 norm,int row_id,float section,float side0,
		float material_id,vec3 source,vec3 original,vec4 pain0,float breath0,float injury_side) {
	vec4 base=texelFetch(body_palette,ivec2(0,row_id),0);
	float influence=base.w;
	if(influence>0. && section<7.5) {
		vec3 hip0=base.xyz;
		vec3 l=joint_at(row_id,2);
		vec3 r=joint_at(row_id,3);
		vec3 shoulders=(l+r)*.5;
		mat3 frame0=spine_frame(shoulders-hip0,r-l);
		vec3 out_pos;
		vec3 out_normal=original;
		int k=side0>0. ? 1 : 0;
		bool collar=upper_neck(section,material_id,source.y);
		// Only a conscious wounded soldier breathes and guards the injury.
		float tense=dot(pain0,vec4(1.));
		float moving=.011*breath0+.022*tense;
		float hurt=step(.0,side0*injury_side);
		if(section<.5 && !collar){
			vec3 d=source-vec3(0.,.917,0.);
			d.y*=clamp(length(shoulders-hip0)/.516,.88,1.16);
			out_pos=hip0+frame0*d;
			out_pos.y+=smoothstep(.92,1.33,source.y)*moving;
			out_normal=frame0*original;
		}else if(collar || (section>5.5 && section<6.5)){
			// The collar and skull share one constrained pivot, including
			// when the helmet hits a different surface than the shoulder.
			vec3 head=joint_at(row_id,4);
			vec3 bend=reliable_direction(head-shoulders,frame0[1]);
			mat3 skull=spine_frame(frame0[1]*.18+bend,r-l);
			vec3 pivot=shoulders+frame0*vec3(.017,.091,.0);
			pivot.y+=moving*1.25;
			out_pos=collar ? source : source-SKULL_PIVOT;
			attach_head(out_pos,out_normal,collar,pivot,skull,frame0);
		}else if(section>6.5){
			vec3 stock=joint_at(row_id,18);
			vec3 tip=joint_at(row_id,19);
			float spin0=texelFetch(body_palette,ivec2(18,row_id),0).w;
			float sine=sin(spin0);
			float cosine=cos(spin0);
			mat3 bank=mat3(vec3(1.,.0,.0),vec3(.0,cosine,sine),vec3(.0,-sine,cosine));
			mat3 weapon=along_frame(tip-stock,vec3(.0,.0,1.))*bank;
			out_pos=mix(stock,tip,.438)+weapon*source;
			if(material_id==24.)out_pos=tip;
			out_normal=weapon*original;
		}else if(section<1.5){
			vec3 ankle=joint_at(row_id,13+k);
			mat3 shoe=along_frame(joint_at(row_id,15+k)-ankle,frame0[2]);
			out_pos=ankle+shoe*(source-vec3(.0,.107,.111*side0));
			out_normal=shoe*original;
		}else{
			vec3 a;
			vec3 b;
			vec3 pivot;
			float len0;
			if(section<3.5){
				vec3 knee=joint_at(row_id,11+k);
				knee.y+=.097*hurt*pain0.z+.042*pain0.x;
				bool shin=section<2.5;
				// Both trouser tops follow the coat's rigid waist, even on a
				// substep where a stone has just pushed one hip sideways.
				a=shin ? knee : hip0+frame0[2]*(.111*side0);
				b=shin ? joint_at(row_id,13+k) : knee;
				pivot=vec3(.0,shin?.486:.917,.111*side0);
				len0=shin?.379:.431;
			}else{
				vec3 shoulder=joint_at(row_id,2+k);
				shoulder.y+=moving;
				vec3 elbow=joint_at(row_id,7+k);
				vec3 hand=joint_at(row_id,9+k);
				float protect=(1.-hurt)*(pain0.y+pain0.w)+.6*pain0.x+.35*hurt*pain0.z;
				hand=mix(hand,joint_at(row_id,1)+frame0[2]*(.105*injury_side),.46*protect);
				hand.y+=.073*protect+.027*tense;
				elbow.y+=.038*tense;
				bool lower_arm=section>4.5;
				a=lower_arm ? elbow : shoulder;
				b=lower_arm ? hand : elbow;
				pivot=vec3(.0,lower_arm?1.135:1.433,.232*side0);
				len0=lower_arm?.302:.298;
			}
			mat3 bone0=spine_frame(a-b,frame0[2]);
			vec3 d=source-pivot;
			// Interpolate along the actual segment. Adjacent sections meet
			// at the same pivot even while a contact shortens a bone.
			out_pos=a+(a-b)*(d.y/len0)+bone0[0]*d.x+bone0[2]*d.z;
			out_normal=bone0*original;
		}
		pos=mix(pos,out_pos,influence);
		norm=reliable_direction(mix(norm,out_normal,influence),out_normal);
	}
}
