// 월드 좌표 기반 물결: 물 패스와 반사가 같은 수면 노멀을 쓰도록 공유한다.
#define WATER_WAVE_STRENGTH 1.0 // Water ripple normal strength [0.0 0.25 0.5 0.75 1.0 1.25 1.5 2.0 2.5 3.0 4.0]

const float WATER_WAVE_FADE_START = 24.0; // blocks; distant ripples turn into sub-pixel shimmer
const float WATER_WAVE_FADE_END = 96.0;
const float WATER_WAVE_FADE_MIN = 0.35;
const float WATER_WAVE_RAIN_BOOST = 0.5;
const float WATER_FALL_SPEED = 1.6;       // blocks per second down vertical water
const float WATER_FALL_STRETCH = 0.4;     // < 1 stretches waterfall ripples into vertical streaks

// Adds one directional sine wave: height in x, slope along the plane axes in yz.
vec3 addWaterWave(vec3 field, vec2 p, vec2 dir, float wavelength, float slope, float speed, float time) {
    float k = 6.2831853 / wavelength;
    float phase = (dot(p, dir) + time * speed) * k;
    return field + vec3(sin(phase) * slope, dir * (slope * cos(phase)));
}

// Wavelengths are not whole blocks and directions are off-axis, so the pattern never repeats per block.
vec3 getWaterWaveField(vec2 p, float time) {
    vec3 field = vec3(0.0);
    field = addWaterWave(field, p, vec2( 0.82,  0.57), 7.3, 0.050, 0.55, time);
    field = addWaterWave(field, p, vec2(-0.43,  0.90), 4.1, 0.042, 0.45, time);
    field = addWaterWave(field, p, vec2( 0.97, -0.24), 2.3, 0.034, 0.35, time);
    field = addWaterWave(field, p, vec2(-0.71, -0.70), 1.3, 0.026, 0.26, time);
    field = addWaterWave(field, p, vec2( 0.19,  0.98), 0.73, 0.018, 0.20, time);
    field.x /= 0.170; // sum of slopes, so height stays in [-1, 1]
    return field;
}

// World-space ripple normal for a water face; height returns the normalized wave height in [-1, 1].
vec3 getWaterSurfaceNormal(vec3 worldPos, vec3 baseNormal, float viewDistance, float time, float rain, out float height) {
    vec3 tangentRef = abs(baseNormal.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
    vec3 tangent = normalize(cross(tangentRef, baseNormal));
    vec3 bitangent = cross(baseNormal, tangent);

    vec2 p = vec2(dot(worldPos, tangent), dot(worldPos, bitangent));
    float vertical = 1.0 - abs(baseNormal.y);
    // On waterfalls the bitangent runs vertically: stretch along it and scroll the pattern downward.
    float fallDir = bitangent.y >= 0.0 ? 1.0 : -1.0;
    p.y = mix(p.y, p.y * WATER_FALL_STRETCH + time * WATER_FALL_SPEED * fallDir, vertical);

    vec3 field = getWaterWaveField(p, time);
    height = field.x;

    float distanceFade = mix(1.0, WATER_WAVE_FADE_MIN, smoothstep(WATER_WAVE_FADE_START, WATER_WAVE_FADE_END, viewDistance));
    float strength = WATER_WAVE_STRENGTH * distanceFade * (1.0 + clamp(rain, 0.0, 1.0) * WATER_WAVE_RAIN_BOOST);
    return normalize(baseNormal - (tangent * field.y + bitangent * field.z) * strength);
}
