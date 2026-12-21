// Shadow mapping utilities

#include "/lib/shadow_settings.glsl"

#define SHADOW_MODE 0 // Shadow filter mode: 0 = stable Poisson PCF, 1 = experimental PCSS [0 1]

#define SHADOW_STRENGTH 1.0 // Cast shadow darkness multiplier [0.0 0.25 0.5 0.75 0.9 1.0 1.1 1.2 1.3 1.5 1.75 2.0 2.5 3.0 4.0 5.0]

#define SHADOW_SOFTNESS 1.0 // Shadow edge width in the default filter mode [0.0 0.25 0.5 0.75 1.0 1.25 1.5]

const float SHADOW_DARKNESS = 0.94;
const float SHADOW_FADE_START = 0.72; // fraction of the effective shadow distance where cast shadows start fading
const float SHADOW_FADE_END = 0.94;
const float SHADOW_BIAS_TEXELS = 0.6;
const float SHADOW_SLOPE_BIAS_TEXELS = 2.4;
const float SHADOW_MAX_SLOPE = 1.5;
const float SHADOW_DISTANCE_BIAS = 0.0015;
const float SHADOW_NORMAL_OFFSET_TEXELS = 0.3; // small, so low objects such as grass keep their shadow length
const float SHADOW_OFFSET_BIAS_TEXELS = 0.5;   // depth bias left once the receiver gradient handles the slope
const float SHADOW_GRADIENT_MIN_NOL = 0.02;    // keeps the receiver gradient finite on walls parallel to the light
const float SHADOW_SOLID_FACE_MIN = 0.9999;    // axis-aligned block faces; excludes crossed plants and rippled water
const float SHADOW_GRAZING_FADE = 0.12;        // walls this close to parallel with the light get even partial shade
const float SHADOW_GRAZING_LIGHT = 0.5;        // light left on a wall exactly parallel to the light, e.g. east and west walls at noon
const float SHADOW_GRAZING_BACK = 0.072;       // the partial light fades out by this angle on the far side
const float SHADOW_PARALLEL_MIN_NOL = 0.03;    // below this the receiver gradient is too steep to use
const float SHADOW_EDGE_FADE = 0.045;
const float SHADOW_STABLE_PCF_RADIUS = 0.95;
const float SHADOW_SOFT_WORLD_RADIUS = 0.10; // blocks at softness 1; constant in the world instead of per texel
const float SHADOW_SOFT_MAX_RADIUS = 4.0;     // texels; wider would show the 9 filter taps as separate steps
const float SHADOW_SOFT_MAX_SLOPE = 3.0;
const float SHADOW_STABLE_PCSS_SEARCH_RADIUS = 1.45;

const float SHADOW_POISSON_RADIUS = 1.65;
const float SHADOW_POISSON_NEAR_RADIUS = 1.15;
const int SHADOW_PCF_SAMPLES = 8;
const int PCSS_BLOCKER_SAMPLES = 8;
const int PCSS_FILTER_SAMPLES = 8;
const float PCSS_SEARCH_NEAR_RADIUS = 1.0;
const float PCSS_SEARCH_FAR_RADIUS = 2.6;
const float PCSS_LIGHT_SIZE = 16.0;
const float PCSS_MIN_RADIUS = 0.65;
const float PCSS_MAX_RADIUS = 2.8;
const float RAIN_EXPOSURE_MIN = 0.08;

const float SHADOW_MOON_STRENGTH = 0.42;
const float SHADOW_HORIZON_FADE_START = 0.02; // light direction world Y
const float SHADOW_HORIZON_FADE_END = 0.20;

vec3 getShadowLightDirection() {
    // The light-view Z row points toward the sun/moon in world space.
    return normalize(vec3(shadowModelView[0].z, shadowModelView[1].z, shadowModelView[2].z));
}

float getShadowLightFade() {
    // Fade by the actual light elevation, so grazing light near the sun/moon switch casts no streaks.
    float elevationFade = smoothstep(SHADOW_HORIZON_FADE_START, SHADOW_HORIZON_FADE_END, getShadowLightDirection().y);
    // sunAngle below 0.5 means the sun is the shadow light. Moon shadows stay subtle for night readability.
    float lightStrength = sunAngle < 0.5 ? 1.0 : SHADOW_MOON_STRENGTH;
    return elevationFade * lightStrength;
}

