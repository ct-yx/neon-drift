// Local meshes run from +25 to -25. Every cross section shares the exact
// doubles-to-local conversion published by Track, including at a chunk seam.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
uniform sampler2D ribbon_texture : filter_nearest, repeat_disable;
uniform sampler2D joint_texture : filter_nearest, repeat_disable;
// UV2 carries the span and route code without allocating an instance uniform.
vec2 road_route(vec2 span) {
	if (span.y == 1.) {
		return vec2(0.,texelFetch(joint_texture,ivec2(481+int(round(span.x/50.)),0),0).x);
	}
	return vec2(sign(span.y),max(0.,abs(span.y)-1.));
}
vec4 ribbon_sample(int i) { return texelFetch(ribbon_texture,ivec2(i,0),0); }
vec4 joint_sample(int i) { return texelFetch(joint_texture,ivec2(i,0),0); }
#else
uniform vec4 ribbon[1443];
uniform vec4 joints[481];
instance uniform float span_start;
instance uniform vec2 deck_route;
vec4 ribbon_sample(int i) { return ribbon[i]; }
vec4 joint_sample(int i) { return joints[i]; }
#endif
uniform float half_road;
uniform float flare;
float deck_width(float width,vec2 route_arg) {
	return mix(width,half_road,route_arg.y);
}
vec3 on_road(vec3 p,float span_arg,vec2 route_arg) {
	float u = clamp((span_arg+25.-p.z)*.4,0.,480.);
	int i = min(479,int(floor(u)));
	float f = u-float(i);
	i *= 3;
	vec3 center = mix(ribbon_sample(i).xyz,ribbon_sample(i+3).xyz,f);
	vec3 right = mix(ribbon_sample(i+1).xyz,ribbon_sample(i+4).xyz,f);
	vec3 up = mix(ribbon_sample(i+2).xyz,ribbon_sample(i+5).xyz,f);
	float width=deck_width(mix(ribbon_sample(i+1).w,ribbon_sample(i+4).w,f),route_arg);
	float climb=mix(ribbon_sample(i+2).w,ribbon_sample(i+5).w,f)*route_arg.x;
	// Translate the whole rail extrusion, preserving its physical thickness.
	p.x+=clamp(p.x/(half_road-.6),-1.,1.)*(width-half_road);
	p.x+=route_arg.x*half_road*2.+climb*flare;
	if(route_arg.x!=0.){
		vec4 joint=mix(joint_sample(i/3),joint_sample(i/3+1),f);
		p.xy+=route_arg.x<0.?joint.xy:joint.zw;
	}
	return center + right*p.x + up*(p.y-climb);
}
