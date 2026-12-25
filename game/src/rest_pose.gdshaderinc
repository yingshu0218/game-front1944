vec3 joint(vec3 a,vec3 b,float l1,float l2,vec3 pole){
	vec3 delta=b-a;
	float d=max(.001,length(delta));
	vec3 u=delta/d;
	vec3 planar=pole-u*dot(u,pole);
	vec3 hinge=planar/max(length(planar),.001);
	float along=(l1*l1-l2*l2+d*d)/max(.002,2.*d);
	float offset=sqrt(max(.000025,l1*l1-along*along));
	return a+u*along+hinge*offset;
}
// Shared by both detail levels. Local +x points towards the sights.
// Spread the feet before placing the fore-end. The plant survives a duck.
// x = contact clock, y = leading side, z/w = world-locked sole offsets.
// Work in the actor frame. The sign of the stride never changes during
// the stop, even if the soldier ducks or tracks a different target.
vec3 wall_base(vec4 feet,float side) {
	float rear=step(side*(feet.y*2.-1.),0.);
	float contact=mix(smoothstep(.0,.47,feet.x),smoothstep(.38,1.,feet.x),rear);
	float angle=(mix(feet.z,feet.w,rear)*255.-127.)/127.;
	// A large sight change can leave the old foot across the midline
	// while its partner takes the first shuffle. Keep the knee on its side.
	float inward=side*(1.-2.*rear);
	return vec3(contact,rear,inward*clamp(inward*angle,-.30,.53));
}
vec3 wall_yaw(vec3 p,float a) {
	float c=cos(a), s=sin(a);
	return vec3(c*p.x-s*p.z,p.y,s*p.x+c*p.z);
}
// Anchor the rear boot at its toe. The heel can rise under a crouching
// soldier without either foot following changes in parapet height.
float rear_angle(float hip_y,float style) {
	return -(1.07+.13*style)*(1.-smoothstep(.57,.825+.082*style,hip_y));
}
float shuffle_lift(float channel,float rear) {
	float turn=(channel*255.-127.)/127.;
	return max(.0,turn*(1.-2.*rear));
}
vec3 cover_foot(float side,float style,vec3 sole,float angle) {
	float spread=.315+.05*style;
	// Set the trailing foot farther back before lifting the heel. Rotating
	// the toe (.204,-.102) around the ankle must leave its contact fixed.
	vec3 pose=vec3(mix(spread,-.49-.026*style,sole.y),.108,(.242-.046*style)*side);
	vec2 pivot=vec2(.204*(1.-cos(angle))-.102*sin(angle),.102*(cos(angle)-1.)-.204*sin(angle));
	pose+=wall_yaw(vec3(pivot,.0),.169*side);
	return wall_yaw(pose,sole.z);
}
// The back knee comes under the hip on a high rest and makes contact
// during a low reload. Keep the shin length as the toe rolls underneath.
vec3 rear_knee(vec3 foot,float hip_y,float side,float yaw,float shuffle) {
	// The cloth extends below the hinge. Leave the knee on its contact
	// patch through breathing and kick, lift only when the hips rise.
	float pad=.068+smoothstep(.607,.79,hip_y)*max(.0,hip_y-.49)+.028*shuffle;
	float dy=pad-foot.y;
	vec3 shin=vec3(sqrt(max(.005,.398*.398-dy*dy)),dy,-.022*side);
	return foot+wall_yaw(shin,yaw);
}
// The pelvis crosses onto the braking leg as the other heel clears.
vec3 brake_weight(vec4 feet) {
	float weight=smoothstep(.05,.46,feet.x)*(1.-smoothstep(.53,1.,feet.x));
	return vec3(.039,-.055,.069*(2.*feet.y-1.))*weight;
}
float cover_bend(float top, float style) {
	return -.452+.17*smoothstep(1.04,1.53,top)+.14*(style-.5);
}
float cover_weight(float support, float kick, float recovery) {
	return smoothstep(.09,.92,support)*(.106-.036*kick+.012*recovery);
}
// Fold a little deeper behind a short lip, leaving the feet planted.
// Local height includes trench depth and the variation in soldier scale.
float cover_fold(vec3 lip,float scale_y,float tuck) {
	float h=lip.z*(255./127.)/scale_y;
	return tuck*lip.x*(1.-smoothstep(.88,1.31,h));
}
