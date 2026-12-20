// Both uniforms use the same two neck rings and head pivot (bake_people.gd).
// The lower ring remains embedded in the coat. Only the upper ring, part
// of the torso mesh, must travel with the skull as the head turns.
const vec3 SKULL_PIVOT = vec3(.017,1.524,0.);
const vec3 NECK_TOP = vec3(.017,1.630,0.);
const vec3 NECK_REST = vec3(.017,.607,0.);

bool upper_neck(float part, float material_id, float height) {
	return part<.5 && material_id==1. && height>1.55;
}

// A cheek weld is a preference. Bound its displacement along the moving
// chest axes, even during a change of rest height, recoil or a fall.
vec3 head_socket(vec3 torso, mat3 chest, vec3 target) {
	vec3 rest=torso+chest*NECK_REST;
	vec3 delta=target-rest;
	vec3 excursion=(transpose(chest)*delta)/vec3(.058,.026,.048);
	return rest+delta*inversesqrt(max(1.,dot(excursion,excursion)));
}

// Blending transformed vertices directly can flatten the face halfway
// through a large turn. Rebuild the third axis from the other two.
mat3 head_rotation(mat3 free_look, mat3 aimed, float weight) {
	vec3 f=mix(free_look[0],aimed[0],weight);
	vec3 lateral=cross(f,mix(free_look[1],aimed[1],weight));
	if(dot(lateral,lateral)<.00001) return free_look;
	f=normalize(f);
	lateral=normalize(lateral);
	return mat3(f,cross(lateral,f),lateral);
}

void attach_head(inout vec3 p, inout vec3 n, bool upper, vec3 pivot, mat3 facing, mat3 chest) {
	if(upper){
		// Embed the end of the neck inside the skull, without twisting
		// the collar when the soldier looks over a shoulder.
		p=pivot+facing*(NECK_TOP-SKULL_PIVOT)+chest*(p-NECK_TOP)*.80;
		n=chest*n;
	}else{
		p=pivot+facing*p;
		n=facing*n;
	}
}
