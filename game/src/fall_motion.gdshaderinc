// Hip, chest and first compression. Both mesh densities use the same
// timing. The pose byte stores the eight silhouettes and loss of support.
vec3 fall_contacts(float phase, float form, float fatal, float prone) {
	float low=smoothstep(.12,.78,prone);
	float hips=smoothstep(.125,.64,phase);
	float chest=smoothstep(.21,.755,phase);
	float contact=.69;
	if(form==1.){
		hips=smoothstep(.065,.51,phase);
		chest=smoothstep(.34,.826,phase);
		contact=.51;
	}else if(form==2. || form==0.){
		// The knee takes the weight before the pelvis gives way.
		hips=.61*smoothstep(.095,.385,phase)+.39*smoothstep(.426,.70,phase);
		chest=smoothstep(.32,.787,phase);
	}else if(form==3. || form==7.){
		// A moving body pitches forward. Only a conscious casualty
		// checks the descent on an outstretched hand.
		float brace=float(form==7.)*(1.-fatal);
		float catch_weight=.68*smoothstep(.14,.54,phase)+.32*smoothstep(.62,.849,phase);
		chest=mix(smoothstep(.107,.703,phase),catch_weight,brace);
		contact+=.09*brace;
	}
	// A prone casualty loses elbow support. Never lift the hips first.
	hips=mix(hips,smoothstep(.12,.57,phase),low);
	chest=mix(chest,smoothstep(.106,.565,phase),low);
	contact=mix(contact,.47,low);
	float compress=sin(PI*smoothstep(contact-.043,contact+.152,phase));
	return vec3(hips,chest,compress);
}
