// Local pitch, yaw and roll. The ribcage reacts at contact, then the
// loaded knee or arm yields. The direction is a torque, never a launch.
vec3 hit_rotation(vec4 sample0, float snap, float side, float low){
	float zone=round(sample0.x*255.);
	float fold=sample0.y;
	vec2 force=(sample0.zw*255.-127.)/127.;
	float chest=float(zone==0.);
	float arm=float(zone==1.);
	float leg=float(zone==2.);
	float shoulder=float(zone==3.);
	float torque=side*(arm*.21+shoulder*.30+chest*.069);
	float pitch0=-snap*force.x*(.083-.048*leg)-fold*(.277*chest+.117*leg+.072*arm);
	float yaw0=snap*(torque+.108*force.y)+fold*side*(.094*shoulder-.072*arm);
	float roll0=side*(snap*(.174*shoulder+.068*arm)+fold*(.16*leg+.087*arm));
	return vec3(pitch0*(1.-.82*low),yaw0*(1.-.36*low),roll0+.10*force.y*snap);
}

// The stock moves with the hands even while the forward elbow goes slack.
vec2 grip_loss(vec4 sample0,float side,float prone){
	float zone=round(sample0.x*255.);
	float grip=sample0.y*(float(zone==1.)+.81*float(zone==3.));
	return vec2(-grip*(.298-.226*prone),side*grip*.195);
}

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
	float elbow=mix(.57*smoothstep(.058,.34,phase)+.43*smoothstep(.325,.63,phase),
		smoothstep(.055,.497,phase),fatal);
	chest=mix(chest,elbow,low);
	contact=mix(contact,.47,low);
	float compress=sin(PI*smoothstep(contact-.043,contact+.152,phase));
	return vec3(hips,chest,compress);
}
