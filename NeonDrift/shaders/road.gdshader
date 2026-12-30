shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/ribbon.gdshaderinc"
#include "res://shaders/halo.gdshaderinc"
uniform sampler2D aggregate : filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D binder : filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D runoff : filter_linear_mipmap_anisotropic,repeat_enable;
uniform float station;
uniform float story_s;
uniform vec4 finale;
uniform vec4 night_trace;
uniform vec4 relay_wake;
uniform sampler2D last_lap : filter_linear, repeat_disable;
uniform vec3 signature;
uniform vec4 court;
uniform float supply;
varying float surface_half;
uniform vec4 rain_pool;
uniform vec4 burst_pad;
uniform vec4 tide;
uniform vec4 current_path;
uniform vec4 delivery;
uniform vec4 switching;
uniform vec4 outlook;
uniform vec4 flux_wall;
uniform vec4 eclipse_ship;
uniform vec4 ferry;
uniform vec4 laser;
#include "res://shaders/landing.gdshaderinc"
uniform float flow;
uniform float blackout;
uniform float rhythm;
varying float bend;
uniform float preview;
uniform float breach;
uniform vec3 palette;
uniform float tunnel;
uniform float travel;
uniform vec2 pilot;
uniform float power;
uniform vec3 gate;
uniform vec4 ramp_guide;
uniform float wet;
uniform float bolt;
uniform float shadow_pass;
uniform float shadow_station;
uniform float occult;
uniform float dawn;
uniform float route_glow;
uniform vec4 contact_lights;
uniform vec3 sun_axis;
uniform float pulse;
uniform bool full = true;
uniform int mirror_count;
uniform vec4 mirror[12];
uniform vec3 team_colors[5];
uniform sampler2D posters : source_color,filter_linear_mipmap,repeat_disable;
varying vec3 lateral;
varying vec3 up;
varying vec2 road;

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
varying flat vec2 deck_route;
#endif
void vertex() {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	float span_start = UV2.x;
	deck_route = road_route(UV2);
#endif
	if(deck_route.y>1.5) {
		surface_half=half_road;
		road=vec2(UV.x+deck_route.x*2.*half_road,span_start+UV.y-story_s);
		bend=0.;
		lateral=TANGENT;
		up=NORMAL;
	} else {
	int i=int(round((span_start+25.-VERTEX.z)*.4))*3;
	surface_half=deck_width(ribbon_sample(i+1).w,deck_route);
	road=vec2(VERTEX.x*surface_half/half_road+deck_route.x*2.*half_road,span_start+25.-VERTEX.z-station);
	bend = ribbon_sample(i).w;
	lateral = ribbon_sample(i+1).xyz;
	up = ribbon_sample(i+2).xyz;
	if(deck_route.x!=0.) {
		float slope=(ribbon_sample(min(i+5,1442)).w-ribbon_sample(max(i-1,2)).w)*.2;
		vec4 deriv=(joint_sample(min(i/3+1,480))-joint_sample(max(i/3-1,0)))*.2;
		slope-=deck_route.x*(deck_route.x<0.?deriv.y:deriv.w);
		up=normalize(up+cross(up,lateral)*slope*deck_route.x);
	}
	NORMAL = up;
	VERTEX = on_road(VERTEX,span_start,deck_route);
	}
}
float hash(vec2 p) {
	vec3 v = fract(p.xyx*vec3(.1031,.1030,.0973));
	v += dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
// Keep procedural grain stationary across the 250 m texture origin wrap.
float stroke(float dist,float width,float aa) {
	return 1.-smoothstep(width-aa,width+aa,abs(dist));
}
vec3 stage(vec3 c) {
	return c*palette.x+(c*vec3(.46,.93,1.21)+c.r*vec3(0.,.034,.36))*palette.y+
			(c*vec3(1.,.52,1.11)+c.g*vec3(.23,.0,.21))*palette.z;
}
void fragment() {
	float x=road.x, z=travel+road.y;
	float s=story_s+road.y;
	float open_air=smoothstep(court.x,court.x+260.,s)*(1.-smoothstep(court.w-240.,court.w,s));
	float square=open_air*(1.-deck_route.y);
	float gap=min(abs(s-14400.),abs(s-18000.));
	if(gap<17. || (breach!=0. && breach>-15. && abs(x)<5.8 && abs(road.y-breach)<14.)) discard;
	vec2 p=vec2(x,z);
	float depth=max(road.y,0.);
	float fade=exp(-depth*.027);
	float aa=max(.002,fwidth(x)*.64), az=max(.004,fwidth(z)*.49);
	float route_x=x-deck_route.x*half_road*2.;
	float edge=surface_half-abs(route_x);
	float block=road.y-rain_pool.x;
	bool canyon=s>30000. && s<39600.;
	bool water=canyon && block>=0. && block<rain_pool.y && abs(x-rain_pool.z)<rain_pool.w;
	float lane=abs(mod(x,4.2)-2.1);
	vec3 blue=vec3(.009,1.16,2.2);
	vec3 pink=vec3(2.02,.008,.36);
	vec3 tint=vec3(1.75,.35,.072)*palette.x+vec3(.029,.74,1.45)*palette.y+vec3(1.21,.014,.69)*palette.z;
	vec3 eye=normalize(mat3(INV_VIEW_MATRIX)*VIEW);
	vec3 side=normalize(lateral);
	vec3 vertical=normalize(up);
	vec3 forward=normalize(cross(vertical,side));
	// Moulded expansion seams, aggregate, shallow drainage tracks and water film.
	// Calibrated wet composite. The 4.2 m transverse swatch contains 2-8 mm stone.
	vec2 road_uv=p*vec2(1./4.2,60./250.);
	vec3 bitumen=texture(binder,road_uv).rgb;
	vec3 strata=texture(runoff,p*vec2(.082,.076)).rgb;
	vec3 dust=texture(runoff,p*vec2(.027,.032)+vec2(.47,.22)).rgb;
	float salt=clamp((strata.g-.5)*.59+(dust.r-.50)*.28+(strata.b-.5)*.31,-.23,.27);
	float flecks=1.+salt*fade*.83;
	vec2 grains=texture(aggregate,road_uv).rg*2.-1.;
	vec3 finish=texture(binder,p*vec2(.57,.036)).rgb;
	float seam=mod(z,12.5)-6.25;
	float joint=stroke(seam,.030,az);
	float kerf=stroke(lane-.157,.012,aa);
	float rut=(1.-smoothstep(.068,.305,abs(lane-.98)+.076*(finish.g-.49)))*(1.-square);
	float id=hash(vec2(floor((x+2.1)/4.2),mod(floor((z+6.25)/12.5),20.)));
	vec2 panel=vec2(mod(x+2.1,4.2)-2.1,mod(z+6.25,12.5)-6.25);
	panel-=vec2(id-.5,.5-id)*vec2(1.8,6.2);
	float patch_d=max(abs(panel.x)-.425-id*.333,abs(panel.y)-.62-id*1.41)+.061*(bitumen.b-.5);
	float patch=(1.-smoothstep(-.018,.018,patch_d))*step(.58,id);
	float border=stroke(patch_d,.014,aa)*step(.58,id);
	float basin=strata.r*.73+dust.g*.23+strata.b*.04;
	float puddle=smoothstep(.57-wet*.04,.72-wet*.04,basin+.016*rut-.021*patch+.043*(bitumen.b-.5));
	float film=clamp(.18+wet*.245+rut*.075+.52*puddle,0.,1.);
	float grain=bitumen.r,grain2=bitumen.g;
	float grit=clamp(.42+grain*.47-.154*bitumen.b,.12,.94);

	vec2 bump=grains*mix(.198,.045,film)*fade;
	bump+=vec2(strata.g-.55,dust.r-.45)*vec2(.023,.029)*fade*(1.-.88*puddle);
	bump.x+=(finish.g-.5)*.023+(grain2-.5)*.043;
	bump.y+=(bitumen.b-.5)*.018;
	bump.y+=.042*joint*sign(seam)*fade;
	bump.x+=.036*sign(x)*(kerf+border)*fade;
	float crest=0.;
	if(wet>.001 && full && depth<32.){
		vec2 at=p*vec2(2.,2.);
		vec2 center=floor(at);float seed=hash(vec2(center.x,mod(center.y,500.)));
		float life=fract(seed*139.+pulse*1.69);
		vec2 v=fract(at)-.5;
		float wave=length(v)-.435*life;
		crest=exp(-abs(wave)*56.)*(1.-life)*wet*(.17+.83*puddle)*fade;
		bump+=v*sign(wave)*crest*.52;
	}
	if(water){
		vec2 ripples=textureLod(runoff,vec2(x*.31,s*.14-pulse*.48),1.8).gb-.5;
		bump=bump*.32+ripples*vec2(.039,.071)*fade;
	}
	vec3 norm=normalize(vertical+side*bump.x+forward*bump.y);
	NORMAL=normalize(mat3(VIEW_MATRIX)*norm);
	vec3 r=reflect(-eye,norm);
	float g=clamp(dot(norm,eye),0.,1.);
	float gloss=pow(1.-g,3.);
	float rough=clamp(.409-.245*film-.037*rut+.06*patch+.061*joint+(.46-grain)*.16*fade,.115,.52);
	float inset=stroke(lane,.095,aa)*(1.-square);
	rough=mix(rough,.15,inset*fade);
	rough=max(rough,.285-.19*wet-.07*tunnel);
	// Break the long key reflection at the crest instead of bleaching the racing line.
	rough+=.105*(1.-wet)*(1.-tunnel)*smoothstep(8.,45.,depth);
	ROUGHNESS=rough;
	METALLIC=.115+.083*film;
	SPECULAR=.25-.08*wet;
	float fleck=(.51+1.13*grain)*flecks;
	float tracks=1.-rut*(.19+.32*grain2)+.063*(finish.g-.5);
	vec3 base=vec3(.067,.056,.084)*fleck*(1.-.62*film)*tracks;
	base*=1.-(.53*joint+.38*patch+.54*border+.62*kerf+.33*inset)*fade;
	vec3 reflected=vec3(.008,.003,.021)+stage(vec3(.047,.009,.084))*gloss;
	// A sky disc outside the screen trace is evaluated using the local bank.
	vec2 dr=(r.xy-sun_axis.xy);
	float streak=exp(-abs(dr.x)*16.-abs(dr.y)*3.4);
	float shaft=exp(-abs(dr.x)*54.-abs(dr.y)*4.9);
	float stripe=.5+.5*smoothstep(.17,.55,fract((dr.y+.24)*39.));
	reflected+=tint*(.21*streak+.52*shaft*stripe)*(.22+gloss*1.03)*(1.-tunnel)*(1.-wet);
	float slope=max(.023,dot(r,vertical));
	vec2 slope_xz=vec2(dot(r,side),dot(r,forward))/slope;
	// Continuous rail highlights and the overhead conduits reflected in the film.
	float ray_edge=abs(route_x+slope_xz.x*.72);
	float reflection=exp(-abs(ray_edge-surface_half+.08)*1.62);
	reflected+=stage(pink)*(.29*reflection+.067*exp(-edge*.51));
	// Stretch the light image about the line of sight, with the long axis down-road.
	float grain_gain=(.55+.75*grain2+.53*(grain-.42))*(.92+strata.g*.21);
	vec3 near_ray=reflect(-eye,vertical);
	vec2 ray=vec2(dot(near_ray,side),dot(near_ray,forward))/max(.025,dot(near_ray,vertical));
	float lamp=abs(mod(z+ray.y*3.82,25.)-12.5);
	float span=abs(abs(route_x+ray.x*3.82)-surface_half-1.12);
	float lamp_glow=exp(-span*1.57-lamp*.176);
	float channel=abs(abs(route_x+ray.x*.85)-surface_half+.4);
	float stud=abs(mod(z+ray.y*.85+6.25,12.5)-6.25);
	reflected+=grain_gain*(blue*lamp_glow*.61+pink*exp(-channel*2.14-stud*.36)*.69);
	reflected+=vec3(.068,.195,.32)*crest;
	if(tunnel>.001 && full) {
		vec2 roof=p+mix(ray,slope_xz,.21)*8.9;
		float rib=abs(mod(roof.y-.9+3.125,6.25)-3.125);
		float heat=step(1.,mod(floor(mod(roof.y-.9+3.125,50.)/6.25),3.));
		vec3 glow=mix(pink,blue,heat);
		float roof_x=abs(roof.x);
		reflected+=tunnel*stage(glow)*exp(-rib*1.89)*.53*(1.-smoothstep(7.2,surface_half+.5,roof_x));
		reflected+=tunnel*stage(blue*.62*exp(-abs(roof_x-3.1)*2.2)+pink*.53*exp(-abs(roof_x-.35)*2.3));
		reflected+=tunnel*stage(mix(blue,pink,.7))*exp(-abs(edge-3.75)*.85)*.12;
	}
	if(wet>.001) {
		// High signs continue beyond the SSR frustum. Rough water breaks their silhouettes.
		float wall=max(.2,abs(dot(mix(near_ray,r,.25),side)));
		float y=slope*15.5/wall;
		float hit=z+dot(r,forward)*15.5/wall;
		vec2 uv=vec2(fract(hit*.036+grain*.015),1.-clamp((y-2.)*.054,0.,1.));
		uv=.502*vec2(step(x,0.),mod(floor(hit/50.),2.))+.496*uv;
		vec3 sign_color=textureLod(posters,uv,2.5+rough*6.).rgb;
		vec3 panes=mix(pink,blue,smoothstep(.29,.65,hash(vec2(mod(floor(hit/25.),10.),sign(x)))));
		float river=smoothstep(35050.,35140.,s)*(1.-smoothstep(39500.,39595.,s));
		float beam=smoothstep(.35,.81,dust.r*.37+strata.g*.35+grain*.28+sin(hit*.22+strata.r*5.)*.14);
		vec3 window_light=mix(vec3(1.32,.013,.46),vec3(.027,.81,1.37),smoothstep(-.3,.3,sin(hit*.038+sign(x)*2.)));
		float station_glass=smoothstep(36900.,37030.,s)*(1.-smoothstep(37140.,37250.,s));
		window_light=mix(window_light,vec3(.021,.96,.86),station_glass);
		float bank=smoothstep(.25,.83,abs(x)/surface_half);
		vec3 image=mix(sign_color*.14+.021*panes,window_light*(.025+.098*beam)*(.34+film)*bank,river);
		reflected+=wet*image*smoothstep(.05,.32,wall)*(1.-smoothstep(20.,35.,y));
		reflected+=river*window_light*exp(-abs(edge-2.48)*.8)*(.048+.16*beam);
		if(s>38550. && s<39550.){
			float cover=smoothstep(38550.,38790.,s)*(1.-smoothstep(39300.,39550.,s));
			float radius=abs(s-39075.+r.z*36.+x*.31+grain*3.7);
			float shade=exp(-abs(radius-159.)*.064)+exp(-abs(radius-261.)*.076);
			reflected=mix(reflected,reflected*.62+vec3(.013,.27,.72)*shade*(.28+.41*film),cover);
			reflected+=vec3(.17,.067,.47)*exp(-radius*.023)*(.34+.7*film);
		}
		reflected+=wet*(blue*.13*exp(-abs(abs(x)-2.62)*1.88)+pink*.19*exp(-abs(abs(x)-6.88)*1.25));
		reflected+=wet*vec3(.11,.21,.43)*bolt*(.14+film*.65);
	}
	// Analytic continuation for small lamps and transparent energy fields.
	float occlusion=0.;
	// Extend the low-angle key's shadow through the off-screen reflection lobe.
	vec2 light_dir=vec2(dot(side,sun_axis),dot(forward,sun_axis));
	vec2 shade_axis=normalize(light_dir);
	vec2 across=vec2(shade_axis.y,-shade_axis.x);
	float reach=clamp(1./max(.09,dot(vertical,sun_axis)),2.,9.);
	float daylight=(1.-tunnel)*(1.-wet);
	float cast=0.;
	vec3 events=vec3(0.);
	for(int i=0;i<mirror_count;i++){
		vec4 m=mirror[i];
		vec2 delta=m.xy-road;
		float k=m.w;
		float u=abs(delta.x);
		float dist=delta.y;
		if(k==5. || k==8.){
			vec3 c=k==5.?vec3(.003,1.27,.68):tint;
			events+=c*(1.-smoothstep(half_road,half_road+1.,u))*(.26*exp(-abs(dist)*.59)+.8*exp(-abs(dist-slope_xz.y*m.z)*.51));
		} else if(k==1.) {
			float w=abs(delta.x-slope_xz.x*clamp(dist/max(slope_xz.y,.12),0.,4.8));
			events+=vec3(2.65,.011,.085)*exp(-w*4.-abs(dist)*.059)*smoothstep(-.3,.4,dist);
		} else {
			bool small=k>5.;
			float w=small?.16:(k<0.?.595:.89);
			vec2 v=delta-mix(ray,slope_xz,.18)*m.z;
			float line=small?abs(v.x):abs(abs(v.x)-w);
			vec3 c=k==6.?blue:(k==4.?vec3(2.,.49,.036):pink);
			if(k<0.) c=team_colors[int(-k)-1]*1.85;
			events+=c*exp(-line*5.8-abs(v.y)*.27)*(.63+.63*wet)*grain_gain;
			if(!small) {
				occlusion=max(occlusion,exp(-.48*u*u-.10*dist*dist));
				float a=dot(delta,shade_axis);
				float b=abs(dot(delta,across));
				cast=max(cast,(1.-smoothstep(.81,1.42,b))*smoothstep(-1.,1.,a)*(1.-smoothstep(m.z*reach-1.,m.z*reach+1.,a)));
			}
		}
	}
	float texture_gain=(.59+.58*film-wet*.12)*mix(1.,(.31+1.48*grain)*(.79+.46*finish.g),fade)*(1.-.38*patch*fade-.024*salt);
	reflected+=vec3(.038,.032,.085)*puddle+vec3(.063,.038,.041)*max(0.,salt)*fade;
	reflected=(reflected+events)*texture_gain*mix(flecks,.96+puddle*.1,puddle)*mix(1.,tracks,.68)*(.26+.74*exp(-depth*.024));
	vec2 car=road-vec2(pilot.x,0.);
	float downwash=exp(-max(0.,pilot.y)*.7);
	float contact=exp(-dot(car*vec2(.79,.43),car*vec2(.79,.43)))*downwash;
	float shadow=max(contact,occlusion);
	// Anisotropic solar reflection along the travel direction. The local
	// surface normal breaks up the broad disc and its bright inner streak.
	float alignment=abs(dot(r-sun_axis,side));
	float height_error=abs(dot(r-sun_axis,vertical));
	float lobe=exp(-alignment*10.-height_error*5.);
	float core=exp(-alignment*38.-height_error*9.);
	float grooves=clamp(.57+.88*(grain-.41)+.51*(bitumen.g-.5),.14,1.25);
	vec3 amber=vec3(1.7,.39,.073)*palette.x+vec3(.05,.4,.88)*palette.y+vec3(.87,.06,.39)*palette.z;
	reflected*=.69+.12*wet;
	reflected+=amber*(.26*lobe+.63*core)*(1.-.64*palette.y)*grooves*daylight*(1.-occult)*smoothstep(1.,15.,depth);
	if(halo_on>.5) reflected*=1.-.45*halo_cue.y+.10*halo_cue.z;
	reflected+=wet*grain_gain*vec3(.004,.067,.13)*gloss*(.23+film);
	// Side light reflected by the road film. Use a 50 m period so the
	// alternating fixtures remain locked across the ribbon origin wrap.
	float lamp_z=mod(z+ray.y*10.+24.1,50.)-25.;
	float lamp_x=x+ray.x*10.+(strata.g-.5)*1.7;
	vec3 pools=blue*exp(-abs(lamp_x-12.)*.72-abs(abs(lamp_z)-25.)*.13);
	pools+=pink*exp(-abs(lamp_x+12.)*.72-abs(lamp_z)*.13);
	reflected+=pools*wet*grain_gain*(.22+.67*puddle);
	float along=-dot(car,shade_axis);
	float wing=1.-smoothstep(.9,1.9,abs(dot(car,across)));
	float shift=reach*min(pilot.y,7.);
	cast=max(cast,wing*smoothstep(-.8,1.,along-shift)*(1.-smoothstep(reach-.7,reach+1.,along-shift))*exp(-pilot.y*.33));
	shadow=max(shadow,cast*daylight*.84);
	shadow=max(shadow,exp(-dot(car*vec2(.52,.36),car*vec2(.52,.36)))*.91*downwash);
	AO=1.-shadow*.84;
	AO_LIGHT_AFFECT=.66;
	float strip=abs(abs(car.x)-1.16);
	vec3 splash=blue*.26*exp(-strip*1.98-abs(car.y)*.91);
	splash+=pink*(.07+power*.29)*exp(-strip*2.8-abs(car.y+2.45)*.65);
	vec2 barrier=road-vec2(gate.x,-gate.y);
	splash*=downwash;
	splash+=pink*.36*exp(-max(0.,abs(barrier.x)-gate.z)*2.1-abs(barrier.y)*.47);
	// Recessed glass light guides: dim chrome lip, colored core, fine white filament.
	float dash=stroke(mod(z,12.5)-6.25,2.43,az);
	float marker=stroke(mod(z,5.)-2.5,.75,az);
	vec3 led=blue*(.15+.73*dash)*stroke(lane,.051,aa);
	led+=vec3(.49,.84,1.)*dash*stroke(lane,.021,aa);
	led+=blue*(.028+.057*dash)*exp(-lane*6.)*fleck;
	if(open_air>.0){
		// The avenue opens into a mirrored sundial. Long curves describe
		// the two actual cell trails, leaving the unmarked median clear.
		vec3 amber_rail=vec3(2.65,.76,.084);
		vec3 frost=vec3(.008,1.63,2.12);
		vec3 beacon=mix(amber_rail,frost,step(0.,x));
		float slope_in=smoothstep(court.y-600.,court.y-90.,s);
		float slope_out=1.-smoothstep(court.z,court.w,s);
		float line=abs(x)-2.*half_road*slope_in*slope_out;
		float split=smoothstep(.035,.26,slope_in)*smoothstep(.035,.3,slope_out);
		float arcs=abs(line);
		float rail=arcs-2.65;
		float u=mod(s+7.,15.)-7.5;
		float dart=stroke(u+arcs*.84,.44,min(.42,az))*(1.-smoothstep(1.78,2.17,arcs));
		float runner=pow(.5+.5*cos(s*.098-pulse*8.4),5.);
		float glow=exp(-abs(rail)*2.7)*(.27+.27*runner);
		float trace=stroke(rail,.105,aa)+.44*stroke(rail-.36,.037,aa);
		float portal=exp(-abs(s-court.y-20.)*.022);
		float guide=(glow+trace*(.86+.42*runner)+dart*(.43+.62*runner))*split;
		led*=1.-open_air*mix(1.,.68,deck_route.y);
		float span_centre=court.y-310.;
		vec2 q=vec2(x,(s-span_centre)*.46);
		float orbit=length(q);
		float radius=abs(mod(orbit,17.)-8.5);
		float theta=atan(q.y,q.x+.0001);
		float tick=abs(fract(theta*28./PI)-.5);
		float spoke=stroke(tick,.029,min(.027,fwidth(theta)*4.))*(1.-smoothstep(.7,4.,radius));
		float gold=stroke(radius,.088,aa+.43*az)+.39*stroke(radius-.42,.048,aa+.43*az)+spoke*.42;
		float event=square*(1.-smoothstep(48.,123.,orbit))*(1.-split*(1.-smoothstep(2.6,5.,arcs)));
		led+=vec3(.68,.28,.126)*event*gold;
		led+=beacon*open_air*guide;
		reflected*=1.-open_air*.62;
		reflected+=open_air*beacon*split*(.07*exp(-arcs*.23)+(.07+.43*portal)*exp(-abs(rail)*.87))
				*grain_gain*(.39+.61*puddle);
		// A deep cobalt slab under the solar brass and the cool exit.
		base=mix(base,vec3(.016,.018,.049)*fleck*(.63+.44*film),square*.87);
		ROUGHNESS=mix(ROUGHNESS,.304+.038*grain,square);
		METALLIC=mix(METALLIC,.29,square);
		if(deck_route.x>.5 && abs(s-supply)<18.){
			float dz=s-supply;
			float diamond=abs(mod(route_x+3.15,6.3)-3.15);
			float cross_mark=min(max(diamond-.4,abs(dz)-2.1),max(diamond-1.7,abs(dz)-.55));
			float plus=1.-smoothstep(-az,az,cross_mark);
			float band=exp(-abs(abs(dz)-4.)*3.);
			led+=frost*(plus+band+exp(-abs(dz)*.21)*.33);
		}
	}
	if(s>38200. && s<39780.){
		float split=smoothstep(38200.,38550.,s)*(1.-smoothstep(39500.,39780.,s));
		float line=abs(x)-2.*half_road*split;
		float reach=smoothstep(.02,.22,split)*(1.-smoothstep(38550.,38670.,s)* (1.-smoothstep(39380.,39500.,s)));
		float arc=abs(line);
		float runner=pow(.5+.5*cos(s*.105-pulse*8.4),5.);
		float arrow=stroke(mod(s+8.,16.)-8.+arc*.88,.55,min(.5,az))*(1.-smoothstep(1.84,2.57,arc));
		vec3 beacon=x<0.?vec3(.036,1.87,2.25):vec3(2.69,.043,.73);
		led+=beacon*reach*(arrow*(.69+.56*runner)+stroke(arc-3.,.13,aa)+.26*exp(-abs(arc-3.)*1.84));
		if(deck_route.y>1.5){
			led+=beacon*(stroke(edge-1.14,.13,aa)*(.38+.51*runner)+.37*exp(-abs(edge-1.14)*1.6));
			reflected+=beacon*(.05+.18*film)*exp(-edge*.31);
			// UV2 carries signed distances in metres to the two real towers.
			// Shadow the wet deck and catch the seven recessed frames in it.
			bool leaving=abs(UV2.y)<abs(UV2.x);
			float hall=leaving?UV2.y:UV2.x;
			float extent=leaving?29.:23.;
			float shade=1.-smoothstep(extent-5.,extent+5.,abs(hall));
			reflected*=1.-.65*shade;
			float along=hall+mix(ray.y,slope_xz.y,.12)*5.5;
			float frame=abs(mod(along*3./extent+.5,1.)-.5);
			float streak=exp(-frame*7.)*(1.-smoothstep(extent,extent+6.,abs(along)));
			float edge_light=exp(-abs(edge-2.7+grain*.6)*.47);
			vec3 strip=leaving?vec3(2.7,.65,.053):vec3(.08,1.42,2.35);
			reflected+=mix(strip,beacon,.29)*(.085+.3*edge_light)*streak*grain_gain*(.28+film);
			reflected+=strip*exp(-abs(abs(hall)-extent)*.32)*(.026+.13*edge_light);
		}
	}
	led+=pink*stroke(edge-.22,.081,aa)+vec3(1.,.22,.36)*stroke(edge-.22,.024,aa);
	led+=blue*(.64*stroke(edge-.53,.029,aa)+(.10+.77*marker)*stroke(edge-.78,.087,aa));
	reflected*=1.-.5*occult;
	reflected+=vec3(.84,.013,.013)*occult*exp(-abs(x)*.43-depth*.05)*.23;
	float range=abs(road.y-contact_lights.z);
	vec3 warning=vec3(2.4,.026,.008)*exp(-range*.28)*(exp(-abs(x-contact_lights.x)*.73)+exp(-abs(x-contact_lights.y)*.73));
	reflected+=warning*contact_lights.w;
	reflected+=vec3(.01,1.,2.1)*route_glow*exp(-abs(road.y-contact_lights.z)*.19-abs(x-contact_lights.x)*.53);
	led*=1.-.92*dawn;
	float glint=exp(-abs(eye.x-.295+bump.x*.5)*7.4);
	vec3 dawn_sky=mix(vec3(.041,.088,.19),vec3(1.1,.33,.16),clamp(.27+glint*.73-eye.y*.38,0.,1.));
	vec3 satin=dawn_sky*(.054+.58*film+.41*puddle)*mix(.52,1.,grain)*tracks;
	satin+=vec3(.81,.35,.09)*glint*(.17+film*.5)*fleck;
	reflected=mix(reflected,satin+reflected*vec3(1.,.47,.25)*.34,dawn);
	ALBEDO=mix(base,base*1.6+vec3(.022,.025,.039),dawn)*(1.-shadow*.84);
	EMISSION=reflected*(1.-shadow*.91)*(1.-.62*joint*fade)+stage(led)*(.77+.23*dawn)*(1.-max(contact,occlusion)*.82)+splash*fleck*(1.-dawn*.79);
	if(breach!=0. && breach>-15. && abs(road.y-breach)<16. && abs(x)<6.1) EMISSION+=vec3(3.,.04,.01);
	if(gap<23.) EMISSION+=vec3(2.8,.045,.01)*step(.44,fract(gap*.65));
	if(s>5070. && s<5300.) {
		float mark=abs(mod(s+abs(x)*.72,18.)-9.);
		float lane=smoothstep(2.3,2.5,abs(x))*(1.-smoothstep(9.,9.2,abs(x)));
		float arrow=1.-smoothstep(.59,.79,mark);
		EMISSION+=vec3(2.4,.76,.085)*lane*arrow*smoothstep(5070.,5165.,s);
		EMISSION+=vec3(2.,.7,.17)*smoothstep(5297.,5299.,s);
	}
	if(canyon){
		if(water){
			float bank=abs(x-rain_pool.z);
			float ripple=sin(s*1.8+strata.r*7.+x*2.9+pulse*3.);
			float lip=exp(-abs(bank-rain_pool.w+.12+.055*ripple)*13.);
			float warning=1.-smoothstep(0.,18.,block);
			float crestline=stroke(mod(block+sin(x*3.4)*.56,5.)-2.5,.24,min(az,.23));
			float caustic=pow(.5+.5*sin(x*7.+s*.84+strata.r*16.+pulse*3.),5.);
			vec3 pool=vec3(.009,.074,.44)*(.84+.46*ripple)+vec3(.002,.56,1.37)
				*(lip+caustic*.36+warning*crestline);
			float shore=min(block,rain_pool.y-block)+3.6*(dust.g-.55)+1.4*(strata.g-.53);
			float wetness=smoothstep(-.62,4.,shore)*(1.-smoothstep(rain_pool.w-.11,rain_pool.w,bank));
			ROUGHNESS=mix(ROUGHNESS,.068,wetness);
			EMISSION=mix(EMISSION,EMISSION*.39+pool*(1.-.6*contact),wetness);
			ALBEDO*=mix(vec3(1.),vec3(.24,.52,.94),wetness);
		}
		block=road.y-burst_pad.x;
		if(block>=0. && block<burst_pad.y && abs(x-burst_pad.z)<burst_pad.w){
			float rail=abs(x-burst_pad.z);
			float bar=abs(mod(block+rail*1.22,7.)-3.5);
			float paint=stroke(bar,.48,min(.46,az));
			float edge_light=exp(-abs(rail-2.33)*12.);
			float sweep=pow(.5+.5*cos(block*.48-pulse*8.),3.);
			EMISSION=EMISSION*.32+vec3(.008,1.43,.48)*(.09+paint*(.72+.65*sweep)+.82*edge_light)
				*(1.-.72*contact);
			ALBEDO*=vec3(.26,.61,.44);
		}
	}
	// The current is a pair of continuous, branching caustic ribbons. Only
	// their interior moves with time. The shoreline matches the steering test.
	if(tide.y>0. && deck_route.y<.5){
		float u=(road.y-tide.x)/tide.y;
		float center=current_path.x+2.52*tide.z*current_path.y*sin(u*6.2831853-tide.w);
		float split=3.34*current_path.y*smoothstep(.13,.38,u)*(1.-smoothstep(.60,.86,u));
		float dx=abs(abs(route_x-center)-split);
		float banks=dx-current_path.z;
		float ends=smoothstep(-.025,.022,u)*(1.-smoothstep(.98,1.025,u));
		float lane_mask=ends*(1.-smoothstep(-.13,.12+aa,banks));
		float surf=u*tide.y-pulse*28.;
		vec2 rip=texture(runoff,vec2(route_x*.22,surf*.048)).rb;
		float threads=sin(12.*dx+sin(1.6*route_x+.26*surf)+rip.x*3.);
		float foam=pow(.5+.5*threads,5.)*(1.-smoothstep(.02,.35,aa));
		float roll=abs(fract((surf+2.6*dx+1.2*rip.y)/28.)-.5)*28.;
		float peak=exp(-roll*1.18);
		float feather=exp(-abs(banks+.08*(rip.x-.52))*6.3);
		float fresnel=.5+.5*pow(1.-g,3.);
		vec3 core=mix(vec3(.003,.014,.14),vec3(.016,.27,.49),rip.y*.68+.16*fresnel);
		vec3 foam_light=mix(vec3(.01,.67,1.26),vec3(.19,2.,1.03),.58+.41*sin(.15*surf+dx*1.75));
		float contact_gain=current_path.w*exp(-abs(road.y)*.078);
		float light=(1.-shadow*.93)*(.65+.48*grain_gain)*(1.-smoothstep(100.,345.,depth));
		ALBEDO=mix(ALBEDO,vec3(.025,.108,.21),lane_mask*.75);
		ROUGHNESS=mix(ROUGHNESS,.09+.105*rip.x,lane_mask);
		EMISSION*=1.-lane_mask*.40;
		EMISSION+=light*(lane_mask*(core+foam_light*(.23*foam+.64*peak+.19*contact_gain))
			+ends*foam_light*(.58*feather+.062*exp(-abs(banks)*1.41)))*(.73+.31*grain);
	}
	if(delivery.y>0. && deck_route.y<.5){
		float d=road.y-delivery.x;
		float u=clamp(d/delivery.y,0.,1.);
		float dx=abs(route_x-delivery.z-delivery.w*sin(3.14159265*u));
		float cell=(u*9.-round(u*9.))*delivery.y/9.;
		float path_mask=smoothstep(-7.,0.,d)*(1.-smoothstep(delivery.y,delivery.y+7.,d));
		float spot=length(vec2(route_x-ferry.x,(road.y-ferry.y)*.73));
		float eclipse=length(vec2((route_x-ferry.x)*.11,(road.y-ferry.y)*.056));
		float shade=ferry.z*(1.-smoothstep(.54,1.33,eclipse))*.56;
		ALBEDO*=1.-shade;
		EMISSION*=1.-shade;
		vec3 gold=vec3(2.65,.82,.065);
		float print_ring=exp(-abs(length(vec2(dx,cell*.46))-1.53)*7.);
		float glint=exp(-dx*2.48-abs(cell-ray.y)*.21);
		float trace=exp(-abs(dx-1.96)*6.7)*(.33+.23*sin(d*.56-pulse*8.));
		float guide=smoothstep(-300.,-172.,d)*(1.-smoothstep(-32.,0.,d));
		float dotted=stroke(mod(d+8.+dx*1.1,16.)-8.,.39,min(.38,az));
		float line=exp(-abs(dx-1.96)*8.7)*(.19+.1*cos(d*.69-pulse*8.));
		EMISSION+=gold*guide*(line+dotted*(1.-smoothstep(.86,1.9,dx))*.54)*(1.-shadow);
		EMISSION+=gold*grain_gain*(1.-shadow*.89)*(path_mask*(print_ring*.64+trace+.42*glint+.05*exp(-dx*.72))+
			ferry.w*(.86*exp(-spot*.39)+.21*exp(-abs(spot-3.7)*3.3)));
	}
	// Each cross-section carries its own signed curvature, even through an S turn.
	float strength=smoothstep(.19,.57,abs(bend))*(1.-smoothstep(preview*.74,preview,depth));
	if(strength>.001 && bend*x>0. && edge<4.8){
		float along=mod(z+6.25,12.5)-6.25;
		float stripe=edge-1.54-abs(along)*.55;
		float chevron=stroke(stripe,.18,aa+az*.5)*(1.-smoothstep(2.65,3.25,abs(along)));
		float guide=exp(-abs(edge-.95)*2.7);
		float clear=1.-smoothstep(.05,.7,laser.z)*step(road.y,laser.y+4.);
		float shine=.56+.44*smoothstep(.24,.96,cos(depth*.065));
		EMISSION+=strength*clear*(1.-dawn)*vec3(.016,1.42,1.13)
			*(guide+.37*exp(-abs(stripe)*2.)*chevron+chevron*shine*1.48);
	}
	EMISSION*=1.-blackout*.76;
	ALBEDO*=1.-blackout*.65;
	if(flow>.001){
		float path=exp(-abs(abs(car.x)-1.22)*4.)*smoothstep(.0,.9,-road.y);
		EMISSION+=vec3(1.8,.98,.18)*flow*(path*.88+.19*exp(-abs(edge-.36)*3.));
	}
	if(laser.z>0. && road.y>0. && road.y<laser.y+1.){
		float dx=abs(x-laser.x);
		float line=max(exp(-dx*3.),step(dx,1.65)*.19);
		if(laser.w>.5){
			float near_gate=smoothstep(-87.,-12.,road.y-laser.y);
			float guide=exp(-abs(dx-laser.w+.22)*4.)+.65*stroke(mod(road.y-laser.y+dx,9.)-4.5,.28,min(az,.22))*step(dx,2.5);
			EMISSION+=vec3(.01,2.4,1.3)*guide*near_gate;
			line=step(laser.w,dx)*(.19*near_gate+step(laser.y-3.,road.y));
		}
		EMISSION+=vec3(3.6,.012,.01)*line*laser.z*(.69+.31*rhythm);
	}
	EMISSION+=vec3(.01,.81,1.6)*rhythm*exp(-edge*1.5);
	EMISSION+=landing_light(road,grain);
	if(halo_on>.5 && edge<2.2){
		float streak=exp(-abs(depth-4.-halo_cue.x*77.)*.12)*(1.-smoothstep(.58,1.,halo_cue.x));
		// Keep the racing line clear. Each route phrases just the two verge lights.
		float beat_pos=halo_cue.x;
		float side_phase=step(0.,x)*.5;
		float z=depth/80.;
		if(halo_route==1) streak=pow(.5+.5*cos(TAU*(3.*z-beat_pos+side_phase)),5.)*(.24+.72*halo_hit.y);
		else if(halo_route==2) streak=exp(-abs(z+beat_pos-1.)*13.)*(.44+.56*halo_hit.x);
		else if(halo_route==3) streak=smoothstep(z,z+.07,music_band(.18+.48*side_phase).g)*(.26+.55*halo_hit.z);
		else if(halo_route==4) streak=step(.5,fract(z*8.))*(.17+.85*halo_hit.x);
		else if(halo_route==5) streak=exp(-abs(abs(z-.5)-.5*beat_pos)*25.)*(1.-beat_pos);
		else if(halo_route==6) streak=music_band(fract(floor(z*19.)*.173+side_phase)).b*(.35+.65*halo_hit.w);
		else if(halo_route==7) streak=pow(.5+.5*cos(TAU*(z*2.+beat_pos)),3.)*(.26+.63*halo_hit.y);
		else if(halo_route==8) streak=(.15+.84*halo_hit.x)*exp(-abs(z-.4)*3.)+.46*halo_cue.z;
		float pool=exp(-abs(edge-.32)*2.6);
		float light=exp(-abs(edge-.23)*17.);
		float wave=(.13*halo_hit.y+1.26*streak+1.53*halo_cue.z)*(1.-halo_cue.y*.93);
		EMISSION+=mix(vec3(.82,.035,.63),vec3(.086,.77,1.78),.67+.32*halo_hit.y)*
			(light+pool*(.17+grain*.63))*wave*(1.-smoothstep(75.,105.,depth));
	}
	if(ramp_guide.w>0. && road.y>0.){
		// Reflect the two running lights onto the actual ramp catch width.
		float back=ramp_guide.y-road.y;
		float dx=abs(x-ramp_guide.x);
		float rim=dx-ramp_guide.z-.044*max(back,0.);
		float fade_guide=ramp_guide.w*smoothstep(-1.,.5,back)*(1.-smoothstep(12.,20.,back));
		float tick=stroke(mod(back+.08,3.)-1.5,.85,min(az,.6));
		float edge_glow=exp(-abs(rim)*4.)*(.36+grain*.63);
		vec3 guide_color=mix(vec3(1.36,.53,.012),vec3(2.5,1.12,.021),ramp_guide.w);
		EMISSION+=guide_color*fade_guide*(stroke(rim,.058,aa)*tick+edge_glow*.32);
	}
	float pass=shadow_pass*(1.-smoothstep(8.,24.,abs(road.y-shadow_station-abs(x)*.54)));
	EMISSION*=1.-pass*.89;
	ALBEDO*=1.-pass*.83;
	if(switching.y>0.){
		float d=switching.x+road.y;
		float spread=smoothstep(-412.,-64.,d)*(1.-smoothstep(switching.y,switching.y+206.,d));
		float path=abs(x-switching.z*25.2*spread);
		float arrow=stroke(mod(d+path*.91+6.,18.)-9.,.42,min(.36,az));
		float seam=abs(abs(x)-12.6);
		float line=exp(-abs(path-3.55)*3.);
		float wink=.18+.82*pow(.5+.5*cos(d*.126-switching.w*6.),4.);
		float leaf=abs(mod(d,50.)-25.);
		vec3 brass=vec3(2.2,.79,.075);
		vec3 aqua=vec3(.008,1.19,1.5);
		float lip=stroke(edge-.33,.086,aa)+.22*exp(-abs(edge-.4)*2.1);
		EMISSION*=1.-.36*spread;
		EMISSION+=spread*(brass*((.26+1.3*wink)*line+arrow*(1.-smoothstep(2.78,3.25,path))+.16*exp(-path*.4))
			+aqua*(.58*exp(-seam*5.)+lip*(.21+.81*wink)+.31*exp(-abs(leaf-24.52)*5.)));
		ALBEDO*=1.-spread*.8*smoothstep(24.68,24.94,leaf);
	}
	if(eclipse_ship.z>0.){
		vec2 uv=vec2(x+deck_route.x*17.-eclipse_ship.x,road.y-eclipse_ship.y);
		float cone=length(uv/vec2(139.,40.));
		float umbra=(1.-smoothstep(.76,1.21,cone))*eclipse_ship.z;
		float strut=exp(-abs(uv.y-30.)*.3)+exp(-abs(uv.y+30.)*.3);
		float exposed=1.-step(.1,switching.z*deck_route.x);
		EMISSION*=1.-.81*umbra*exposed;
		ALBEDO*=1.-.82*umbra*exposed;
		EMISSION+=vec3(1.23,.44,.05)*strut*umbra*(.37+grain*.7)*exposed;
	}
	if(flux_wall.z>0.){
		EMISSION*=1.-.69*flux_wall.z;
		ALBEDO*=1.-.54*flux_wall.z;
		float gap_x=abs(x-flux_wall.y);
		float ramp_x=abs(x+flux_wall.y);
		float oncoming=road.y-flux_wall.x;
		float mark=road.y+flux_wall.w;
		float pulse_wave=exp(-abs(oncoming)*.35);
		float safe=exp(-abs(gap_x-3.14)*4.)+.68*stroke(mod(mark+.82*gap_x,14.)-7.,.38,min(az,.29))*(1.-smoothstep(1.7,2.53,gap_x));
		float kicker=exp(-abs(ramp_x-2.84)*3.)+.66*stroke(mod(mark+ramp_x*.91,11.)-5.,.38,min(az,.29))*(1.-smoothstep(1.5,2.52,ramp_x));
		float setup=flux_wall.z*smoothstep(-473.,-318.,mark)*(1.-smoothstep(-1.,20.,mark));
		EMISSION+=setup*(vec3(.018,2.,1.08)*safe+vec3(1.9,.61,.02)*kicker);
		EMISSION+=vec3(3.9,.032,.056)*smoothstep(3.55,4.2,gap_x)*flux_wall.z*(pulse_wave+.26*exp(-abs(oncoming)*.053));
	}
	if(grid_loss.x>0.||grid_loss.z>0.){
		float step_no=floor((grid_loss.w+road.y)/22.);
		float marker=mod(grid_loss.w+road.y,22.);
		float kick=pow(grid_loss.y,3.);
		float head=exp(-abs(road.y-95.*(1.-grid_loss.y))*.044);
		float light=exp(-abs(edge-1.)*2.1);
		float bars=stroke(marker-4.,3.,min(az,1.))*stroke(edge-1.,.38,aa);
		bars+=stroke(marker-13.,.48,min(az,.23))*stroke(edge-3.2,1.68,aa);
		float opt=mod(step_no,3.)==0.?1.:.43;
		vec3 emergency=vec3(.014,1.68,1.44);
		EMISSION*=1.-.76*grid_loss.x+grid_loss.z*.89;
		EMISSION+=grid_loss.x*emergency*(light*(.13+head+kick*.18)+bars*(.61+opt*kick*1.4)+stroke(edge-.28,.05,aa)*.58);
		EMISSION+=grid_loss.x*vec3(.11,.69,1.1)*.13*exp(-abs(x)*.39)*(.4+.5*kick);
		EMISSION+=grid_loss.x*emergency*bars*(1.5+head*3.5+kick*2.7);
		EMISSION+=grid_loss.x*vec3(.08,.54,1.31)*(head+.26)*exp(-abs(abs(x)-4.25)*2.75);
		ALBEDO*=1.-grid_loss.x*.63;
	}
	if(outlook.x>7.5){
		float k=outlook.x;
		float here=outlook.y+road.y;
		float wave=outlook.z*(.33+.67*grain);
		float along=pow(.5+.5*cos(.207*here-outlook.w*5.),5.);
		if(k<8.5){
			float join=abs(mod(here,25.)-12.);
			float tear=stroke(join,.18,min(.58,az));
			float arrow=stroke(mod(here-abs(x)*.71,36.)-18.,.61,min(.5,az));
			EMISSION+=wave*(vec3(.014,1.84,1.6)*(arrow*(1.-smoothstep(1.9,2.15,abs(x)))+.52*exp(-abs(abs(x)-2.34)*5.))+
				vec3(2.5,.28,.027)*(tear*vec3(smoothstep(4.,11.,abs(x)))+.87*along*exp(-edge*.52)));
			ALBEDO*=1.-wave*tear*.89;
		}else if(k<9.5){
			float pool=exp(-abs(abs(x)-9.5)*.53);
			EMISSION=EMISSION*(1.-.42*wave)+wave*mix(pink,blue,step(0.,x))*pool*(.12+along*.36);
		}else if(k<10.5){
			float merge=abs(abs(x)-6.7);
			EMISSION+=wave*(mix(pink,blue,step(0.,x))*along*exp(-merge*.53)+vec3(.01,.82,.63)*exp(-abs(abs(x)-2.72)*7.));
		}else if(k<11.5){
			float wide=smoothstep(-478.,-92.,here);
			float line=abs(abs(x)-25.2*wide);
			float radial=length(vec2(x,here+214.));
			vec3 guide=mix(vec3(2.8,.39,.053),vec3(.027,1.45,1.03),step(0.,x));
			EMISSION+=wave*guide*(.25*exp(-line)+stroke(line-2.6,.11,aa)*(.33+along));
			EMISSION+=wave*vec3(.92,.44,1.3)*(stroke(radial-52.,.32,aa)+stroke(radial-60.,.12,aa)+stroke(abs(x)-2.8,.079,aa));
		}else if(k<12.5){
			EMISSION+=wave*vec3(.97,.33,.08)*(.23+exp(-.49*abs(x+3.)))*(.35+grain);
			ALBEDO=mix(ALBEDO,vec3(.115,.061,.113),wave*.5);
		}else{
			float ring=exp(-abs(mod(here-207.+130.5,261.)-130.5)*.072);
			EMISSION*=1.-wave*.67;
			EMISSION+=wave*(vec3(2.3,.019,.073)*ring*(.28+along)+vec3(.012,1.43,1.79)*exp(-abs(abs(x)-3.1)*5.)*(1.+1.4*ring));
		}
	}
	if(finale.z>.001){
		float stage_id=finale.x;
		float t=finale.y+road.y;
		float flash=finale.w;
		float on=finale.z;
		float dim=abs(stage_id-5.)<.1?.88-.64*flash:.39;
		float travel_bar=pow(max(0.,cos(.049*t-.093*finale.y)),8.);
		float strength2=.57+flash*1.4+halo_hit.x*.47;
		float timing=stroke(edge-.86,.067,aa)+stroke(edge-1.06,.043,aa);
		EMISSION*=1.-dim*on;
		ALBEDO*=1.-on*(dim*.59);
		EMISSION+=signature*on*(timing*(.65+travel_bar)+.35*exp(-edge*.51)*(.63+grain))*strength2;
		float across=abs(mod(t+12.5,25.)-12.5);
		if(abs(stage_id-2.)<.1){
			// Reflect the sunset in the outer deck. The mint guidance stays clear.
			float band=stroke(across,.081,az);
			float wire=stroke(abs(mod(x+2.5,5.)-2.5),.043,aa);
			float sheen=exp(-abs(x-4.6*sin(t*.005))* .27);
			EMISSION+=on*vec3(.89,.095,.18)*(.105*sheen*(.59+grain)+.19*band+.091*wire);
		}else if(abs(stage_id-3.)<.1){
			EMISSION+=on*mix(signature,vec3(.92,.073,.22),step(x,0.))*(.054+.31*stroke(across,.11,az))*(.75+travel_bar);
		}else if(abs(stage_id-4.)<.1){
			float hazard=step(.5,fract((t+abs(x)*.65)*.183))*smoothstep(8.7,9.,abs(x));
			EMISSION+=on*signature*(.22*hazard+.27*stroke(across,.105,az))*(.42+grain);
		}else if(abs(stage_id-6.)<.1){
			float reflect=cos(abs(x)*.97-t*.063+sin(t*.02)*1.6)*.5+.5;
			EMISSION+=mix(vec3(1.1,.018,.62),signature,step(x,0.))*on*(.098*reflect+.21*stroke(across,.21,az));
			if(finale.y>=3950. && t>=3950. && t<=6950.){
				float prev=texture(last_lap,vec2((.5+(t-3950.)*.2)/601.,.5)).r;
				float track=abs(x-prev);
				float tape=stroke(track-1.26,.073,aa)+.52*stroke(track-1.53,.04,aa);
				EMISSION+=vec3(1.55,.012,.37)*(tape*(.9+.51*travel_bar)+.22*exp(-.76*track));
			}
		}else if(abs(stage_id-7.)<.1){
			float c1=sin(x*.59+sin(t*.21)+t*.28+finale.y*.004);
			float c2=sin(x*1.8+cos(t*.17)+t*.21-finale.y*.009);
			EMISSION+=signature*.22*on*pow(1.-min(1.,abs(c1+c2)),4.)*(.5+.5*grain);
			float streak=exp(-abs(abs(x)-7.8-1.6*c1-.68*c2)*.53);
			EMISSION+=on*mix(vec3(.91,.022,.255),vec3(1.25,.18,.036),.5+.5*sin(.021*t))*(.19+.27*grain)*streak;
		}
		// The arrows, the visible sweep and the actual contact corridor use
		// the same centre function. Depth is relative to the vehicle.
		if(abs(night_trace.w)>.1){
			float rel=road.y-night_trace.x;
			float k=clamp(1.+rel/max(1.,night_trace.z),0.,1.);
			float path=night_trace.y;
			if(night_trace.z>0.){
				if(abs(stage_id-7.)<.1) path+=night_trace.w*3.45*sin(k*TAU-.7);
				else if(abs(stage_id-4.)<.1) path+=night_trace.w*mix(-3.4,3.4,smoothstep(.12,.93,k));
				else path+=night_trace.w*2.45*sin(PI*k-.7);
			}
			float offset=abs(x-path);
			float width=3.25;
			float lead=rel+night_trace.z;
			float window=smoothstep(-337.,-88.,lead)*(1.-smoothstep(.0,14.,rel));
			float rail=stroke(offset-width,.1,aa)+.38*stroke(offset-width+.29,.046,aa);
			float arrow=abs(mod(lead+offset*1.4+9.,18.)-9.);
			float glow=exp(-.32*offset);
			float beam=(.45+1.52*exp(-abs(lead)*.023)+.57*travel_bar);
			if(abs(stage_id-8.)<.1){
				// Reflected exhaust fades just behind the player and stops at the leader.
				float m=relay_wake.w-road.y;
				float spray=smoothstep(-1.,3.,m)*smoothstep(-6.,3.,road.y)*step(.1,relay_wake.w);
				float span=.61+2.52*(1.-exp(-.16*max(m,0.)));
				float light=exp(-2.3*abs(offset-span))+.29*exp(-offset*.54);
				EMISSION+=relay_wake.rgb*light*window*spray*(.32+.72*grain)*(.56+.48*travel_bar)*(1.-shadow);
			}else{
				EMISSION=mix(EMISSION,EMISSION*.36,window*(1.-smoothstep(2.85,4.,offset)));
				EMISSION+=signature*window*(rail*beam+glow*(.18+beam*.27)+stroke(arrow,.68,az)*(1.-smoothstep(1.6,2.,offset))*(.73+.91*travel_bar));
				EMISSION+=signature*(1.-smoothstep(width,width+.32,offset))*stroke(rel,.48,az)*1.29;
			}
		}
	}
}
