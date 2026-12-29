// The upper body follows a delayed bearing. Leave the feet planted
// and use the same chest space for the stock, wrists and neck socket.
vec4 personal_watch(sampler2D palette,int i,float fall,float vault,float throwing0,float reload0,float lift0){
	vec4 a=texelFetch(palette,ivec2(35,i),0);
	a.xyw=(a.xyw*255.-vec3(127.))/127.;
	a*=1.-smoothstep(.0,.48,max(max(fall,vault),max(throwing0,reload0)));
	a.xy*=1.-smoothstep(.08,.51,lift0);
	a.zw*=1.-.85*smoothstep(.22,.91,lift0);
	return a;
}
void watch_shoulders(inout float bend,inout float turn,inout float roll0,vec4 a,float prone0){
	bend+=abs(a.y)*mix(.036,.073,prone0)-a.z*mix(.199,.083,prone0);
	turn+=a.y*mix(.21,.093,prone0)+a.w*.083;
	roll0+=a.w*mix(.156,.097,prone0);
}
float watch_turn(vec4 a,float prone0){
	return a.x*mix(.86,.64,prone0)+.29*a.w;
}
float watch_pitch(vec4 a,float prone0){
	return abs(a.x)*mix(-.058,.061,prone0)-a.z*mix(.28,.225,prone0);
}