float getShadowTexelWorldSize(float texelScale) {
    return 2.0 * SHADOW_TEXEL_SIZE / max(abs(shadowProjection[0].x) * getShadowRangeScale(far), 0.00001) * texelScale;
}

// Filter radius in texels. Distant texels are already wide, so the radius falls back to the stable minimum there.
float getSoftShadowRadius(float texelScale) {
    float radius = SHADOW_SOFT_WORLD_RADIUS * SHADOW_SOFTNESS / max(getShadowTexelWorldSize(texelScale), 0.00001);
    return clamp(radius, SHADOW_STABLE_PCF_RADIUS, SHADOW_SOFT_MAX_RADIUS);
}

float getShadowBias(vec3 worldNormal, float normalMask, float texelScale, float filterRadius) {
    float noL = clamp(abs(dot(worldNormal, getShadowLightDirection())), 0.0, 1.0);
    float slope = sqrt(max(1.0 - noL * noL, 0.0)) / max(noL, 0.2);
    // Taps beyond the stable radius reach further along a tilted surface and need that much more bias.
    float wideSlope = mix(1.0, min(slope, SHADOW_SOFT_MAX_SLOPE), clamp(normalMask, 0.0, 1.0));
    float wideBias = wideSlope * max(filterRadius - SHADOW_STABLE_PCF_RADIUS, 0.0);
    slope = mix(1.0, min(slope, SHADOW_MAX_SLOPE), clamp(normalMask, 0.0, 1.0));
    float depthPerTexel = getShadowTexelWorldSize(texelScale) * abs(shadowProjection[2].z) * 0.5;
    // Bound the light-space slope bias; screen derivatives jump across geometry edges.
    return depthPerTexel * (SHADOW_BIAS_TEXELS + slope * SHADOW_SLOPE_BIAS_TEXELS + wideBias);
}

// Receiver depth at a shadow map position, following the slope of a flat receiver (depth per UV). It only moves
// toward the light, so taps past the edge of the face do not pick up false shadows from the surface behind it.
float getReceiverDepth(vec3 shadowPos, vec2 uv, float bias, vec2 gradient) {
    return shadowPos.z - bias + min(dot(gradient, uv - shadowPos.xy), 0.0);
}

float sampleShadowMap(vec3 shadowPos, vec2 offset, float bias, vec2 gradient) {
    vec2 sampleUv = shadowPos.xy + offset * SHADOW_TEXEL_SIZE;
    vec2 texelPos = sampleUv / SHADOW_TEXEL_SIZE - 0.5;
    vec2 fraction = fract(texelPos);
    vec2 baseUv = (floor(texelPos) + 0.5) * SHADOW_TEXEL_SIZE;
    vec2 minUv = vec2(SHADOW_TEXEL_SIZE * 0.5);
    vec2 maxUv = vec2(1.0) - minUv;
    vec2 stepX = vec2(SHADOW_TEXEL_SIZE, 0.0);
    vec2 stepY = vec2(0.0, SHADOW_TEXEL_SIZE);
    // Compare nearest depths first, then interpolate visibility, never raw depth.
    float s00 = step(getReceiverDepth(shadowPos, baseUv, bias, gradient), texture2D(shadowtex0, clamp(baseUv, minUv, maxUv)).r);
    float s10 = step(getReceiverDepth(shadowPos, baseUv + stepX, bias, gradient), texture2D(shadowtex0, clamp(baseUv + stepX, minUv, maxUv)).r);
    float s01 = step(getReceiverDepth(shadowPos, baseUv + stepY, bias, gradient), texture2D(shadowtex0, clamp(baseUv + stepY, minUv, maxUv)).r);
    float s11 = step(getReceiverDepth(shadowPos, baseUv + stepX + stepY, bias, gradient), texture2D(shadowtex0, clamp(baseUv + stepX + stepY, minUv, maxUv)).r);
    return mix(mix(s00, s10, fraction.x), mix(s01, s11, fraction.x), fraction.y);
}


float shadowHash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

vec2 rotateShadowOffset(vec2 offset, float angle) {
    float s = sin(angle);
    float c = cos(angle);
    return vec2(offset.x * c - offset.y * s, offset.x * s + offset.y * c);
}

