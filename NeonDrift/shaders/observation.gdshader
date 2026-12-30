shader_type spatial;
render_mode cull_disabled, blend_mix, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/ribbon.gdshaderinc"
uniform float station;
uniform float offset;
uniform sampler2D binder:filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 local;
varying float distance_to_eye;
void vertex(){
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	float span_start = UV2.x;
	vec2 deck_route = road_route(UV2);
#endif
	local=vec2(VERTEX.x,span_start+25.-VERTEX.z+offset);
	distance_to_eye=span_start+25.-VERTEX.z-station;
	int i=int(round((span_start+25.-VERTEX.z)*.4));
	vec4 dy=(joint_sample(min(i+1,480))-joint_sample(max(i-1,0)))*.2;
	vec3 axis=ribbon_sample(i*3+2).xyz;
	NORMAL=normalize(axis+cross(axis,ribbon_sample(i*3+1).xyz)*(deck_route.x<0.?dy.y:dy.w));
	VERTEX=on_road(VERTEX,span_start,deck_route);
}
float bevel(float x,float w){
	float aa=min(fwidth(x)*.65,.15);
	return 1.-smoothstep(w-aa,w+aa+.0001,x);
}
void fragment(){
	float x=abs(local.x), z=local.y;
	float joint=abs(mod(z+6.25,12.5)-6.25);
	float crossbar=bevel(joint,.14);
	float border=bevel(abs(x-9.8),.31);
	float channel=bevel(abs(x-3.56),.127);
	float brass=bevel(abs(joint-.3),.05)*step(7.5,x);
	float spine=bevel(abs(x-6.8),.105);
	float join=bevel(abs(x-3.56),.28);
	float frame=clamp(max(max(max(border,crossbar),spine),join)+smoothstep(10.,11.,x),0.,1.);
	float tick=bevel(abs(mod(z+x*.76+7.,12.5)-6.25),.12)*(1.-smoothstep(1.96,2.24,x));
	vec3 noise=texture(binder,local*vec2(.27,.21)).rgb;
	float glint=pow(1.-abs(dot(VIEW,NORMAL)),4.);
	ALBEDO=mix(vec3(.014,.092,.136),vec3(.024,.035,.068),frame)*(.67+.62*noise.r);
	ROUGHNESS=mix(.14,.34,frame)+.06*noise.g;
	METALLIC=.72*frame;
	SPECULAR=.35;
	EMISSION=vec3(.012,.111,.172)*(.32+glint)+vec3(.012,.54,1.15)*(border+brass+.28*crossbar);
	EMISSION+=vec3(1.75,.63,.08)*(channel+tick+.16*exp(-abs(x-3.56)*2.2));
	ALPHA=mix(.147+.14*glint+.071*noise.r,1.,max(frame,max(tick,brass)));
}
