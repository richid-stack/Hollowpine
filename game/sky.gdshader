shader_type sky;
float h(vec2 p){ return fract(sin(dot(p, vec2(127.1,311.7)))*43758.5453); }
float n(vec2 p){ vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(h(i),h(i+vec2(1,0)),f.x), mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x), f.y); }
float fbm(vec2 p){ float a=0.5, s=0.0; for(int k=0;k<6;k++){ s+=a*n(p); p*=2.13; a*=0.5; } return s; }
void sky(){
	float y = max(EYEDIR.y, 0.0);
	vec3 col = mix(vec3(0.92,0.66,0.44), vec3(0.36,0.52,0.74), smoothstep(0.0,0.22,y));
	col = mix(col, vec3(0.10,0.22,0.46), smoothstep(0.2,0.85,y));
	float sd = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	col += vec3(1.0,0.62,0.3)*(pow(sd,6.0)*0.45 + pow(sd,900.0)*12.0);
	vec2 uv = EYEDIR.xz/(y+0.12);
	float c = smoothstep(0.50,0.82, fbm(uv*vec2(0.9,1.8)+vec2(3.0,1.0)));
	vec3 cc = mix(vec3(0.55,0.50,0.58), vec3(1.15,0.82,0.58), 0.35+0.65*pow(sd,3.0));
	col = mix(col, cc, c*smoothstep(0.02,0.18,y)*0.85);
	if (EYEDIR.y < 0.0) col = mix(col, vec3(0.12,0.10,0.08), smoothstep(0.0,0.15,-EYEDIR.y));
	COLOR = col;
}