vec2 getPoissonShadowOffset(int index) {
    if (index == 0) return vec2(-0.326, -0.406);
    if (index == 1) return vec2(-0.840, -0.074);
    if (index == 2) return vec2(-0.696,  0.457);
    if (index == 3) return vec2(-0.203,  0.621);
    if (index == 4) return vec2( 0.962, -0.195);
    if (index == 5) return vec2( 0.473, -0.480);
    if (index == 6) return vec2( 0.519,  0.767);
    return vec2( 0.185, -0.893);
}

float samplePoissonShadow(vec3 shadowPos, float bias, vec2 gradient, float radius, int sampleCount) {
    float angle = 0.0; // Fixed kernel keeps PCF stable while the camera moves.
    float visibility = sampleShadowMap(shadowPos, vec2(0.0), bias, gradient) * 1.35;
    float weightSum = 1.35;

    for (int i = 0; i < 8; i++) {
        if (i < sampleCount) {
            vec2 offset = rotateShadowOffset(getPoissonShadowOffset(i), angle) * radius;
            float weight = mix(1.08, 0.78, float(i) / 7.0);
            visibility += sampleShadowMap(shadowPos, offset, bias, gradient) * weight;
            weightSum += weight;
        }
    }

    return visibility / weightSum;
}


float findAverageBlockerDepth(vec3 shadowPos, float bias, vec2 gradient, float searchRadius) {
    float angle = 0.0; // Fixed blocker kernel avoids PCSS crawling during movement.
    float blockerSum = 0.0;
    float blockerCount = 0.0;

    for (int i = 0; i < PCSS_BLOCKER_SAMPLES; i++) {
        vec2 offset = rotateShadowOffset(getPoissonShadowOffset(i), angle) * searchRadius;
        vec2 sampleUv = shadowPos.xy + offset * SHADOW_TEXEL_SIZE;
        if (sampleUv.x > 0.001 && sampleUv.x < 0.999 && sampleUv.y > 0.001 && sampleUv.y < 0.999) {
            float blockerDepth = texture2D(shadowtex0, sampleUv).r;
            if (blockerDepth < getReceiverDepth(shadowPos, sampleUv, bias, gradient)) {
                blockerSum += blockerDepth;
                blockerCount += 1.0;
            }
        }
    }

    if (blockerCount < 0.5) return -1.0;
    return blockerSum / blockerCount;
}

float getPCSSPenumbraRadius(float receiverDepth, float blockerDepth) {
    float depthDelta = max(receiverDepth - blockerDepth, 0.0);
    return clamp(depthDelta * PCSS_LIGHT_SIZE, PCSS_MIN_RADIUS, PCSS_MAX_RADIUS);
}

float getShadowStableFilterRadius(float dynamicRadius) {
    // Penumbra follows light-space blocker separation, not player distance.
    return mix(SHADOW_STABLE_PCF_RADIUS, dynamicRadius, 0.82);
}

float samplePCSSShadow(vec3 shadowPos, float bias, vec2 gradient) {
    float searchRadius = SHADOW_STABLE_PCSS_SEARCH_RADIUS;
    float blockerDepth = findAverageBlockerDepth(shadowPos, bias, gradient, searchRadius);

    if (blockerDepth < 0.0) {
        return samplePoissonShadow(shadowPos, bias, gradient, SHADOW_STABLE_PCF_RADIUS, SHADOW_PCF_SAMPLES);
    }

    float penumbraRadius = getPCSSPenumbraRadius(shadowPos.z, blockerDepth);
    float filterRadius = getShadowStableFilterRadius(penumbraRadius);

    return samplePoissonShadow(shadowPos, bias, gradient, filterRadius, PCSS_FILTER_SAMPLES);
}

float getShadowEdgeFade(vec3 shadowPos) {
    float edgeDist = min(min(shadowPos.x, 1.0 - shadowPos.x), min(shadowPos.y, 1.0 - shadowPos.y));
    return smoothstep(0.0, SHADOW_EDGE_FADE, edgeDist);
}

// Circular fade around the player, so the shadow range ends softly instead of as a square.
float getShadowDistanceFade(vec3 playerPos) {
    float range = getEffectiveShadowDistance(far);
    return 1.0 - smoothstep(range * SHADOW_FADE_START, range * SHADOW_FADE_END, length(playerPos));
}

