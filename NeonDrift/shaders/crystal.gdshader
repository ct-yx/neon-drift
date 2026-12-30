shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
varying vec3 pos;
uniform float amber=0.;
void vertex(){pos=VERTEX;}
void fragment(){
	vec3 n=dot(NORMAL,VIEW)<0.?-NORMAL:NORMAL;
	NORMAL=n;
	vec3 r=reflect(-VIEW,n);
	float band=round(COLOR.a*3.);
	float rim=pow(1.-clamp(dot(n,VIEW),0.,1.),2.);
	// The internal reflection is displaced towards the opposing facet.
	vec3 ray=refract(-VIEW,n,.66);
	vec3 facet=reflect(ray,normalize(n+vec3(.24,-.35,.39)));
	float h=abs(pos.y);
	float glint=pow(max(dot(r,normalize(vec3(-.46,.84,-.24))),0.),37.);
	float cut=clamp(.51+.47*sin(facet.x*6.+facet.y*4.+h*4.),0.,1.);
	float spine=min(min(UV.x-UV.y,1.-UV.x),UV.y);
	float bevel=1.-smoothstep(.0,.021+min(.042,fwidth(spine)),spine);
	float caustic=exp(-abs(facet.x+.43*facet.y+.31)*14.);
	float throat=exp(-abs(h-.09)*9.);
	vec3 azure=mix(vec3(.009,.019,.157),vec3(.004,.51,.94),cut*cut);
	ALBEDO=azure*.18;
	ROUGHNESS=.112+.13*bevel;
	METALLIC=.22;
	CLEARCOAT=.88;
	CLEARCOAT_ROUGHNESS=.14;
	EMISSION=azure*.74+vec3(.035,.74,1.24)*(rim*.76+throat*.46+.66*bevel+caustic*.84+smoothstep(.51,.78,h))
		+vec3(.64,1.,1.)*glint*1.94;
	if(band>.5){
		METALLIC=.88;
		ALBEDO=vec3(.32,.48,.59);
		EMISSION=band>1.5?vec3(.19,1.79,2.67):vec3(.014,.045,.13);
	}
	if(amber>.5 && band!=1.){
		ALBEDO=vec3(.34,.084,.009);
		EMISSION=vec3(1.6,.34,.012)*(.32+.96*cut)+vec3(2.4,1.49,.23)*
			(.4*rim+.76*throat+.92*bevel+.65*caustic)+vec3(1.7,1.4,.91)*glint;
		if(band>1.5) EMISSION=vec3(3.6,1.96,.32);
	}
}
