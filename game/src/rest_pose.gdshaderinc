// Shared by both detail levels. Local +x points towards the sights.
// Spread the feet before placing the fore-end. The plant survives a duck.
vec3 cover_foot(float side, float style) {
	return vec3(.014+(.21+.103*style)*side, .108, (.263-.064*style)*side);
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