// Projects a light-view position into the distorted shadow map; returns the texel scale in w.
vec4 projectShadowView(vec3 lightViewPos) {
    vec4 shadowClip = shadowProjection * vec4(lightViewPos, 1.0);
    vec3 shadowPos = shadowClip.xyz / shadowClip.w;
    shadowPos.xy *= getShadowRangeScale(far);
    float texelScale = getShadowDistortionTexelScale(shadowPos.xy);
    shadowPos.xy = distortShadowClip(shadowPos.xy);
    return vec4(shadowPos * 0.5 + 0.5, texelScale);
}

vec4 getShadowSamplePosition(vec3 playerPos) {
    return projectShadowView((shadowModelView * vec4(playerPos, 1.0)).xyz);
}

// Shadow map position in xyz and its depth bias in w; gradient is the depth slope per UV of the receiver.
// Sunlit block faces compare every texel with the face's own depth there. Unlike a large bias, that neither leaves
// stripes at grazing angles nor cuts the shadows of low objects short.
vec4 getShadowReceiver(vec3 playerPos, vec3 worldNormal, float normalMask, float filterRadius, float fallbackBiasScale, out vec2 gradient) {
    gradient = vec2(0.0);
    vec4 shadowSample = getShadowSamplePosition(playerPos);
    vec3 axis = abs(worldNormal);
    float noL = dot(worldNormal, getShadowLightDirection());
    float texelWorldSize = getShadowTexelWorldSize(shadowSample.w);
    // Walls about parallel to the light: look just outside the wall, clear of every filter tap that could hit it.
    if (normalMask > 0.5 && noL < SHADOW_PARALLEL_MIN_NOL && noL > -SHADOW_GRAZING_BACK && max(axis.x, axis.z) > SHADOW_SOLID_FACE_MIN) {
        shadowSample = getShadowSamplePosition(playerPos + worldNormal * texelWorldSize * (filterRadius + 1.5));
        return vec4(shadowSample.xyz, texelWorldSize * abs(shadowProjection[2].z) * 0.5);
    }
    if (normalMask < 0.5 || noL <= 0.0 || max(axis.x, max(axis.y, axis.z)) < SHADOW_SOLID_FACE_MIN) {
        return vec4(shadowSample.xyz, getShadowBias(worldNormal, normalMask, shadowSample.w, filterRadius) * fallbackBiasScale);
    }
    float offsetTexels = SHADOW_NORMAL_OFFSET_TEXELS * sqrt(max(1.0 - noL * noL, 0.0));
    vec3 lightViewPos = (shadowModelView * vec4(playerPos + worldNormal * texelWorldSize * offsetTexels, 1.0)).xyz;
    vec3 lightViewNormal = (shadowModelView * vec4(worldNormal, 0.0)).xyz;
    shadowSample = projectShadowView(lightViewPos);

    // One-texel steps along the face, solved for depth change per shadow map UV.
    vec2 facing = -lightViewNormal.xy / max(lightViewNormal.z, SHADOW_GRADIENT_MIN_NOL);
    vec3 deltaX = projectShadowView(lightViewPos + vec3(1.0, 0.0, facing.x) * texelWorldSize).xyz - shadowSample.xyz;
    vec3 deltaY = projectShadowView(lightViewPos + vec3(0.0, 1.0, facing.y) * texelWorldSize).xyz - shadowSample.xyz;
    float determinant = deltaX.x * deltaY.y - deltaX.y * deltaY.x;
    if (abs(determinant) > 1e-14) {
        gradient = vec2(deltaX.z * deltaY.y - deltaY.z * deltaX.y, deltaY.z * deltaX.x - deltaX.z * deltaY.x) / determinant;
    }
    float depthPerTexel = texelWorldSize * abs(shadowProjection[2].z) * 0.5;
    return vec4(shadowSample.xyz, depthPerTexel * SHADOW_OFFSET_BIAS_TEXELS);
}

// Sunlight left on walls nearly parallel to the light. It passes through the same value from both sides, so walls
// dim and darken smoothly while the sun crosses their plane.
float getGrazingWallLight(vec3 worldNormal, float normalMask) {
    vec3 axis = abs(worldNormal);
    if (normalMask < 0.5 || max(axis.x, axis.z) < SHADOW_SOLID_FACE_MIN) return 1.0;
    float noL = dot(worldNormal, getShadowLightDirection());
    if (noL >= 0.0) return mix(SHADOW_GRAZING_LIGHT, 1.0, smoothstep(0.0, SHADOW_GRAZING_FADE, noL));
    // Dark at SHADOW_GRAZING_BACK, where the lookup changes; past it the shadow map alone decides again.
    return max(SHADOW_GRAZING_LIGHT * (1.0 - smoothstep(0.0, SHADOW_GRAZING_BACK, -noL)),
               smoothstep(SHADOW_GRAZING_BACK, SHADOW_GRAZING_FADE, -noL));
}

