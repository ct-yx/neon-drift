shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;
uniform sampler2D enamel: source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D orm: filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D relief: filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D emit: filter_linear_mipmap,repeat_disable;
uniform sampler2D markings : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform float throttle;
uniform float pulse;
uniform float impact;
uniform float bore;
uniform float rain;
uniform vec3 palette=vec3(1,0,0);
uniform vec3 sun_axis=vec3(0,.2,-1);
uniform vec3 forward_axis=vec3(0,0,-1);
uniform float mint;
uniform float station;
uniform bool hero;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
uniform vec4 livery : source_color = vec4(0.);
#else
instance uniform vec4 livery : source_color = vec4(0.);
#endif
uniform float flow;
uniform bool full=true;
varying vec3 local;
varying vec3 world;
void vertex(){
	local=VERTEX;
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	float id=round(COLOR.r*15.);
	vec2 uv=(vec2(mod(id,4.),floor(id/4.))+.009+.982*fract(UV))*.25;
	vec2 dx=dFdx(UV)*.2455,dy=dFdy(UV)*.2455;
	vec3 albedo=textureGrad(enamel,uv,dx,dy).rgb;
	vec3 packed=textureGrad(orm,uv,dx,dy).rgb;
	float mask=textureGrad(emit,uv,dx,dy).r;
	// Project the same stencil onto the split nacelle panels, preserving type direction.
	if(hero) {
		vec2 decal=vec2((local.x-sign(local.x)*1.215)/.9+.5,(local.z+.92)/2.24);
		vec4 ink=texture(markings,decal);
		float dye=ink.a*step(.21,local.y)*(id==0.?1.:0.);
		albedo=mix(albedo,ink.rgb*(.73+.27*packed.r),dye);
		packed.gb=mix(packed.gb,vec2(.32,.24),dye);
	}
	// A single paint instance follows each rival through passes and breakups.
	bool grid=livery.a>.5;
	vec3 reflector=vec3(0.);
	if(grid){
		float stripe=1.-smoothstep(.024,.04,abs(local.z-.58-abs(local.x)*.82));
		if(id==7.) albedo=mix(albedo*.45,livery.rgb*.56,.73);
		if(id==13.) albedo=mix(albedo,livery.rgb,.74-.59*stripe);
		if(id==9. || id==11.) albedo=mix(livery.rgb,vec3(1.),.07);
		// Grid shells and their matching debris carry the same decal row in
		// vertex alpha. Original fleet models use 1.0 and keep their paint.
		if(COLOR.a<.75){
			float row=round(COLOR.a*8.);
			float span=abs(local.x);
			float side=sign(local.x);
			float sweep=local.z+.46*span;
			float band=1.-smoothstep(.095,.112,abs(sweep-.58));
			float pin=1.-smoothstep(.013,.024,abs(sweep-.748));
			if(id==13.) albedo=mix(albedo,livery.rgb*.83,.64);
			if(id==9. || id==11.) albedo=mix(livery.rgb,vec3(1.),.025);
			if(id==0. || id==7. || id==13.){
				albedo=mix(albedo,vec3(.017,.012,.043),band*.91);
				albedo=mix(albedo,livery.rgb,pin);
				// Independent flank and shoulder projections keep both sides readable.
				vec2 flank=vec2((.766-local.z)*side/1.16+.5,(.327-local.y)/.292);
				vec2 pod=vec2((-.671-local.z)*side/1.01+.5,(span-.744)/.291+.5);
				vec2 label=local.z>.12?flank:pod;
				float panel=local.z>.12?step(.808,span):step(.153,local.y);
				vec4 ink=texture(markings,vec2(label.x,(row+clamp(label.y,.006,.994))*.2));
				float dye=ink.a*panel*step(max(abs(label.x-.5),abs(label.y-.5)),.5);
				albedo=mix(albedo,ink.rgb,dye);
				packed.gb=mix(packed.gb,vec2(.34,.22),dye);
				reflector=ink.rgb*dye*.14;
			}
		}
	}
	bool glass=id==6.;
	bool fiber=id==3.||id==4.;
	bool brushed=id==2.||id==5.||id==15.;
	bool neon=id>=8.&&id<=12.;
	vec3 n=normalize(NORMAL);
	if(dot(n,VIEW)<0.) n=-n;
	float ao=clamp(packed.r*COLOR.g,.08,1.);
	float wear=clamp((COLOR.b-.46)*.48,0.,.25)*smoothstep(.11,.40,packed.g);
	if(full){
		vec3 nm=textureGrad(relief,uv,dx,dy).rgb*2.-1.;
		vec3 u=cross(dFdy(VERTEX),n),v=cross(n,dFdx(VERTEX));
		vec3 t=u*dx.x+v*dy.x,b=u*dx.y+v*dy.y;
		float amp=inversesqrt(max(0.000000000001,max(dot(t,t),dot(b,b))));
		n=normalize(n+(t*nm.x+b*nm.y)*amp*(fiber?.91:.53));
	}
	vec3 wn=mat3(INV_VIEW_MATRIX)*n;
	vec3 eye=normalize(CAMERA_POSITION_WORLD-world);
	vec3 r=reflect(-eye,wn);
	float rim=pow(1.-clamp(dot(eye,wn),0.,1.),3.);
	vec3 sky=vec3(1.,.32,.107)*palette.x+vec3(.075,.72,1.)*palette.y+vec3(.96,.034,.57)*palette.z;
	vec3 pink=vec3(1.67,.005,.279),cyan=vec3(.01,1.08,1.63);
	float along=station+dot(world,forward_axis);
	float run=along+dot(r,forward_axis)*clamp((8.92-world.y)/max(.12,r.y),0.,30.);
	float y=mod(along+2.225,50.),z=mod(run+2.225,50.);
	float under=abs(mod(y,6.25)-3.125),across=abs(mod(z,6.25)-3.125);
	vec3 beam=mix(pink,cyan,step(1.,mod(floor(y/6.25),3.)));
	vec3 rib=mix(pink,cyan,step(1.,mod(floor(z/6.25),3.)));
	float sun=pow(max(0.,dot(r,sun_axis)),39.);
	vec3 env=mix(vec3(.018,.009,.05),vec3(.20,.28,.53),smoothstep(-.1,.74,r.y));
	env+=sky*(.51*exp(-abs(r.y-.1)*11.)+3.*sun+.91*exp(-abs(r.y-.151)*88.))*(1.-bore)*(1.-rain);
	env+=mix(pink,cyan,smoothstep(-.33,.33,r.x))*(.06+.74*exp(-abs(r.y+.133)*23.))*(1.-.7*abs(r.z));
	env+=rib*(2.45*exp(-across*5.)+.32*exp(-across*.8))*smoothstep(.08,.8,r.y)*bore;
	env+=rain*mix(pink,cyan,smoothstep(-.05,.05,r.x))*(.14+.46*max(0.,cos(r.x*26.+run*.35)));
	env+=vec3(.83,.91,1.)*pow(max(0.,dot(r,normalize(vec3(-.58,.89,-.41)))),28.)*.77;
	if(hero) env=mix(env,vec3(.04,2.65,1.53),mint*.83);
	bool lacquer=id==0.||id==1.||id==7.||id==13.;
	float ceramic=step(.36,albedo.b);
	// Dielectric paint and carbon sit below a separate clear coat. Only exposed metal tints reflections.
	float metal=brushed?packed.b:(id==14.?packed.b:.025);
	float rough=clamp(packed.g+.09*wear-rain*.027,.075,.74);
	vec3 f0=mix(vec3(.04),albedo,metal);
	vec3 fresnel=f0+(max(vec3(1.-rough),f0)-f0)*rim;
	float gloss=(1.-rough)*(1.-rough);
	vec3 spec_env=env*fresnel*gloss;
	float facing=dot(wn,sun_axis);
	float exposure=smoothstep(-.18,.63,facing);
	vec3 bounce=spec_env*(glass?.74:.47);
	// Warm edge from the low sun, cool fill on the opposite bevel.
	float edge=pow(1.-clamp(dot(eye,wn),0.,1.),2.);
	float direct=(1.-bore)*(1.-rain);
	bounce+=sky*direct*edge*(.045+.72*exposure);
	bounce+=vec3(.06,.28,.75)*edge*smoothstep(.25,.93,-wn.x)*.54;
	bounce+=sky*direct*pow(clamp(dot(r,sun_axis),0.,1.),100.)*(glass?2.4:.93);
	bounce+=beam*bore*exp(-under*1.64)*max(0.,wn.y)*(.08+.33*ceramic);
	bounce+=sky*rim*.12*direct;
	if(hero){
		bounce+=cyan*max(0.,-wn.y)*.28*(1.-smoothstep(-.33,.18,local.y));
		bounce+=pink*exp(-abs(local.z-2.22)*4.)*(.041+.056*throttle);
		bounce+=vec3(.009,.018,.041)*ceramic*max(0.,wn.y);
	}
	if(glass){
		// Two reflections, silver frame and a dark inner laminate.
		bounce+=vec3(.009,.037,.073)*max(0.,wn.y)+vec3(.042,.117,.18)*exp(-abs(wn.x+.26)*52.);
		bounce+=vec3(.5,.8,1.)*exp(-abs(wn.x+.285)*90.)*.13;
	}
	NORMAL=n;
	AO=ao;
	AO_LIGHT_AFFECT=.34;
	ALBEDO=mix(albedo,vec3(.39,.44,.56),wear);
	METALLIC=mix(metal,.94,wear);
	ROUGHNESS=rough;
	SPECULAR=glass?.83:.52;
	CLEARCOAT=lacquer?.94:(glass?.72:(fiber?.24:.0));
	CLEARCOAT_ROUGHNESS=glass?.065:clamp(.065+rough*.29,.08,.29);
	vec3 glow=albedo*mask*(id==10.?1.95+throttle*1.37:2.72+.12*pulse);
	if(grid){
		glow+=livery.rgb*rim*.19+reflector;
		if(id==9. || id==11.) glow+=livery.rgb*mask*1.34;
	}
	if(hero && flow>0.){
		float seam=smoothstep(.18,.72,COLOR.b)*smoothstep(.2,.53,ao);
		vec3 gold=vec3(2.65,1.16,.18);
		glow=mix(glow,gold*mask*1.27,flow);
		glow+=flow*gold*(.21*seam+.074*rim);
		ALBEDO=mix(ALBEDO,vec3(.94,.64,.23),flow*(lacquer?.34:.035));
	}
	EMISSION=cyan*rim*(hero?.054:(grid?.038:.28))+bounce*mix(.05,.87,ao)+glow+vec3(2.,.28,.10)*impact;
}
