#version 120

varying vec2 texCoord;

uniform sampler2D colortex0; // composited scene color
uniform sampler2D colortex1; // blurred bloom buffer (from composite)
uniform sampler2D colortex2; // terrain wet/wall/lava/water masks
uniform sampler2D colortex3; // encoded world normals
uniform sampler2D colortex5; // preserved local block light / flame / hand marker
uniform sampler2D depthtex0; // scene depth
uniform sampler2D depthtex1; // opaque bottom behind translucent water
uniform sampler2D shadowtex0; // sun/moon shadow map

uniform float near;
uniform float far;
uniform float viewWidth;
uniform float viewHeight;
uniform float rainStrength;
uniform float frameTimeCounter;
uniform float sunAngle;
uniform int worldTime;
uniform int isEyeInWater;
uniform ivec2 eyeBrightnessSmooth;
uniform vec3 fogColor; // vanilla fog color; underwater it is the biome water fog color
uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform mat4 shadowModelView;
uniform mat4 shadowProjection;

#include "/lib/color.glsl"
#include "/lib/fog.glsl"
#include "/lib/sky.glsl"
#include "/lib/shadows.glsl"
#include "/lib/contact_shadows.glsl"
#include "/lib/lighting.glsl"
#include "/lib/water_depth.glsl"
#include "/lib/wet.glsl"
#include "/lib/ssr.glsl"
#include "/lib/sharpen.glsl"

// ---- Color Grading ----
#define EXPOSURE -0.25 // Exposure (EV stops) [-3.0 -2.5 -2.0 -1.75 -1.5 -1.25 -1.0 -0.75 -0.5 -0.25 0.0 0.25 0.5 0.75 1.0 1.25 1.5 1.75 2.0 2.5 3.0]
#define CONTRAST 1.05 // Contrast [0.5 0.6 0.7 0.75 0.8 0.85 0.88 0.9 0.95 1.0 1.05 1.1 1.15 1.2 1.25 1.3 1.4 1.5 1.6 1.8 2.0]
#define SATURATION 1.0 // Saturation [0.0 0.25 0.5 0.6 0.7 0.72 0.8 0.9 0.936 1.0 1.1 1.2 1.3 1.4 1.5 1.75 2.0]
#define SHARPNESS 0.0 // Scene texture sharpening [0.0 0.1 0.2 0.3 0.4 0.5 0.65 0.8 1.0 1.25 1.5 1.75 2.0 2.5 3.0]
const vec3  COLOR_TINT = vec3(1.03, 1.015, 0.99); // soft pastel warmth
// Scene level that tonemaps to full white; above 1.0 so bloom and emission keep some highlight roll-off.
const float TONEMAP_WHITE_INPUT = 1.25;

// ---- Vignette ----
const float VIGNETTE_INNER = 0.4;
#define VIGNETTE_OUTER 1.1 // Vignette size, smaller = stronger [0.45 0.5 0.6 0.7 0.8 0.9 1.0 1.1 1.2 1.3 1.4 1.5 1.75 2.0 2.5 3.0]
const float VIGNETTE_MIN   = 0.6; // never fully black at the edges

// ---- Fog ----
#define FOG_START 0.6 // Fog start, as a fraction of render distance [0.0 0.1 0.2 0.3 0.4 0.5 0.6 0.7 0.8 0.9 1.0]
#define FOG_DENSITY 3.0 // Fog falloff sharpness near the render distance edge [0.0 0.5 1.0 2.0 3.0 4.0 5.0 6.0 7.0 8.0 10.0 12.0 16.0 20.0]
const float RAIN_FOG_PULL = 0.3; // How much rain pulls the fog start closer (fraction of FOG_START)
const float FOG_AMBIENT_PULL = 0.55; // Let night fog follow the darkened scene more closely
const float HORIZON_FOG_PULL = 0.10; // Blends distant terrain into the shared sky horizon curve
#define AERIAL_FOG_STRENGTH 0.45 // Distance haze that softens terrain beyond the shadow range [0.0 0.15 0.3 0.45 0.6 0.8 1.0 1.25 1.5 2.0]
const float AERIAL_FOG_START = 0.4; // Haze start, as a fraction of the effective shadow distance
const float AERIAL_FOG_RANGE = 2.0; // Haze build-up length, as a multiple of the effective shadow distance

