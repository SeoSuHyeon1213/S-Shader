// Water depth response shared by transparency and final reflections.
const float WATER_SHALLOW_DEPTH = 2.0;
const float WATER_DEEP_DEPTH = 12.0;
const float WATER_SHALLOW_ALPHA = 0.35;
const float WATER_DEEP_ALPHA = 0.70;
const float WATER_SHALLOW_REFLECTION = 0.25;
const float WATER_DEEP_REFLECTION = 0.60;
const float WATER_FALLBACK_ALPHA = 0.45;
const float WATER_REFLECTION_REFERENCE = 0.60;
const float WATER_F0 = 0.02; // water reflectance looking straight down

// Schlick Fresnel: looking down shows the floor, grazing views mirror the sky.
// At the default intensity (the reference) a grazing view reflects fully.
float getWaterReflectionAmount(float cosTheta, float intensity) {
    float fresnel = WATER_F0 + (1.0 - WATER_F0) * pow(1.0 - clamp(cosTheta, 0.0, 1.0), 5.0);
    return clamp(fresnel * intensity / WATER_REFLECTION_REFERENCE, 0.0, 1.0);
}

#define WATER_REFRACTION 1 // Refracted floor with per-channel absorption; 0 = plain alpha blending [0 1]
#define WATER_CLARITY 1.0 // How far light travels through water before it fades [0.5 0.75 1.0 1.25 1.5 2.0 3.0]
#define WATER_REFRACTION_STRENGTH 1.0 // Floor distortion by ripples [0.0 0.25 0.5 0.75 1.0 1.5 2.0]
const float WATER_BASE_ABSORPTION = 0.15;    // per block for every channel: ~16% of light left after 12 blocks
const float WATER_COLOR_ABSORPTION = 0.25;   // per block, scaled by -log(biome water color)
const float WATER_REFRACTION_UV_SCALE = 0.04; // screen offset per unit of ripple normal tilt
const float WATER_REFRACTION_DEPTH_FULL = 3.0; // blocks of water before distortion reaches full strength
const float WATER_SURFACE_MIN_OPACITY = 0.15; // water color kept even over a floor right below the surface
const float WATER_MISSING_FLOOR_PATH = 64.0;

// Absorption per block: a shared base plus the channels the biome water color lacks,
// so swamp water turns murky while warm-ocean water stays clear and teal.
vec3 getWaterAbsorption(vec3 biomeWaterColor) {
    vec3 tint = biomeWaterColor / max(max(biomeWaterColor.r, biomeWaterColor.g), max(biomeWaterColor.b, 0.001));
    vec3 colorAbsorption = -log(clamp(tint, vec3(0.05), vec3(1.0))) * WATER_COLOR_ABSORPTION;
    return (vec3(WATER_BASE_ABSORPTION) + colorAbsorption) / WATER_CLARITY;
}

float getWaterColumnDepth(
    sampler2D opaqueDepthTexture,
    vec2 uv,
    vec3 surfaceViewPos,
    mat4 projectionInverse,
    mat4 modelViewInverse
) {
    float bottomDepth = texture2D(opaqueDepthTexture, uv).r;
    // A missing bottom is optically deep, not a nearby shallow surface.
    if (bottomDepth >= 1.0) return WATER_DEEP_DEPTH;

    vec4 bottomClip = vec4(uv * 2.0 - 1.0, bottomDepth * 2.0 - 1.0, 1.0);
    vec4 bottomView = projectionInverse * bottomClip;
    vec3 bottomViewPos = bottomView.xyz / bottomView.w;
    vec3 columnDelta = (modelViewInverse * vec4(surfaceViewPos - bottomViewPos, 0.0)).xyz;
    // Vertical separation avoids treating a long grazing view ray as deep water.
    return max(columnDelta.y, 0.0);
}

float getWaterDepthFactor(float columnDepth) {
    return smoothstep(WATER_SHALLOW_DEPTH, WATER_DEEP_DEPTH, columnDepth);
}

float getWaterReflectionScale(float depthFactor) {
    return mix(WATER_SHALLOW_REFLECTION, WATER_DEEP_REFLECTION, depthFactor) / WATER_REFLECTION_REFERENCE;
}
