shader_type canvas_item;
uniform bool fog_active=true;
render_mode unshaded;
uniform sampler2D reconnaissance : filter_linear, repeat_disable;
uniform sampler2D selected_view : filter_linear, repeat_disable;
uniform bool inspect = false;
uniform vec2 corner;
uniform vec2 rise;
uniform vec2 across;
uniform vec2 down_map;
uniform vec3 tint = vec3(.38, .82, .96);

void fragment(){
	vec2 world = corner + across * UV.x + down_map * UV.y;
	if(dot(rise,rise)>.0001){
		vec2 floor_pos=world;
		for(int j=0;j<3;j++){
			float u=clamp((world.x+28.)/18.,0.,1.);
			float lane=(world.y<-17.?-34.:(world.y>17.?34.:0.))+(world.y<-17.?1.:-1.)*(u*4.-2.);
			float cliff=smoothstep(-20.8,-12.18,world.x+.77*sin(.36*world.y)+.38*sin(.9*world.y));
			float h=mix(mix(u,smoothstep(.0,1.,u),.38),cliff,smoothstep(3.38,5.,abs(world.y-lane)));
			world=floor_pos+rise*h*4.5;
		}
	}
	vec2 size = vec2(textureSize(reconnaissance,0));
	vec2 p = (world + size - vec2(144.,108.)) / size;
	vec2 d = vec2(1.)/size;
	float inside = step(0.,min(min(p.x,p.y),min(1.-p.x,1.-p.y)));
	float centre = texture(reconnaissance,p).r;
	float soft = (texture(reconnaissance,p+d).r + texture(reconnaissance,p-d).r
		+ texture(reconnaissance,p+vec2(d.x,-d.y)).r + texture(reconnaissance,p+vec2(-d.x,d.y)).r) * .25;
	float value = inside * mix(centre,soft,.38);
	float live = smoothstep(.47,.96,value);
	float visited = smoothstep(.03,.41,value);
	float opacity = fog_active ? mix(.77,.43,visited)*(1.-live) : 0.;
	vec3 fog = mix(vec3(.037,.08,.115),vec3(.09,.145,.176),visited);
	if(inspect){
		float mid = texture(selected_view,p).r;
		vec2 half_step = d*.55;
		float edge = texture(selected_view,p+half_step).r + texture(selected_view,p-half_step).r
			+ texture(selected_view,p+vec2(half_step.x,-half_step.y)).r + texture(selected_view,p+vec2(-half_step.x,half_step.y)).r;
		float area = (mid*.28 + edge*.18)*inside;
		float px = clamp(fwidth(area)*1.32,.014,.47);
		float rim = 1.-smoothstep(px*.22,px,abs(area-.5));
		float glow = max(rim*.72,area*.077);
		float a = opacity + glow*(1.-opacity);
		fog = (fog*opacity*(1.-glow)+tint*glow)/max(a,.0001);
		opacity = a;
	}
	COLOR=vec4(fog,opacity);
}
