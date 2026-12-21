// Loader directives and shadow-space distortion shared by shadow rendering and composite2 sampling.
const int shadowMapResolution = 2048; // Shadow map resolution [1024 2048 3072 4096 6144 8192]
const float shadowDistance = 256.0; // Shadow projection radius in blocks (the maximum when auto distance is on) [32.0 48.0 64.0 96.0 128.0 160.0 192.0 256.0 320.0 384.0 512.0]
const float shadowDistanceRenderMul = 1.0; // Render shadow casters only within shadowDistance
const float shadowIntervalSize = 8.0;
const float sunPathRotation = -30.0; // Tilt of the sun and moon path in degrees; 0 passes straight overhead [-60.0 -50.0 -45.0 -40.0 -35.0 -30.0 -25.0 -20.0 -15.0 -10.0 0.0 10.0 20.0 30.0 40.0 50.0 60.0]
const bool shadowtex0Nearest = true;
const bool shadowHardwareFiltering = false;

const float SHADOW_TEXEL_SIZE = 1.0 / float(shadowMapResolution);

// 0 keeps texels evenly spread; values near 1 pack more of the map near the player.
const float SHADOW_DISTORTION = 0.85;

#define SHADOW_AUTO_DISTANCE 1 // Fit the shadow range to the render distance, up to shadowDistance [0 1]
#define SHADOW_AUTO_DISTANCE_RATIO 0.75 // Shadow range as a fraction of the render distance in auto mode [0.25 0.4 0.5 0.6 0.75 0.9 1.0]
const float SHADOW_AUTO_MIN_DISTANCE = 16.0;

// Shadow radius in use. The loader's projection always spans shadowDistance; auto mode shrinks it
// to the render distance so the whole map resolution covers what is actually visible.
float getEffectiveShadowDistance(float renderDistance) {
#if SHADOW_AUTO_DISTANCE == 1
    return clamp(renderDistance * SHADOW_AUTO_DISTANCE_RATIO, SHADOW_AUTO_MIN_DISTANCE, shadowDistance);
#else
    return shadowDistance;
#endif
}

// Clip-space zoom from the loader projection to the effective range (1 when the full range is used).
float getShadowRangeScale(float renderDistance) {
    return shadowDistance / getEffectiveShadowDistance(renderDistance);
}

float getShadowDistortionFactor(vec2 shadowClipXY) {
    return length(shadowClipXY) * SHADOW_DISTORTION + (1.0 - SHADOW_DISTORTION);
}

vec2 distortShadowClip(vec2 shadowClipXY) {
    return shadowClipXY / getShadowDistortionFactor(shadowClipXY);
}

// World size of one shadow texel relative to the undistorted map (derivative of the distortion).
float getShadowDistortionTexelScale(vec2 shadowClipXY) {
    float factor = getShadowDistortionFactor(shadowClipXY);
    return factor * factor / (1.0 - SHADOW_DISTORTION);
}
