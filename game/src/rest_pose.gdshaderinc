// Shared by both detail levels. Local +x points towards the sights.
// Spread the feet before placing the fore-end. The plant survives a duck.
// x = contact clock, y = leading side, z/w = world-locked sole offsets.
// Work in the actor frame. The sign of the stride never changes during
// the stop, even if the soldier ducks or tracks a different target.
vec3 wall_base(vec4 feet,float side) {
	float rear=step(side*(feet.y*2.-1.),0.);
	float contact=mix(smoothstep(.0,.47,feet.x),smoothstep(.38,1.,feet.x),rear);
	float angle=(mix(feet.z,feet.w,rear)*255.-127.)/127.;
	return vec3(contact,rear,angle);
}
vec3 wall_yaw(vec3 p,float a) {
	float c=cos(a), s=sin(a);
	return vec3(c*p.x-s*p.z,p.y,s*p.x+c*p.z);
}
vec3 cover_foot(float side,float style,vec3 sole,float kneel) {
	vec3 pose=vec3(.014+(.21+.103*style)*(1.-2.*sole.y), .108, (.263-.064*style)*side);
	pose=mix(pose,vec3(mix(.338,-.351,sole.y),mix(.108,.231,sole.y),.207*side),kneel);
	return wall_yaw(pose,sole.z);
}
// The pelvis crosses onto the braking leg as the other heel clears.
vec3 brake_weight(vec4 feet) {
	float weight=smoothstep(.05,.46,feet.x)*(1.-smoothstep(.53,1.,feet.x));
	return vec3(.039,-.055,.069*(2.*feet.y-1.))*weight;
}
float cover_bend(float top, float style) {
	return -.548+.22*smoothstep(1.04,1.53,top)+.102*(style-.5);
}
float cover_weight(float support, float kick, float recovery) {
	return smoothstep(.09,.92,support)*(.106-.036*kick+.012*recovery);
}
// Low ledges allow one knee down. Keep the leg choice on the same
// soldier through the entire raise, shot and return to shelter.
float cover_knee(float top, float style, float plant) {
	return plant*(1.-smoothstep(1.22,1.36,top))*step(.58,style);
}

// Fold a little deeper behind a short lip, leaving the feet planted.
// Local height includes trench depth and the variation in soldier scale.
float cover_fold(vec3 lip,float scale_y,float tuck) {
	float h=lip.z*(255./127.)/scale_y;
	return tuck*lip.x*(1.-smoothstep(.88,1.31,h));
}
