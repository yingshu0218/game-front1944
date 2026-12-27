shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Atlas channels are directional light, turbulence, optical depth and coverage.
uniform sampler2D billow : filter_linear_mipmap, repeat_disable;
uniform sampler2D flecks : filter_linear_mipmap, repeat_enable;
varying vec4 tint;
varying vec4 state;
varying vec2 eddy;

void vertex() {
	tint = COLOR;
	state = INSTANCE_CUSTOM;
	eddy = vec2(MODEL_MATRIX[0].y, MODEL_MATRIX[2].y);
	vec3 p = MODEL_MATRIX[3].xyz;
	vec3 current = vec3(MODEL_MATRIX[2].x, 0., MODEL_MATRIX[2].z);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	if (state.w < -.5) {
		// A mat of dust over the soil. Keep the long axis in world space.
		up = cross(vec3(0.,1.,0.),right) + vec3(0.,.15,0.);
	}
	vec2 axis = vec2(dot(current,right),dot(current,up));
	vec2 offset = VERTEX.xy * vec2(MODEL_MATRIX[0].x, MODEL_MATRIX[1].y);
	offset += axis * dot(offset,axis) / (1. + dot(axis,axis));
	offset += axis * VERTEX.y * MODEL_MATRIX[1].y * .19;
	p += right * offset.x + up * offset.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p,1.);
}

void fragment() {
	vec2 q = UV * 2. - 1.;
	float seed = fract(state.x);
	float age = state.y;
	float decay = state.z;
	float spin = eddy.x;
	float stir = eddy.y;
	bool oil = state.w > 1.5 && state.w < 2.5;
	bool fine = state.w > 2.5 || state.w < -.5;
	// Slow unrolling of the outer mantle, faster folds behind the shock.
	vec2 p = mat2(vec2(cos(spin),sin(spin)), vec2(-sin(spin),cos(spin)))*q;
	vec2 key = vec2(seed,fract(15.83*seed));
	vec2 adv = vec2(.012,.026)*age;
	float a = texture(flecks,p*.094+key+adv).r;
	float b = texture(flecks,p*.157-key.yx+vec2(.08*a,adv.y)).r;
	float c = texture(flecks,p*.484+key.yx-adv*.76+.062*b).r;
	float turbulence = (a-.5)*.77 + (b-.5)*.54 + (c-.5)*.32;
	float breakup = clamp(.13 + .62*decay + .31*stir + (fine ? .19 : 0.), .0, 1.);
	vec2 v = p + vec2(a-.5,b-.5)*(.13+.43*breakup);
	vec2 tile = vec2(mod(floor(state.x),2.),floor(state.x*.5));
	vec4 cloud = texture(billow,(tile+clamp(.5+.5*v,.003,.997))*.5);
	float light = clamp(cloud.r + turbulence*.27 - q.y*.076, .0, 1.);
	float depth = cloud.b + .38*(cloud.g-.5);
	vec3 body = tint.rgb*(.68+.68*light+turbulence*.26);
	vec3 rim = mix(vec3(.24,.217,.184), vec3(.126,.115,.107),float(oil));
	ALBEDO = body + rim*light*light*(1.-breakup*.67);
	// At the end of its life a puff tears into strands before becoming clear.
	float density = depth*.41 + .33 + turbulence - .55*breakup;
	float mist = smoothstep(-.34,.49,density);
	float fringe = 1.-smoothstep(.53,1.,dot(q,q)+.18*turbulence);
	float envelope = mix(cloud.a,fringe,breakup*.68);
	float mask = 1.-smoothstep(.79,1.,max(abs(q.x),abs(q.y)));
	ALPHA = tint.a * envelope * mix(.8+.15*depth,mist,breakup) * mask;
}
