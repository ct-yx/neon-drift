shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform float boost;
uniform float sprint;
uniform float hyper;
uniform float surge;
uniform float clock;
uniform float damage;
uniform float damage_side;
uniform float hit;
uniform float impact;
uniform float blackout;
uniform float bolt;
uniform float rainfall;
uniform float charge;
uniform float sonic;
uniform vec3 hit_tint;
uniform vec2 flow;
void fragment() {
	vec2 p = UV - vec2(.5,.46);
	float side = abs(p.x)*2.;
	float edge = smoothstep(.52,1.,side);
	float rush = clamp(sprint + .7*surge + .38*hyper,0.,1.);
	// A single lookup keeps the vanishing point sharp; only the outer road bends.
	vec3 col = texture(scene,UV-p*edge*(.007*boost+.035*rush)).rgb;
	vec3 neon = mix(vec3(.61,.13,1.),vec3(.06,.86,1.),UV.x);
	float band = fract(p.y*11./max(.26,abs(p.x))+.5);
	float streak = smoothstep(.86,.99,band)*smoothstep(.28,.96,fract(side*2.-clock*2.7+band));
	col += neon*edge*(.045*boost+.12*charge+rush*(.18+.64*streak)+.15*sonic);
	col += hit_tint*hit*edge*.3 + vec3(.12,.07,.01)*flow.x*edge;
	col += vec3(.08,.14,.21)*bolt*rainfall*(1.-UV.y);
	float rim = max(edge,smoothstep(.31,.51,abs(UV.y-.5)));
	col = mix(col,vec3(1.,.02,.13),clamp(damage*rim*(.62+damage_side*p.x*.55),0.,1.));
	col *= 1.-.65*blackout*rim;
	COLOR = vec4(mix(col,vec3(1.,.68,.79),impact),1.);
}
