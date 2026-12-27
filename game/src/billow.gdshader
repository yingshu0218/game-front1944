shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// R sunlight, G turbulence, B internal depth, A integrated opacity.
uniform sampler2D billow : filter_linear_mipmap, repeat_disable;
uniform sampler2D flecks : filter_linear_mipmap, repeat_enable;
varying vec4 tint;
varying vec4 cue;

void vertex() {
	tint = COLOR;
	cue = INSTANCE_CUSTOM;
	vec3 p = MODEL_MATRIX[3].xyz;
	vec3 span = MODEL_MATRIX[0].xyz;
	float height = length(MODEL_MATRIX[1].xyz);
	if (cue.w < -1.0) {
		// Shadow in the terrain plane.
		p += span * VERTEX.x + MODEL_MATRIX[1].xyz * VERTEX.y;
	} else if (cue.w > 2.0) {
		// The skirt lies almost flat above the ground. A vertical quad here
		// would cut off in a hard line where its lower half meets the soil.
		vec3 right = INV_VIEW_MATRIX[0].xyz;
		vec3 away = cross(vec3(0.,1.,0.),right);
		p += right * VERTEX.x * length(span) + (away + vec3(0.,.19,0.)) * VERTEX.y * height;
	} else if (cue.w < 0.0) {
		// A jet leans in world space and foreshortens as the camera turns.
		vec3 side = cross(span, INV_VIEW_MATRIX[2].xyz);
		side /= max(0.0001, length(side));
		p += span * VERTEX.x + side * VERTEX.y * height;
	} else {
		p += INV_VIEW_MATRIX[0].xyz * VERTEX.x * length(span);
		p += INV_VIEW_MATRIX[1].xyz * VERTEX.y * height;
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float age = cue.y;
	float seed = fract(cue.x);
	vec2 shift = vec2(seed, fract(seed * 17.34));
	float n = texture(flecks, shift + q * vec2(cue.w == -1. ? .318 : .089,.089) + vec2(.012, .054) * age).r;
	if (cue.w < -1.0) {
		ALBEDO = tint.rgb;
		ALPHA = tint.a * (1.0 - smoothstep(.05, .96, dot(q,q) + (n-.5)*.44));
	} else {
		bool jet = cue.w < 0.0;
		bool skirt = cue.w > 2.0;
		float r = jet ? -1.57 : cue.w - (skirt ? 4.0 : 1.0);
		if (jet) {
			// Widen the footing and break the tip away into flying soil.
			q.y = (q.y + (n-.5)*.58) / (.41 + .59 * sqrt(max(.0,1.0 - UV.x)));
		}
		vec2 p = mat2(vec2(cos(r),sin(r)),vec2(-sin(r),cos(r))) * q;
		float fine = texture(flecks, shift.yx + p * .36 + vec2(.02,.072) * age + n * .048).r;
		vec2 flow = vec2(n-.5, fine-.5) * (.13 + .1 * min(1.,age));
		vec2 uv = (p + flow)*.5+.5;
		vec2 tile = vec2(mod(floor(cue.x),2.),floor(cue.x*.5));
		vec4 cloud = texture(billow,(tile+clamp(uv,.003,.997))*.5);
		float fleck = (fine-.5)*.46 + (n-.5)*.48 + (cloud.g-.5)*.58;
		float d = clamp(cloud.r + fleck*.25,0.,1.);
		float rim = d*d;
		float depth = cloud.b + fleck*.54;
		// Face away from the sun with a cool, dense underside. Let the
		// initial glow light only the folds still near the hot interior.
		vec3 soot = tint.rgb*(.58 + .74*d + fleck*.29) + vec3(.31,.274,.228)*rim;
		float fire = cue.z * (.90 + .88 * (depth-.46) + fleck * .97);
		if(jet) fire *= 1.34 - UV.x*.72;
		vec3 flame = mix(vec3(.29,.084,.021),vec3(1.,.36,.082),smoothstep(.29,.73,fire));
		flame = mix(flame,vec3(1.,.81,.46),smoothstep(.7,.96,fire));
		flame = mix(flame,vec3(1.,.99,.87),smoothstep(.92,1.16,fire));
		ALBEDO = mix(soot,flame,smoothstep(.29,.64,fire));
		EMISSION = vec3(.38,.156,.05)*max(0.,fire-.34);
		float mask = 1.-smoothstep(.79,1.,max(abs(q.x),abs(q.y)));
		float opacity = cloud.a * mask * clamp(1.06 + fleck*.8, .32, 1.);
		if (jet) {
			float grit = texture(flecks, shift+UV*vec2(.88,.24)+vec2(-.29,.042)*age).r;
			opacity *= smoothstep(.11,.64,.46 + fleck + grit*.77 - UV.x*.56);
		}
		if (skirt) opacity *= .84 * (1.-smoothstep(.17,1.,dot(q,q)+fleck*.28));
		ALPHA = tint.a * opacity;
	}
}
