shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;
#include "res://shaders/halo.gdshaderinc"
uniform float clock;
uniform vec2 weather;
uniform float storm;
uniform float river;
uniform float causeway;
uniform float occult;
uniform float dawn;
uniform float plunge;
uniform float bolt;
uniform float reveal;
uniform float zoom = 1.;
uniform vec3 palette;
uniform float parallax;
varying vec3 ray;
void vertex(){
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	POSITION = vec4(VERTEX.xy,-0.999998,1.);
#else
	POSITION = vec4(VERTEX.xy,0.000001,1.);
#endif
	ray = mat3(INV_VIEW_MATRIX) * (INV_PROJECTION_MATRIX * vec4(VERTEX.xy,1.,1.)).xyz;
}
float hash(vec2 p){
	vec3 a = fract(p.xyx * vec3(.1031,.1030,.0973));
	a += dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
float noise(vec2 p){
	vec2 q = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(hash(q),hash(q+vec2(1,0)),f.x),mix(hash(q+vec2(0,1)),hash(q+vec2(1)),f.x),f.y);
}
float stars(vec2 p, float scale){
	vec2 c = p*scale;
	vec2 id = floor(c);
	float power = hash(id);
	vec2 dist = fract(c) - .15 - .7*vec2(hash(id+93.),hash(id+58.));
	float rad = length(dist);
	float size = .02+.04*hash(id-21.);
	return smoothstep(.77,1.,power) * (1.-smoothstep(0.,size,rad))*(.7+.3*sin(power*360.+clock*1.7));
}
float cirrus(vec2 uv) {
	mat2 turn=mat2(vec2(1.64,1.27),vec2(-1.27,1.64));
	float a=.5;
	float c=0.;
	for(int i=0;i<5;i++){
		c+=a*noise(uv);
		uv=turn*uv+vec2(13.2,2.8);
		a*=.53;
	}
	return c;
}
// Outward from the sun: a dark gap, emissive spectrum and peaks, then a
// refracted wave that only crosses the sky when the drums come back.
vec3 corona(vec3 sky, vec2 sun, float d, float az, float h, float mist){
	float low=halo_hit.y;
	float kick=halo_hit.x;
	float hush=halo_cue.y;
	float crash=halo_cue.z;
	float px=max(fwidth(d),.003);
	float a=abs(fract(az/TAU+.75)-.5)*2.;
	float index=a*94.;
	float key=(floor(index)+.5)/94.;
	float freq=fract(key*1.61+.04);
	vec4 band=music_band(freq);
	float beat=halo_cue.x;
	float top=smoothstep(-.17,.095,sun.y);
	float density=exp(-max(0.,d-1.)*1.4);
	float dark=1.-.73*hush;
	float lift=smoothstep(.04,.76,band.g);
	float outer=1.094+.025*low;
	float amount=.034+.475*band.x*band.x+.062*band.z+.041*low;
	amount*=dark*(1.+.24*kick+.89*crash);
	float peak=outer+dark*(.093+.52*band.a*band.a+.022*low)*(1.+.55*crash);
	float cap=outer+amount;
	float width=clamp(30.*px/max(d,1.),.039,.33);
	float side=abs(fract(index)-.5);
	float bars=1.-smoothstep(.265-width*.54,.265+width*.54,side);
	float window=smoothstep(outer-px,outer+px,d)*(1.-smoothstep(cap-px,cap+px,d));
	float led=1.-smoothstep(.005,.01+px,abs(d-peak));
	float gap=smoothstep(.99,1.03,d)*(1.-smoothstep(1.16,2.18,d));
	float angle=sin(az*3.+.21);
	vec3 flame=mix(vec3(2.22,.037,.19),vec3(2.42,.89,.163),top*.97);
	vec3 rim=mix(vec3(1.73,.057,.81),vec3(.21,1.15,2.52),smoothstep(-.36,.87,angle));
	vec3 bars_tint=mix(flame,rim,smoothstep(.045,.49,d-outer)*.78);
	sky*=1.-hush*(.42+.33*smoothstep(.82,1.15,d));
	sky=mix(sky,sky*vec3(.32,.53,1.08)+vec3(.008,.006,.076),hush*.78);
	sky*=1.-gap*.61;
	// Long silk folds in the upper sky follow the sustained instrumental bed.
	float x=abs(sun.x);
	float spread=smoothstep(.12,.56,x)*smoothstep(.047,.29,h);
	float energy=music_band(clamp(.05+x*.66,0.,1.)).g;
	float s=halo_row*halo_duration;
	float crest=.109+.148*x+.044*sin(x*7.1+s*.66+sign(sun.x)*.61)
		+.061*energy+.023*sin(14.3*x-s*.52);
	float v=sun.y-crest;
	float thread=pow(.5+.5*cos(v*181.+sin(x*5.3)*3.2),6.);
	float curtain=noise(vec2(sun.x*124.-s*.78,v*1.45))*.6+noise(vec2(sun.x*34.-s*.62,v*2.))*.4;
	vec3 aurora=mix(vec3(.02,.3,.98),vec3(.85,.029,.73),smoothstep(-1.,1.,sin(x*4.3+s*.32)));
	sky+=aurora*spread*dark*(.27+.66*energy+crash)*
		(exp(-abs(v)*15.)*(.055+curtain*curtain*.58+thread*.095)+.47*exp(-abs(v)*113.));
	// A smooth, fainter outer lobe unifies the individual frequency bins.
	float arc=d-(1.29+dark*(lift*.48+low*.084+crash*.26));
	sky+=rim*dark*(.075+.16*lift)*(exp(-abs(arc)*6.)+.39*exp(-abs(arc)*66.))*smoothstep(1.12,1.31,d);
	sky+=flame*(.25+.42*kick+crash)*exp(-abs(d-1.031)*88.);
	sky+=bars_tint*(window*bars*(.89+.23*band.y+crash)+.093*exp(-abs(d-cap)*22.)*bars*dark);
	sky+=rim*led*bars*dark*(.52+.38*halo_hit.w);
	float wave=d-(1.04+.94*beat);
	sky+=mix(flame,rim,.47)*(1.-beat)*(.19*exp(-abs(wave)*55.)+.10*exp(-abs(wave)*8.))*dark;
	float swell=d-1.-8.5*(1.-pow(1.-halo_cue.w,1.65));
	sky+=mix(vec3(2.1,.24,.047),vec3(.27,1.09,2.1),smoothstep(-.022,.039,swell))
		*crash*(1.62*exp(-abs(swell)*24.)+.66*exp(-abs(swell)*3.)+.68*exp(-abs(swell+.18)*59.));
	sky+=vec3(.43,.1,.041)*crash*density*(.53+mist);
	return sky;
}
vec3 moonlight(vec2 delta,float r){
	float time=halo_row*halo_duration;
	vec3 cyan=vec3(.064,.91,1.94);
	vec3 indigo=vec3(.37,.092,1.55);
	float x=abs(delta.x);
	float stream=delta.y-.096-.17*x-.048*sin(6.8*x-.35*time)-.091*music_band(.87*x).y;
	float trail=exp(-abs(stream)*37.)+.085*exp(-abs(stream)*6.);
	return mix(indigo,cyan,halo_hit.y)*trail*smoothstep(.21,.5,x)*(.36+halo_cue.z)
		+cyan*halo_cue.z*exp(-abs(r-1.-halo_cue.w*6.)*17.);
}
vec3 violet(float d,float az,vec2 sun){
	// A stepped six-sided interference pattern, with the dark centre left clear.
	float sector=mod(az+PI/6.,PI/3.)-PI/6.;
	float hex=d*cos(sector);
	float side=abs(sector)*1.91;
	float u=floor(side*21.)/21.;
	vec4 notes=music_band(.06+.91*u);
	float tip=1.12+.48*notes.r+.092*halo_hit.x;
	float body=step(1.10,hex)*(1.-smoothstep(tip,tip+.019,hex));
	float stack=1.-smoothstep(.18,.44,abs(fract(hex*19.)-.5));
	vec3 ink=mix(vec3(.34,.013,1.53),vec3(1.72,.021,.86),smoothstep(-.2,.21,sun.x));
	float wake=exp(-abs(hex-1.11-halo_cue.x*.93)*36.)*(1.-halo_cue.x);
	return ink*(.57*body*stack+.27*exp(-abs(hex-1.053)*61.)+wake*.5)
		+vec3(.67,.46,1.98)*exp(-abs(hex-tip)*72.)*(.71+.54*notes.z)
		+ink*exp(-abs(hex-1.12-halo_cue.w*4.)*10.)*halo_cue.z;
}
vec3 rainy_sky(vec2 p,float h,float mist){
	// Cold, low shafts of light behind the towers. No full-screen lightning on the beat.
	float x=abs(p.x);
	float b=floor(x*49.)/49.;
	vec4 band=music_band(fract(.052+b*.79));
	float ceiling=.055+.30*band.x+.108*band.g;
	float bars=(1.-smoothstep(ceiling-.032,ceiling+.05,h))*smoothstep(.042,.19,h);
	float intensity=pow(max(0.,sin(fract(x*49.)*PI)),4.);
	vec3 tint=mix(vec3(.015,.39,.95),vec3(.71,.024,.35),smoothstep(-.63,.7,p.x));
	return tint*bars*intensity*(.12+.33*band.y+.085*halo_hit.y+.17*halo_cue.z)*(.78+.45*mist);
}
#include "res://shaders/night_sky.gdshaderinc"
void fragment(){
	vec2 p = ray.xy / max(.1,-ray.z);
	p.x -= parallax;
	float h = max(0.,p.y);
	vec2 sun = p / zoom - vec2(0.,.147);
	if(halo_on>.5 && halo_city<2.5) sun=(sun+vec2(0.,.014))*1.148;
	// Leave headroom for the tall prism in the driving camera.
	if(halo_on>.5 && halo_route==5) sun=(sun+vec2(0.,.085))/.61;
	sun.y-=.092*reveal;
	// Align the old skyline with the same disc before the clouds fade in.
	if(abs(night_sky.x-2.)<.1 && night_sky.y<70. && night_sky.y>-3950.){
		vec3 r=normalize(ray);
		vec2 target=wind_disk(atan(r.x,-r.z),r.y,0.)*(.152/.161);
		sun=mix(sun,target,smoothstep(-3950.,-1160.,night_sky.y));
	}
	float sun_radius=.152+.185*reveal;
	float d=length(sun)/sun_radius;
	vec3 col = vec3(.004,.002,.033);
	col += vec3(.066,.003,.16)*exp(-h*7.);
	col += vec3(.65,.016,.127)*exp(-h*18.);
	col += vec3(.95,.12,.05)*exp(-h*60.);
	vec2 q = p * vec2(4.,8.) + vec2(0.,p.x*1.9);
	float dust = noise(q)*.52 + noise(q*2.5)*.26 + noise(q*6.5)*.14 + noise(q*16.)*.08;
	col += mix(vec3(.005,.063,.21),vec3(.073,.004,.18),dust)*smoothstep(.28,.79,dust)*.68;
	float st = stars(p,33.) + stars(p+51.,71.)*.48;
	col += mix(vec3(.45,.89,1.),vec3(1.,.54,.8),dust)*st*3.5*smoothstep(.025,.15,h);
	col += vec3(.25,.008,.028)*exp(-d*d*.55);
	col += vec3(.39,.045,.029)*exp(-abs(d-1.)*5.);
	col += vec3(.35,.061,.016)*exp(-abs(d-1.)*50.);
	// Stratified vapour and a hard solar edge with progressively wider cuts.
	float vapour = noise(vec2(p.x*7.,p.y*172.))*noise(vec2(p.x*11.,p.y*60.));
	col += vec3(.44,.045,.106)*smoothstep(.25,.76,vapour)*exp(-abs(h-.055)*21.);
	// Scattered light between two sheared layers of cloud.
	vec2 layer=vec2(p.x*2.35,h*9.7-.41*p.x);
	layer.y+=.17*noise(layer*1.8)+.06*sin(p.x*8.+1.6);
	float clouds_a=cirrus(layer+vec2(clock*.0041,9.5));
	float clouds_b=cirrus(layer*vec2(1.4,3.8)+vec2(clock*.0105,-4.73)+clouds_a*.52);
	float mist=smoothstep(.39,.73,.79*clouds_a+.38*clouds_b);
	float rim=smoothstep(.47,.72,clouds_b)*mist;
	float sunlit=exp(-abs(h-.15)*5.5-.84*abs(p.x));
	float heightfade=smoothstep(.003,.13,h);
	col*=1.-.49*mist*heightfade;
	col+=heightfade*(vec3(.052,.017,.128)*mist+vec3(.32,.037,.109)*sunlit*mist
		+vec3(.45,.09,.046)*sunlit*rim);
	float az=atan(sun.y,sun.x);
	float shafts=noise(vec2(az*8.,.19))*noise(vec2(az*23.,clock*.012));
	col+=vec3(.42,.094,.033)*(.34+.88*shafts)*exp(-max(d-1.,0.)*1.49);
	col+=vec3(.32,.088,.043)*exp(-abs(sun.y-.003)*122.-abs(sun.x)*2.9);
	float y = .5 + sun.y/.304;
	float band = (y+.032*y*y)*14.;
	float gap = max(0.,.61-y*.91);
	float stripe = smoothstep(gap-.033,gap+.033,fract(band))*(1.-smoothstep(.955,1.,fract(band)));
	stripe = mix(stripe,1.,smoothstep(.56,.63,y));
	vec3 disc = mix(vec3(1.37,.0003,.166),vec3(1.85,.151,.006),smoothstep(.10,.61,y));
	disc = mix(disc,vec3(2.15,.96,.052),smoothstep(.41,.98,y));
	vec3 night = col.brg*vec3(.042,.085,.23) + col.rrr*vec3(.003,.038,.33);
	vec3 void_sky = col.rbg*vec3(.46,.071,.44)+col.brr*vec3(.22,.005,.75);
	col = col*palette.x + night*palette.y + void_sky*palette.z;
	vec3 moon = mix(vec3(.035,.006,.24),vec3(.013,.34,.83),smoothstep(.08,.96,y));
	float crescent=smoothstep(.34,1.,d)*smoothstep(-.52,.68,dot(sun,vec2(-5.,4.)));
	moon*=.94-.63*mist+.15*vapour;
	moon+=vec3(.15,.63,1.2)*(crescent+.43*exp(-abs(1.-d)*51.));
	col+=palette.y*vec3(.026,.24,.57)*exp(-abs(1.-d)*10.);
	vec3 ultraviolet = mix(vec3(.36,.003,.95),vec3(2.4,.27,1.4),smoothstep(.17,.98,y));
	disc = disc*palette.x + moon*palette.y + ultraviolet*palette.z;
	disc *= 1.19-.085*mist;
	col *= 1.-.68*(1.-stripe)*(1.-smoothstep(.97,1.,d));
	col = mix(col,disc,(1.-smoothstep(.997,1.003,d))*stripe);
	if(halo_on>.5 && causeway<1. && storm<1.){
		if(halo_route%2==1) col=solar_music(col,sun,sun_radius,vec3(1.82,.49,.13));
		else if(halo_city<.5) col=corona(col,sun,d,az,h,mist);
		else if(halo_city<1.5) col=solar_music(col,sun,sun_radius,vec3(.14,.82,1.88))+moonlight(sun,d);
		else if(halo_city<2.5) col+=violet(d,az,sun);
		else col=solar_music(col,sun,sun_radius,vec3(.18,.83,1.3));
	}
	vec3 clouds=mix(vec3(.003,.005,.032),vec3(.019,.089,.175),mist)+vec3(.13,.012,.19)*exp(-h*9.);
	clouds += bolt*vec3(.63,.9,1.15)*(.18+rim+.45*clouds_a);
	col=mix(col,clouds,storm);
	if(halo_on>.5 && halo_route==6) col+=rainy_sky(p,h,mist);
	if(river>.001){
		// A break in the storm. The sun stays on the skyline while the
		// heading and bank move the camera through the stacked roads.
		vec2 orb=(p-vec2(.32,.178))/.242;
		float rad=length(orb);
		float t=clamp(.5+.5*orb.y,0.,1.);
		float slot=(t+.11*t*t)*11.;
		float cutout=smoothstep(.64-t,.69-t,fract(slot))*(1.-smoothstep(.96,1.,fract(slot)));
		cutout=mix(cutout,1.,smoothstep(.57,.69,t));
		vec3 plum=vec3(.14,.003,.48)*exp(-5.*h)+vec3(.76,.009,.25)*exp(-13.*h);
		plum+=vec3(.007,.006,.07)+vec3(.11,.015,.17)*mist;
		plum+=vec3(.21,.033,.18)*sunlit*rim+vec3(.11,.025,.28)*st;
		plum+=vec3(.54,.018,.146)*exp(-abs(rad-1.)*3.3)+vec3(1.,.07,.12)*exp(-abs(rad-1.)*41.);
		vec3 flare=mix(vec3(1.44,.003,.54),vec3(2.1,.106,.12),smoothstep(.08,.74,t));
		flare=mix(flare,vec3(2.24,.91,.24),smoothstep(.58,1.,t));
		plum=mix(plum,flare*(1.-.22*mist),cutout*(1.-smoothstep(.995,1.005,rad)));
		if(halo_on>.5 && halo_route==7) plum=solar_music(plum,orb,1.,vec3(1.83,.44,.08));
		else if(halo_on>.5){
			plum=solar_music(plum,orb,1.,vec3(.34,.94,1.78));
			plum+=rainy_sky(p,h,mist)*smoothstep(1.8,2.32,rad);
		}
		col=mix(col,plum+.54*bolt*vec3(.55,.76,1.),river*.92);
	}
	if(causeway>.001){
		float radius=.313+.21*plunge;
		vec2 a=(p-vec2(0.,.193+.067*plunge))/radius;
		float r=length(a);
		float cut=length(a-vec2(2.55*(1.-occult)+2.8*(1.-smoothstep(.0,.27,occult)),.04*(1.-occult)));
		float angle=atan(a.y,a.x);
		float rimlight=noise(vec2(angle*53.,clock*.42))*.65+noise(vec2(angle*16.,-clock*.22))*.72;
		float spine=noise(vec2(angle*102.,clock*.21))*.22;
		float haze=exp(-abs(h)*10.);
		vec3 ember=mix(vec3(.043,.003,.097),vec3(.002,.0006,.018),occult);
		vec3 last=ember+vec3(.99,.039,.022)*haze*(1.-.56*occult);
		last+=vec3(1.06,.094,.022)*(.074+mist*.32)*exp(-abs(h-.13)*4.);
		last+=vec3(.26,.008,.044)*rim*(1.-smoothstep(.22,.65,h));
		last+=st*.82*vec3(.97,.66,.48)*smoothstep(.19,.31,h);
		float e=abs(r-1.);
		vec3 edge=vec3(1.,.14,.026)+vec3(.15,.16,.022)*rimlight;
		last+=edge*((.31+rimlight*.33+spine)*exp(-e*4.2)+.5*exp(-e*19.));
		float f=clamp(.5+.5*a.y,0.,1.);
		float stripe2=fract(f*18.);
		float spacing=max(0.,.39-.86*f);
		vec3 gold=mix(vec3(1.95,.017,.068),vec3(3.8,1.25,.14),f);
		last=mix(last,gold,(1.-smoothstep(.996,1.003,r))*mix(smoothstep(spacing-.03,spacing+.03,stripe2),1.,smoothstep(.36,.49,f)));
		// Fade the occulting disc out completely before the side tracking view.
		float lunar=(1.-smoothstep(.940,.947,cut))*smoothstep(0.,.12,occult);
		last=mix(last,vec3(.0021,.0005,.006)+vec3(.047,.002,.012)*pow(min(1.,cut),8.),lunar);
		last+=occult*edge*(1.3*exp(-abs(cut-.946)*210.)+.41*exp(-abs(cut-.95)*33.))*exp(-e*2.);
		last+=edge*occult*pow(rimlight+spine,3.)*.57*exp(-e*7.)*smoothstep(.93,1.04,r);
		if(halo_on>.5 && halo_city>3.5 && dawn<1.) last=solar_music(last,a,1.,edge);
		last+=vec3(.97,.12,.04)*exp(-abs(a.y+.38)*51.-abs(a.x)*.53)*.42;
		last+=vec3(.7,.02,.046)*pow(haze,4.)*(.56+clouds_b);
		last=mix(last,vec3(1.36,.34,.113),plunge*.33);
		// Morning: sunlit undersides on shear layers, clear blue zenith.
		vec2 b=p-vec2(-.295,.118);
		float rad=length(b);
		float dayheight=smoothstep(.0,.30,h);
		vec3 blue=mix(vec3(1.39,.59,.38),vec3(.032,.364,1.12),dayheight);
		blue=mix(blue,vec3(.81,.33,.46),.43*exp(-abs(h-.17)*9.));
		float wisps=cirrus(vec2(p.x*3.+clock*.009,h*31.+.51*p.x)+clouds_a*.53);
		float banks=smoothstep(.44,.79,wisps*.51+clouds_a*.50+.11*mist);
		blue=mix(blue,mix(vec3(1.84,.83,.48),vec3(.71,.64,.97),smoothstep(.0,.26,h)),banks*.86);
		blue+=vec3(.84,.38,.16)*smoothstep(.55,.73,clouds_b)*banks;
		float limb=abs(rad-.076);
		blue+=vec3(1.37,.53,.128)*exp(-rad*6.7)+vec3(.77,.38,.14)*exp(-abs(b.y)*99.-abs(b.x)*4.);
		blue+=vec3(.69,.43,.094)*exp(-limb*29.);
		vec3 disc=mix(vec3(2.82,1.02,.13),vec3(3.78,2.89,1.65),smoothstep(-.077,.064,b.y));
		blue=mix(blue,disc+vec3(.5,.36,.12)*exp(-rad*16.),1.-smoothstep(.073,.079,rad));
		blue=mix(blue,vec3(1.94,.77,.31),.42*banks*exp(-abs(h-.081)*35.));
		blue+=vec3(.56,.22,.08)*exp(-h*33.);
		if(dawn>0.) blue=solar_music(blue,b,.076,vec3(1.45,.46,.14));
		col=mix(col,mix(last,blue,dawn),causeway);
	}
	if(weather.x>.001){
		vec2 uv=p-vec2(-.174,.145);
		float d=length(uv);
		vec3 air=mix(vec3(1.2,.219,.148),vec3(.027,.116,.48),smoothstep(.01,.48,h));
		air+=vec3(1.69,.49,.085)*exp(-d*6.4);
		air+=vec3(.74,.39,.51)*smoothstep(.43,.8,cirrus(vec2(p.x*2.+clock*.03,p.y*19.)))*exp(-h*2.4);
		float band=smoothstep(.002,.0035,mod(uv.y+.016,.024));
		vec3 star=mix(vec3(2.17,.41,.078),vec3(3.21,1.79,.58),smoothstep(-.15,.12,uv.y));
		air=mix(air,star,(1.-smoothstep(.155,.159,d))*mix(band,1.,smoothstep(-.114,.006,uv.y)));
		air=solar_music(air,uv,.159,vec3(1.63,.46,.18));
		col=mix(col,air,weather.x);
	}
	if(weather.y>.001){
		vec3 ahead=mat3(VIEW_MATRIX)*ray;
		vec2 uv=ahead.xy/max(.1,-ahead.z)-vec2(0.,.2);
		float r=length(uv);
		float a=atan(uv.y,uv.x);
		float tendril=cirrus(vec2(3.*a+clock*.13,10.*r-clock*.49));
		float corona=abs(r-.271);
		vec3 fire=vec3(2.44,.13,.039)*(exp(-corona*94.)+tendril*exp(-corona*10.)+.24*exp(-corona*3.8));
		vec3 dark=(min(col,vec3(.073))*.18+vec3(.081,.003,.028))*smoothstep(.26,.28,r)+fire*smoothstep(.258,.272,r);
		dark=solar_music(dark,uv,.271,vec3(1.95,.27,.042));
		col=mix(col,dark,weather.y);
	}
	if(night_sky.z>.001) col=night_panorama(col,normalize(ray));
	ALBEDO=col*mix(vec3(1.),vec3(.015,.042,.109),grid_loss.x)*(1.+.63*grid_loss.z);
}