// ---- Bloom ----
#define BLOOM_INTENSITY 0.16 // Bloom strength [0.0 0.05 0.1 0.15 0.16 0.2 0.25 0.3 0.35 0.4 0.45 0.5 0.6 0.7 0.8 0.9 1.0 1.25 1.5 1.75 2.0 2.5 3.0 4.0 5.0]
#define LAVA_EMISSION_INTENSITY 1.0 // Lava emission strength [0.0 0.25 0.5 0.75 1.0 1.25 1.5 2.0 2.5 3.0 4.0]

// ---- Contact Shadows ----
#define CONTACT_SHADOW_INTENSITY 0.65 // Near-field screen-space contact shadow strength [0.0 0.08 0.16 0.24 0.32 0.4 0.5 0.65 0.8 1.0 1.25 1.5]

// ---- Lighting ----
#define LIGHTING_STRENGTH 0.5 // Mood lighting strength [0.0 0.1 0.2 0.3 0.4 0.5 0.6 0.7 0.8 0.9 1.0 1.25 1.5 2.0]
#define DAY_LIGHT_STRENGTH 1.0 // Daylight strength [0.2 0.4 0.5 0.6 0.7 0.8 0.9 1.0 1.1 1.2 1.3 1.4 1.6 1.8 2.0]
#define NIGHT_LIGHT_STRENGTH 1.0 // Moonlight/night readability strength [0.0 0.25 0.5 0.6 0.7 0.8 0.9 1.0 1.1 1.2 1.3 1.5 1.75 2.0 2.5 3.0]
#define SUNSET_GLOW_STRENGTH 1.0 // Sunrise/sunset warm glow strength [0.0 0.25 0.5 0.75 1.0 1.25 1.5 1.75 2.0 2.5 3.0]

// ---- Rain / Wet Surfaces ----
#define RAIN_REFLECTION_INTENSITY 0.5 // Wet terrain reflection strength [0.0 0.15 0.3 0.45 0.5 0.6 0.75 0.9 1.0 1.25 1.5 2.0]
#define WATER_REFLECTION_INTENSITY 0.6 // Water reflection strength [0.0 0.1 0.2 0.3 0.4 0.5 0.6 0.7 0.8 0.85 0.9 1.0 1.25 1.5 2.0]
#define WATER_REFLECTION_MODE 1 // Water reflection mode: 0 = stable sky/planar, 1 = SSR [0 1]
const float WATER_SUN_GLINT_SHARPNESS = 900.0; // narrow lobe so ripples break it into sparkles
const float WATER_SUN_GLINT_STRENGTH = 2.2;

