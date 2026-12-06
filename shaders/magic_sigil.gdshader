shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 tint : source_color = vec3(0.3,1.0,0.65);
uniform float intensity = 1.0;
uniform float phase = 0.0;
uniform float style = 0.0;
float ink(float d,float w){return 1.0-smoothstep(w,w+max(fwidth(d),0.004),abs(d));}
void fragment(){
	vec2 p = UV*2.0-1.0;
	float bloom = smoothstep(0.02,0.40,phase);
	float r = length(p)/(0.52+0.48*bloom);
	float a = atan(p.y,p.x+0.00001);
	float motif;
	float detail;
	if(style < 0.5){
		// Two whorls of tapered leaves unfurl from a common stem.
		float petal = pow(0.5+0.5*cos(a*6.0),0.65);
		float leaf = r-(0.26+0.59*petal);
		float lobe = r-(0.20+0.38*(1.0-petal));
		motif = ink(leaf,0.012)+0.68*ink(lobe,0.009);
		detail = smoothstep(0.12,0.28,r)*(1.0-smoothstep(-0.02,0.0,leaf))*(0.13+0.4*exp(-abs(sin(a*3.0))*15.0));
	}else{
		// An eclipsed aperture opens inside two interlocking triangular seals.
		float t = a+phase*0.55;
		float outer = r*cos(mod(t+PI/3.0,TAU/3.0)-PI/3.0);
		float inner = r*cos(mod(t+2.0*PI/3.0,TAU/3.0)-PI/3.0);
		motif = ink(outer-0.42,0.009)+ink(inner-0.42,0.009);
		float spiral = sin(a*3.0+r*18.0-phase*8.0);
		detail = exp(-abs(spiral)*5.0)*smoothstep(0.08,0.22,r)*(1.0-smoothstep(0.4,0.67,r));
	}
	float arc = smoothstep(0.18,0.42,abs(sin(a*3.0+phase)))*ink(r-0.91,0.009);
	float sweep = pow(0.5+0.5*cos(a-TAU*phase+r*2.5),4.0);
	float envelope = smoothstep(0.0,0.11,phase)*(1.0-smoothstep(0.65,1.0,phase));
	vec3 pearl = mix(tint,vec3(1.0,0.9,0.68),0.65);
	ALPHA = clamp(envelope*(detail+motif+arc)*2.0,0.0,1.0);
	ALBEDO = intensity*(tint*(detail*1.8+motif*0.7+arc*0.7)+pearl*(motif+arc)*sweep*2.3);
}
