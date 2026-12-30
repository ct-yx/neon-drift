shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/ribbon.gdshaderinc"
#include "res://shaders/halo.gdshaderinc"
uniform vec3 palette;
uniform float clock;
uniform float dawn;
uniform float blackout;
uniform sampler2D surface_map : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 face_normal;
varying vec3 local;
void vertex(){
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	float span_start = UV2.x;
	vec2 deck_route = road_route(UV2);
#endif
	local = VERTEX;
	face_normal=abs(NORMAL);
	float u = clamp((span_start+25.-VERTEX.z)*.4,0.,480.);
	int i=int(round(u))*3;
	vec3 right=ribbon_sample(i+1).xyz, up=ribbon_sample(i+2).xyz;
	// Retract the paired interior rails into the skirt until the decks
	// separate. A late selection never puts a lamp through the chase camera.
	if(deck_route.y>.5 && deck_route.x*VERTEX.x<=0.) {
		float detach=max(ribbon_sample(i+2).w,length(joint_sample(i/3).xz));
		VERTEX.y-=5.6*(1.-smoothstep(.1,6.8,detach));
	}
	NORMAL=normalize(mat3(right,up,cross(right,up))*NORMAL);
	VERTEX = on_road(VERTEX,span_start,deck_route);
}
float stroke(float d,float w){
	return 1.-smoothstep(w,w+max(.006,fwidth(d)),abs(d));
}
void fragment(){
	float type = round(COLOR.a*3.);
	vec3 rgb = pow(COLOR.rgb,vec3(2.2));
	vec3 ice = vec3(.006,1.31,2.09);
	vec3 pink = vec3(2.05,.004,.33);
	vec3 col = rgb*1.88;
	float z = 25.-local.z;
	if(type<.5){
		col = rgb*(.34+.27*abs(NORMAL.y)) + vec3(.022,.005,.049)*abs(NORMAL.x);
	} else if(type>1.5 && type<2.5){
		// Continuous chase lights pass through smoked acrylic conduits.
		float h = local.y;
		float panel = abs(mod(z,12.5)-6.25);
		float line = abs(mod(h,.9)-.45);
		float flow = mod(z+clock*21.+floor(h/.9)*3.125,25.);
		float energy = exp(-flow*.32);
		float led = stroke(line,.023);
		vec3 ink = mix(ice,pink,step(.5,fract(floor(h/.9)*.5)));
		col = vec3(.004,.004,.031)+vec3(.055,.012,.099)*exp(-panel*1.1);
		col += ink*(.018+.24*led+.29*exp(-line*8.))*(.34+energy*3.);
		col += ice*.24*stroke(panel,.024);
		col += pink*.84*stroke(h-1.27,.043)+ice*.72*stroke(h-4.8,.037);
		if(h>6.5){
			float x = abs(local.x);
			col = vec3(.009,.003,.032)+vec3(.018,.016,.067)*exp(-panel*.4);
			col += ice*(.28*stroke(x-2.65,.055)+.75*stroke(x-3.1,.145));
			col += pink*(.62*stroke(x-5.34,.087)+.83*stroke(x-.35,.039));
			col += ice*.05*(1.+cos(x*8.))+.047*ink*exp(-panel*2.);
		}
	} else if(type>2.5){
		float depth = max(-local.y,0.);
		vec2 p = vec2(z,depth)/2.5;
		vec2 edge = abs(fract(p+.5)-.5)/max(fwidth(p),vec2(.0001));
		float wire = 1.-smoothstep(.0,1.1,min(edge.x,edge.y));
		col = vec3(.007,.006,.044)+mix(ice,pink,.33)*(.04+.62*wire)*exp(-depth*.059);
	}
	col = col*palette.x + (col*vec3(.48,.82,1.15)+col.r*vec3(.0,.10,.49))*palette.y
		+ (col*vec3(1.,.51,1.13)+col.g*vec3(.22,.0,.16))*palette.z;
	NORMAL=dot(NORMAL,VIEW)<0.?-NORMAL:NORMAL;
	vec2 face=face_normal.x>.51?local.zy:(face_normal.y>.51?local.xz:local.xy);
	vec3 stock=texture(surface_map,face*vec2(.28,.08)).rgb;
	float brushing=clamp(.82+stock.g*.28+stock.r*.12,0.,1.32);
	float cap=min(min(UV.x,1.-UV.x),min(UV.y,1.-UV.y));
	float bevel=1.-smoothstep(.0,min(.052,.009+fwidth(cap)),cap);
	float fresnel=pow(clamp(1.-dot(NORMAL,VIEW),0.,1.),3.);
	bool concrete=COLOR.r>COLOR.b;
	if(type<.5){
		vec3 paint=rgb*.55+vec3(.028,.025,.038);
		ALBEDO=concrete?vec3(.156,.14,.158)*(.5+stock.r+stock.b*.26):mix(paint*brushing,vec3(.362,.35,.431),bevel*.36);
		METALLIC=concrete?.06:(COLOR.r>.41?.84:.54);
		ROUGHNESS=concrete?.72:(.196+.18*stock.g);
		CLEARCOAT=concrete?.0:.49;
		CLEARCOAT_ROUGHNESS=.19;
		vec3 fill=mix(ice,pink,clamp(.5+sin(local.y*.69)*.47,.05,.96));
		EMISSION=col*.18+fill*(.025+.047*fresnel+.047*bevel)*brushing;
	} else {
		ALBEDO=vec3(.021,.017,.05);
		ROUGHNESS=.25;
		METALLIC=.14;
		float span=abs(local.x)>10.8&&local.y>1.7?1.-.973*smoothstep(41.,104.,length(VERTEX)):1.;
		EMISSION=(1.-dawn*.92)*col*span*(type==2.?.38:(type==1.?.84-.26*bevel:.78));
	}
	if(abs(local.x)>11. && local.y>3.6 && type<.5){
		vec3 r=reflect(-VIEW,NORMAL);
		float sky=smoothstep(.01,.75,r.y);
		float horizon=exp(-abs(r.y-.21)*9.);
		vec3 sheen=mix(vec3(.25,.065,.69),vec3(.06,.63,1.),.5+.5*r.x);
		EMISSION=EMISSION*.33+sheen*(.16*horizon+.08*sky+.065*fresnel)*brushing;
		float strip=exp(-abs(r.x+.43*r.y-.36)*11.);
		float bounce=exp(-abs(local.y-4.2)*.53);
		EMISSION+=(vec3(.27,.57,.96)*strip+vec3(.31,.023,.12)*bounce)*brushing*.56;
		METALLIC=.77;
		ROUGHNESS=.19+.16*stock.g;
	}
	if(halo_on>.5 && local.y>1.15){
		// Play the meters high on the outside structures. Keep the warning
		// lamps at the surface and the centre of the track untouched.
		float step_id=floor((local.z+25.)*.32);
		vec4 data=music_band(fract(step_id*.0625+.16*sign(local.x)));
		float level=smoothstep(1.28,9.1,local.y);
		float head=smoothstep(-.031,.015,data.r-level);
		float trail=1.-smoothstep(.004,.047,abs(data.a-level));
		float march=exp(-abs(fract(step_id/16.-halo_cue.x)-.5)*13.)*(1.-halo_cue.x);
		float dots=1.-smoothstep(.24,.45,abs(fract(local.y*1.37)-.5));
		float sidewall=smoothstep(6.5,10.6,abs(local.x));
		vec3 hue=mix(city_tint(),vec3(.075,.33,1.3),smoothstep(.37,1.,data.y));
		if(halo_city>1.5 && halo_city<2.5){
			EMISSION*=.72+.31*data.g+.36*march+.15*halo_hit.x;
			EMISSION+=hue*(.22*head+.42*trail)*dots*sidewall*level;
		}else{
			EMISSION*=.87+.19*data.g+.13*halo_hit.x;
			EMISSION+=hue*sidewall*(.18*march+.095*halo_cue.z);
		}
	}
	EMISSION*=1.-blackout*1.06;
	EMISSION*=1.-grid_loss.x*.89+grid_loss.z*.71;
	ALBEDO*=1.-grid_loss.x*.85;
}