// ---- Stability / Debug Toggles ----
#define ENABLE_CONTACT_SHADOWS 0 // Screen-space contact shadows, off by default for movement-stable shadows [0 1]
#define ENABLE_NORMAL_FORM_LIGHTING 1 // Normal based terrain form lighting [0 1]
#define ENABLE_WET_GROUND_LAYER 1 // Wet darkening/sheen layer for rainy floors [0 1]
#define ENABLE_WET_SCREEN_REFLECTIONS 1 // Rain puddle screen-space reflection layer [0 1]
#define ENABLE_WET_SPECULAR 1 // Wet BRDF highlights [0 1]
#define ENABLE_WATER_SURFACE 1 // Water fresnel/flow surface shading [0 1]
vec3 getViewPosition(vec2 uv, float depth) {
    vec4 clipPos = vec4(uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
    vec4 viewPos = gbufferProjectionInverse * clipPos;
    return viewPos.xyz / viewPos.w;
}

vec3 getWorldPosition(vec3 viewPos) {
    return (gbufferModelViewInverse * vec4(viewPos, 1.0)).xyz;
}

vec3 getWorldDirection(vec3 viewPos) {
    return normalize((gbufferModelViewInverse * vec4(normalize(viewPos), 0.0)).xyz);
}

// Sun or moon mirrored in the rippled water, from the real light direction and blocked by cast shadows.
vec3 getWaterSunGlint(vec3 worldNormal, vec3 worldDir, float shadowVisibility, float rainStrength) {
    vec3 reflected = reflect(worldDir, normalize(worldNormal));
    float glint = pow(max(dot(reflected, getShadowLightDirection()), 0.0), WATER_SUN_GLINT_SHARPNESS);
    vec3 lightColor = sunAngle < 0.5 ? getSunColor(getDayMask(worldTime)) : MOON_LIGHT_COLOR;
    float weatherFade = 1.0 - clamp(rainStrength, 0.0, 1.0) * 0.85;
    return lightColor * glint * WATER_SUN_GLINT_STRENGTH * getShadowLightFade() * weatherFade * clamp(shadowVisibility, 0.0, 1.0);
}
void main() {
    vec4 sceneSample = texture2D(colortex0, texCoord);
    sceneSample.rgb = sharpenScene(colortex0, texCoord, sceneSample.rgb, vec2(viewWidth, viewHeight), SHARPNESS);
    vec3 color = sceneSample.rgb;
    vec4 terrainSurfaceMasks = texture2D(colortex2, texCoord);
    vec4 normalSample = texture2D(colortex3, texCoord);
    vec4 localLightSample = texture2D(colortex5, texCoord);
    vec3 localLight = min(color, max(localLightSample.rgb, vec3(0.0)));
    color -= localLight;
    // Keep the torch texture's emissive head unchanged; tint only reflected local light.
    localLight = mix(matchTorchColor(localLight), localLight, clamp(localLightSample.a, 0.0, 1.0));
    float terrainWetMask = terrainSurfaceMasks.r;
    float terrainWallMask = terrainSurfaceMasks.g;
    float lavaMask = terrainSurfaceMasks.b; // written by gbuffers_terrain via block.properties
    float waterMask = terrainSurfaceMasks.a; // written by gbuffers_water
    vec3 worldNormal = normalize(normalSample.rgb * 2.0 - 1.0);
    float normalMask = normalSample.a * sceneSample.a;

    // Bloom (blurred bright-pass from composite)
    color += texture2D(colortex1, texCoord).rgb * BLOOM_INTENSITY;

    // Depth (used by both mood lighting and fog)
    float depth = texture2D(depthtex0, texCoord).r;
    float dist = linearizeDepth(depth, near, far);
    vec3 viewPos = getViewPosition(texCoord, depth);
    vec3 worldPos = getWorldPosition(viewPos);
    vec3 worldDir = getWorldDirection(viewPos);
    // Terrain seen through stained glass or ice keeps its masks, so look up its shadow on that terrain, not on the glass.
    float opaqueDepth = texture2D(depthtex1, texCoord).r;
    vec3 receiverWorldPos = worldPos;
    if (waterMask < 0.001 && opaqueDepth > depth && opaqueDepth < 1.0) {
        receiverWorldPos = getWorldPosition(getViewPosition(texCoord, opaqueDepth));
    }
    float waterDepthFactor = 0.0;
    float waterReflectionIntensity = WATER_REFLECTION_INTENSITY;
    float verticalWaterMask = smoothstep(0.30, 0.86, 1.0 - abs(worldNormal.y));
    if (waterMask > 0.001 && isEyeInWater == 0 && verticalWaterMask < 0.5) {
        float waterColumnDepth = getWaterColumnDepth(depthtex1, texCoord, viewPos, gbufferProjectionInverse, gbufferModelViewInverse);
        waterDepthFactor = getWaterDepthFactor(waterColumnDepth);
        waterReflectionIntensity = clamp(WATER_REFLECTION_INTENSITY * getWaterReflectionScale(waterDepthFactor), 0.0, 2.0);
    }
    // From below, the surface shows refraction or internal reflection, not a sky mirror.
    if (isEyeInWater == 1) waterReflectionIntensity = 0.0;
    vec3 skyReflectionColor = getSkyWaterReflectionColor(worldDir, worldTime, rainStrength);
    vec3 waterReflectionDir = normalize(reflect(worldDir, worldNormal));
    vec3 waterReflectionColor = getSkyWaterReflectionColor(waterReflectionDir, worldTime, rainStrength);
    float sceneMask = 1.0 - step(1.0, depth);
    // Material response is not receiver opacity: even low-wetness terrain receives shadows.
    float terrainReceiverMask = step(0.001, max(max(terrainWetMask, terrainWallMask), max(lavaMask, waterMask)));
    float terrainSceneMask = sceneMask * terrainReceiverMask;
    float shadowVisibility = getShadowVisibility(receiverWorldPos, dist, far, terrainSceneMask, worldNormal, normalMask, rainStrength);
    // Shallow water seen from above shows its floor, so blend in the floor's cast shadows (seagrass, kelp, banks) by water clarity.
    if (waterMask > 0.001 && isEyeInWater == 0 && verticalWaterMask < 0.5 && opaqueDepth < 1.0 && waterDepthFactor < 1.0) {
        vec3 floorWorldPos = getWorldPosition(getViewPosition(texCoord, opaqueDepth));
        float floorVisibility = getShadowVisibility(floorWorldPos, dist, far, terrainSceneMask, worldNormal, normalMask, rainStrength);
        shadowVisibility = mix(shadowVisibility, floorVisibility, 1.0 - waterDepthFactor);
    }
    float rainExposure = 1.0;
    if (rainStrength > 0.001) {
        rainExposure = getRainExposure(receiverWorldPos, dist, far, terrainSceneMask, worldNormal, normalMask);
    }
    float surfaceRainStrength = rainStrength * rainExposure;
    color = applyShadow(color, shadowVisibility, terrainSceneMask, worldTime, rainStrength, terrainWetMask, terrainWallMask, lavaMask, waterMask, worldNormal, normalMask);
#if ENABLE_CONTACT_SHADOWS == 1
    color = applyContactShadow(color, depthtex0, texCoord, depth, viewPos, terrainSceneMask, gbufferProjectionInverse, dist, worldDir, worldTime, rainStrength, CONTACT_SHADOW_INTENSITY);
#endif
#if ENABLE_NORMAL_FORM_LIGHTING == 1
    color = applyTerrainFormLighting(color, worldDir, terrainSceneMask, terrainWetMask, terrainWallMask, shadowVisibility, worldNormal, normalMask, worldTime, rainStrength);
#endif

    // Mood lighting
    color = applyMoodLighting(color, localLight, sceneMask, LIGHTING_STRENGTH, rainStrength, worldTime, shadowVisibility, DAY_LIGHT_STRENGTH, NIGHT_LIGHT_STRENGTH, SUNSET_GLOW_STRENGTH);

    // Darken rain-exposed textures before adding wet highlights and reflections.
    color = applyRainTextureDarkening(color, depth, sceneMask, terrainWetMask, terrainWallMask, surfaceRainStrength);
    color = applyGlobalWetHighlight(color, terrainSceneMask, surfaceRainStrength, RAIN_REFLECTION_INTENSITY);
#if ENABLE_WET_GROUND_LAYER == 1
    color = applyWetGroundLayer(color, texCoord, worldDir, depth, sceneMask, terrainWetMask, terrainWallMask, skyReflectionColor, surfaceRainStrength, frameTimeCounter, RAIN_REFLECTION_INTENSITY);
#endif
#if ENABLE_WET_SCREEN_REFLECTIONS == 0
    color = applyFakeWetReflection(color, texCoord, depth, sceneMask, terrainWetMask, terrainWallMask, surfaceRainStrength, frameTimeCounter, RAIN_REFLECTION_INTENSITY);
#endif
#if ENABLE_WET_SCREEN_REFLECTIONS == 1
    color = applyWetTerrainScreenReflection(color, colortex0, texCoord, worldDir, depth, sceneMask, terrainWetMask, terrainWallMask, skyReflectionColor, surfaceRainStrength, frameTimeCounter, RAIN_REFLECTION_INTENSITY);
#endif
    color = applyWetWallRunoff(color, texCoord, worldDir, depth, sceneMask, terrainWallMask, surfaceRainStrength, frameTimeCounter, RAIN_REFLECTION_INTENSITY);
#if ENABLE_WET_SPECULAR == 1
    color = applyWetSpecularBRDF(color, worldDir, depth, sceneMask, terrainWetMask, terrainWallMask, worldNormal, normalMask, surfaceRainStrength, worldTime, RAIN_REFLECTION_INTENSITY);
#endif
#if ENABLE_WATER_SURFACE == 1
    float stableWaterReflectionIntensity = waterReflectionIntensity;
#if WATER_REFLECTION_MODE == 1
    stableWaterReflectionIntensity = 0.0;
#endif
    color = applyWaterSurface(color, colortex0, texCoord, sceneMask, waterMask, worldNormal, worldDir, dist, waterDepthFactor, waterReflectionColor, surfaceRainStrength, frameTimeCounter, stableWaterReflectionIntensity);
#endif
#if WATER_REFLECTION_MODE == 1
    color = applyWaterSSR(color, colortex0, depthtex0, texCoord, viewPos, waterMask, worldNormal, dist, waterReflectionColor, surfaceRainStrength, frameTimeCounter, gbufferProjection, gbufferProjectionInverse, gbufferModelView, waterReflectionIntensity);
#endif

#if ENABLE_WATER_SURFACE == 1
    if (isEyeInWater == 0) {
        color += getWaterSunGlint(worldNormal, worldDir, shadowVisibility, surfaceRainStrength) * waterMask * sceneMask * (1.0 - verticalWaterMask);
    }
#endif

    color = applyLavaEmission(color, sceneSample.rgb, lavaMask * sceneMask, LAVA_EMISSION_INTENSITY);

    // Fog
    float fogStartRatio = FOG_START * (1.0 - rainStrength * RAIN_FOG_PULL);
    // Underwater the absorption fog below replaces the land fog and haze.
    if (depth < 1.0 && isEyeInWater != 1) {
        float fogFactor = getFogFactor(dist, far, fogStartRatio, FOG_DENSITY);
        float horizonFog = skyHorizonMask(worldDir) * smoothstep(far * 0.35, far, dist);
        float twilightFogSoftening = mix(1.0, 0.58, skyTwilightMask(worldTime));
        fogFactor = clamp(fogFactor + horizonFog * HORIZON_FOG_PULL * twilightFogSoftening * (1.0 + rainStrength * 0.45), 0.0, 1.0);
        // Block-distance haze, tied to the shadow range so terrain past the last cast shadows loses contrast gradually.
        if (isEyeInWater == 0) {
            float hazeRange = getEffectiveShadowDistance(far);
            float hazeDistance = max(dist - hazeRange * AERIAL_FOG_START, 0.0) / (hazeRange * AERIAL_FOG_RANGE);
            float aerialFog = (1.0 - exp(-hazeDistance * 2.0)) * AERIAL_FOG_STRENGTH * (1.0 + rainStrength * 0.35);
            fogFactor = 1.0 - (1.0 - fogFactor) * (1.0 - clamp(aerialFog, 0.0, 1.0));
        }
        fogFactor *= mix(0.68, 1.0, skyDayMask(worldTime));
        float shadowFogMask = (1.0 - clamp(shadowVisibility, 0.0, 1.0)) * sceneMask;
        fogFactor *= mix(1.0, 0.72, shadowFogMask);
        vec3 skyFogColor = getSkyFogColor(worldDir, color, worldTime, rainStrength);
        float shadowAwareFogPull = mix(FOG_AMBIENT_PULL, 0.82, shadowFogMask);
        vec3 ambientFogColor = getAmbientFogColor(skyFogColor, color, shadowAwareFogPull);
        color = applyFog(color, ambientFogColor, fogFactor);
    }

    if (isEyeInWater == 1) {
        // Less sky light at the eye (deeper or under cover) and night both darken the water color.
        float eyeSkyLight = clamp(float(eyeBrightnessSmooth.y) / 240.0, 0.0, 1.0);
        float underwaterLight = mix(0.15, 1.0, skyDayMask(worldTime)) * mix(0.30, 1.0, eyeSkyLight) * (1.0 - rainStrength * 0.3);
        float underwaterDistance = depth < 1.0 ? length(viewPos) : far;
        color = applyUnderwaterFog(color, underwaterDistance, fogColor, underwaterLight);
    }

    // Color grading
    color = adjustExposure(color, EXPOSURE);
    color = colorBalance(color, COLOR_TINT);
    color = adjustContrast(color, CONTRAST);
    color = adjustSaturation(color, SATURATION);
    // Grade the white level like the scene, so exposure and contrast never bring back the old white cap.
    float toneWhite = adjustContrast(adjustExposure(vec3(TONEMAP_WHITE_INPUT), EXPOSURE), CONTRAST).r;
    color = tonemapACES(color, toneWhite);
    color = applyPastelTone(color);

    // Vignette
    float vig = vignette(texCoord, VIGNETTE_INNER, VIGNETTE_OUTER);
    color *= mix(VIGNETTE_MIN, 1.0, vig);

    color = applyDither(color, gl_FragCoord.xy);
    gl_FragColor = vec4(color, 1.0);
}
