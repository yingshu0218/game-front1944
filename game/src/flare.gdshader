shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D flecks: repeat_enable, filter_linear_mipmap;
varying vec3 cue;

void vertex() {
	// Face the viewer while keeping this brief sprite anchored in world space.
	vec3 world = MODEL_MATRIX[3].xyz;
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz));
	vec3 p = world + INV_VIEW_MATRIX[0].xyz*VERTEX.x*size.x + INV_VIEW_MATRIX[1].xyz*VERTEX.y*size.y;
	POSITION = PROJECTION_MATRIX*VIEW_MATRIX*vec4(p,1.);
	cue = vec3(fract(world.x*.19),fract(world.z*.11),COLOR.r);
}
void fragment() {
	vec2 p = (UV-.5)*2.;
	float q = texture(flecks, UV*.271+cue.xy).r;
	float n = texture(flecks, UV*.851+cue.yx).r;
	float d = length(p)*(1.77-.78*q-.66*n);
	float a = atan(p.y,p.x+.0001);
	d += .066*length(p)*sin(7.*a+q*7.);
	float burn = 1.-smoothstep(.064,.652,d);
	float fog = 1.-smoothstep(.29,.99,d);
	ALBEDO = mix(vec3(.81,.256,.049),vec3(1.,.693,.125),fog);
	ALBEDO = mix(ALBEDO,vec3(1.,.976,.731),burn);
	EMISSION=vec3(.69,.421,.123)*burn;
	ALPHA = clamp(burn+.51*fog,0.,1.)*cue.z;
}