float getShadowVisibility(
    vec3 worldPos,
    float viewDistance,
    float farPlane,
    float sceneMask,
    vec3 worldNormal,
    float normalMask,
    float rainStrength
) {
    if (sceneMask < 0.5) return 1.0;
    float lightFade = getShadowLightFade();
    if (lightFade <= 0.0) return 1.0;
    float distanceFade = getShadowDistanceFade(worldPos);
    if (distanceFade <= 0.0) return 1.0;

#if SHADOW_MODE == 1
    float filterRadius = SHADOW_STABLE_PCF_RADIUS;
#else
    float filterRadius = getSoftShadowRadius(getShadowSamplePosition(worldPos).w);
#endif
    vec2 gradient;
    vec4 receiver = getShadowReceiver(worldPos, worldNormal, normalMask, filterRadius, 1.0, gradient);
    vec3 shadowPos = receiver.xyz;
    float bias = receiver.w;

    if (shadowPos.x <= 0.0 || shadowPos.x >= 1.0 ||
        shadowPos.y <= 0.0 || shadowPos.y >= 1.0 ||
        shadowPos.z <= 0.0 || shadowPos.z >= 1.0) {
        return 1.0;
    }

    float visibility = 1.0;
#if SHADOW_MODE == 1
    visibility = samplePCSSShadow(shadowPos, bias, gradient);
#else
    visibility = samplePoissonShadow(shadowPos, bias, gradient, filterRadius, SHADOW_PCF_SAMPLES);
#endif

    visibility *= getGrazingWallLight(worldNormal, normalMask);

    float edgeFade = getShadowEdgeFade(shadowPos);
    float weatherFade = 1.0 - clamp(rainStrength, 0.0, 1.0) * 0.55;
    float shadowStrength = edgeFade * distanceFade * weatherFade * lightFade;

    return mix(1.0, visibility, shadowStrength);
}

float getRainExposure(
    vec3 worldPos,
    float viewDistance,
    float farPlane,
    float sceneMask,
    vec3 worldNormal,
    float normalMask
) {
    if (sceneMask < 0.5) return 1.0;

    vec2 gradient;
    vec4 receiver = getShadowReceiver(worldPos, worldNormal, normalMask, SHADOW_POISSON_NEAR_RADIUS, 1.35, gradient);
    vec3 shadowPos = receiver.xyz;

    if (shadowPos.x <= 0.0 || shadowPos.x >= 1.0 ||
        shadowPos.y <= 0.0 || shadowPos.y >= 1.0 ||
        shadowPos.z <= 0.0 || shadowPos.z >= 1.0) {
        return 1.0;
    }

    float visibility = samplePoissonShadow(shadowPos, receiver.w, gradient, SHADOW_POISSON_NEAR_RADIUS, 5);

    float distanceFade = (1.0 - smoothstep(farPlane * 0.62, farPlane, viewDistance)) * getShadowDistanceFade(worldPos);
    float edgeFade = getShadowEdgeFade(shadowPos);
    float exposure = smoothstep(0.18, 0.82, visibility);

    return mix(1.0, clamp(exposure, RAIN_EXPOSURE_MIN, 1.0), distanceFade * edgeFade);
}

vec3 getStableShadowSkyDirection() {
    return normalize(mix(vec3(0.0, 1.0, 0.0), getShadowLightDirection(), 0.85));
}

