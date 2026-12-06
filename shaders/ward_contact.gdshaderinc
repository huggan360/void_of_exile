// Local compression followed by a travelling elastic ridge. Chord distance
// stays continuous across the poles and avoids acos on the vertex path.
uniform float pressure = 0.0;
uniform vec3 pressure_axis = vec3(0.0,0.0,1.0);
vec3 ward_displacement(vec3 normal_dir) {
	float displacement = 0.0;
	for(int i=0;i<8;i++){
		vec4 hit = hits[i];
		if(hit.w <= 0.0 || hit.w >= 1.0) continue;
		float distance_from_hit = length(normal_dir-normalize(hit.xyz));
		float age = hit.w;
		float compression = exp(-distance_from_hit*distance_from_hit*13.0-age*12.0);
		float delta = distance_from_hit-age*1.65;
		float ridge = exp(-delta*delta*70.0) * (1.0-age)*(1.0-age);
		displacement += -0.24*compression + 0.065*ridge;
	}
	float facing = max(dot(-pressure_axis,normal_dir),0.0);
	return normal_dir*clamp(displacement,-0.28,0.10) + pressure_axis*(pressure*facing*facing*0.22);
}
