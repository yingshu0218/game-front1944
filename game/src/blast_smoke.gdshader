shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Atlas channels are directional light, turbulence, optical depth and coverage.
uniform sampler2D billow : filter_linear_mipmap, repeat_disable;
uniform sampler2D flecks : filter_linear_mipmap, repeat_enable;
uniform vec4 pulse = vec4(0.);
varying vec4 tint;
varying vec4 state;
varying vec4 eddy;
varying vec3 to_flash;

void vertex() {
	tint = COLOR;
	state = INSTANCE_CUSTOM;
	vec3 current = vec3(MODEL_MATRIX[2].x,0.,MODEL_MATRIX[2].z);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	float height = MODEL_MATRIX[1].y;
	if (state.w < -.5) {
		// Show the turning edge of the dust front even at a low angle.
		up = mix(up,cross(vec3(0.,1.,0.),right),.34);
	}
	vec2 axis = vec2(dot(current,right),dot(current,up));
	vec2 offset = VERTEX.xy * vec2(MODEL_MATRIX[0].x,height);
	offset += axis * dot(offset,axis) / (1. + dot(axis,axis));
	offset += axis * VERTEX.y * height * .28;
	vec3 delta = right * offset.x + up * offset.y;
	eddy = vec4(MODEL_MATRIX[0].y,MODEL_MATRIX[2].y,MODEL_MATRIX[1].x,
		(MODEL_MATRIX[0].z+delta.y) / max(.16,height));
	vec3 world = MODEL_MATRIX[3].xyz+delta;
	to_flash = (pulse.xyz-world)*.16;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world,1.);
}

void fragment() {
	vec2 q = UV * 2. - 1.;
	float seed = fract(state.x);
	float age = state.y;
	float decay = state.z;
	float spin = eddy.x;
	float stir = eddy.y;
	bool oil = state.w > 1.5 && state.w < 2.5;
	bool low = state.w < -.5;
	bool fine = state.w > 2.5 || low;
	float breakup = clamp(.09+.72*decay+.46*stir+(fine ? .18 : 0.),0.,1.);
	// Fold the edges back around a rising core. Scroll in simulation time,
	// with different rates on adjoining scales, so a pause freezes the flow.
	vec2 key = vec2(seed,fract(15.83*seed));
	vec2 adv = vec2(.016*(seed-.5),.023)*age;
	vec2 p = mat2(vec2(cos(spin),sin(spin)),vec2(-sin(spin),cos(spin)))*q;
	float a = texture(flecks,p*.071+key+adv).r-.5;
	float b = texture(flecks,p*.124-key.yx+vec2(adv.y,.083*a)).r-.5;
	vec2 warp = vec2(b,-a);
	float radius = dot(q,q);
	vec2 curl = vec2(-q.y,q.x) * (a-b) * (.64+.46*stir);
	vec2 v = p + warp*(.25+.39*breakup+.26*radius) + curl;
	float c = texture(flecks,v*vec2(.26,low ? .54 : .32)+key.yx+adv*1.36).r-.5;
	vec2 tile = vec2(mod(floor(state.x),2.),floor(state.x*.5));
	vec4 cloud = texture(billow,(tile+clamp(.5+.5*v,.003,.997))*.5);
	float turbulence = a*.69 + b*.48 + c*.35 + (cloud.g-.5)*.23;
	// A continuous inner extinction gradient replaces the hard atlas outline.
	// The wind peels thinner wisps off first, leaving a darker central mass.
	float edge = 1.-smoothstep(.045,1.1,radius+.38*turbulence);
	float thickness = cloud.b*.54+cloud.a*.17+edge*.66+turbulence*.52;
	float density = smoothstep(.04+.31*breakup,1.24,thickness);
	float rim = 1.-smoothstep(.56,1.,max(abs(q.x),abs(q.y)));
	float ground = smoothstep(-.035,.16,eddy.w+.04*turbulence);
	float alpha = (density*.91+edge*.26)*rim*ground*(1.-.37*breakup);
	// Sunlight scatters through thin caps. The foot remains cool in shadow.
	float light = clamp(.21+.61*cloud.r-.19*q.y+turbulence*.43-.19*density,0.,1.);
	float scatter = light*light*(1.-.54*decay)*(oil ? .31 : .64);
	vec3 shade = mix(vec3(.59,.62,.69),vec3(1.48,1.43,1.38),light);
	vec3 smoke = tint.rgb*shade*(1.-density*.14)+vec3(.48,.44,.39)*scatter;
	float glow = eddy.z*smoothstep(.03,.8,thickness)*(.65+.35*q.y+.57*turbulence);
	float spill = max(0.,1.-dot(to_flash,to_flash));
	glow += .143*pulse.w*spill*spill*(.41+light)*(1.-eddy.z);
	ALBEDO = smoke + vec3(1.,.39,.087)*glow;
	ALPHA = tint.a * alpha;
}