vec3 getSkyShadowTint(vec3 worldDir, int worldTime, float rainStrength) {
    vec3 skyColor = getSkyColor(worldDir, worldTime, rainStrength);
    float skyLuma = max(dot(skyColor, vec3(0.2126, 0.7152, 0.0722)), 1e-4);
    vec3 normalizedSky = skyColor / skyLuma;

    float dayMask = skyDayMask(worldTime);
    float nightMask = 1.0 - dayMask;
    float twilight = skyTwilightMask(worldTime);
    float rain = clamp(rainStrength, 0.0, 1.0);

    vec3 dayTint = vec3(0.56, 0.64, 0.78);
    vec3 nightTint = vec3(0.46, 0.52, 0.70);
    vec3 twilightTint = vec3(0.78, 0.65, 0.58);
    vec3 weatherTint = vec3(0.56, 0.61, 0.70);

    vec3 timeTint = mix(nightTint, dayTint, dayMask);
    timeTint = mix(timeTint, twilightTint, twilight * 0.42);
    timeTint = mix(timeTint, weatherTint, rain * 0.45);

    vec3 skyTint = clamp(normalizedSky * 0.52, vec3(0.44), vec3(0.98));
    vec3 tint = mix(timeTint, skyTint, 0.24 + rain * 0.08 + nightMask * 0.06);

    return clamp(tint, vec3(0.40), vec3(0.98));
}

vec3 getMaterialShadowTint(
    vec3 baseTint,
    float terrainWetMask,
    float terrainWallMask,
    float lavaMask,
    float waterMask,
    vec3 worldNormal,
    float normalMask,
    int worldTime,
    float rainStrength
) {
    float wetSurface = clamp(max(terrainWetMask, terrainWallMask * 0.55), 0.0, 1.0);
    float water = clamp(waterMask, 0.0, 1.0);
    float lava = clamp(lavaMask, 0.0, 1.0);
    float dayMask = skyDayMask(worldTime);
    float rain = clamp(rainStrength, 0.0, 1.0);

    vec3 wetTint = mix(baseTint, vec3(0.58, 0.68, 0.90), 0.24 + rain * 0.18);
    vec3 waterTint = mix(baseTint, vec3(0.50, 0.66, 0.86), 0.34);
    vec3 lavaTint = mix(baseTint, vec3(0.92, 0.62, 0.42), 0.42);

    float upward = smoothstep(0.25, 0.92, normalize(worldNormal).y) * normalMask;
    vec3 tint = mix(baseTint, wetTint, wetSurface * (0.65 + upward * 0.25));
    tint = mix(tint, waterTint, water * 0.70);
    tint = mix(tint, lavaTint, lava * (0.26 + dayMask * 0.10));
    return clamp(tint, vec3(0.46), vec3(1.08));
}

float getMaterialShadowStrength(
    float sceneMask,
    float terrainWetMask,
    float terrainWallMask,
    float lavaMask,
    float waterMask,
    vec3 worldNormal,
    float normalMask
) {
    float wetSurface = clamp(max(terrainWetMask, terrainWallMask * 0.48), 0.0, 1.0);
    float water = clamp(waterMask, 0.0, 1.0);
    float lava = clamp(lavaMask, 0.0, 1.0);
    float upward = smoothstep(0.15, 0.88, normalize(worldNormal).y) * normalMask;

    float strength = sceneMask;
    strength *= mix(1.0, 0.88, wetSurface * upward);
    strength *= mix(1.0, 0.64, water);
    strength *= mix(1.0, 0.52, lava);
    return clamp(strength, 0.0, 1.0);
}

vec3 applyShadow(
    vec3 color,
    float visibility,
    float sceneMask,
    int worldTime,
    float rainStrength,
    float terrainWetMask,
    float terrainWallMask,
    float lavaMask,
    float waterMask,
    vec3 worldNormal,
    float normalMask
) {
    float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
    float darkSurfaceProtection = mix(0.48, 1.0, smoothstep(0.035, 0.34, luma));
    float materialStrength = getMaterialShadowStrength(sceneMask, terrainWetMask, terrainWallMask, lavaMask, waterMask, worldNormal, normalMask);
    float shadowAmount = (1.0 - visibility) * SHADOW_DARKNESS * darkSurfaceProtection * materialStrength;
    vec3 stableSkyDir = getStableShadowSkyDirection();
    vec3 shadowTint = getMaterialShadowTint(getSkyShadowTint(stableSkyDir, worldTime, rainStrength), terrainWetMask, terrainWallMask, lavaMask, waterMask, worldNormal, normalMask, worldTime, rainStrength);
    vec3 shadowFactor = mix(vec3(1.0), shadowTint * 0.62, shadowAmount);
    // A power keeps strengths above 1.0 darkening smoothly instead of saturating the blend amount.
    return color * pow(shadowFactor, vec3(SHADOW_STRENGTH));
}
