#version 120

uniform sampler2D texture;
uniform sampler2D lightmap;
uniform sampler2D depthtex1; // opaque scene copied before translucent water
uniform sampler2D colortex6; // opaque scene color copied by deferred
uniform float viewWidth;
uniform float viewHeight;
uniform int isEyeInWater;
uniform float frameTimeCounter;
uniform float rainStrength;
uniform int worldTime;
uniform mat4 gbufferModelView;
uniform mat4 gbufferProjectionInverse;

varying vec2 texCoord;
varying vec2 lmCoord;
varying vec4 glColor;
varying vec3 viewNormal;
varying vec3 viewDir;
varying vec3 worldPos;
varying float isWater;

#include "/lib/sky.glsl"
#include "/lib/water_depth.glsl"
#include "/lib/local_light.glsl"
#include "/lib/water_waves.glsl"

#define WATER_TEXTURE_STRENGTH 0.0 // Vanilla water texture pattern: 0 = smooth surface, 1 = full texture [0.0 0.1 0.25 0.5 0.75 1.0]

/* DRAWBUFFERS:0235 */

const float WATER_FRESNEL_ALPHA_BOOST = 0.06;
const float WATER_TEXTURE_AVERAGE = 0.69;         // mean of the vanilla water texture, so removing the pattern keeps the water color
const float WATER_TEXTURE_MIN_VERTICAL = 0.5;     // waterfalls keep part of the pattern to show the flow
const float WATER_TEXTURE_MIN_UNDERWATER = 0.25;  // keeps the surface recognizable from below

vec3 getOpaqueViewPosition(vec2 uv, float depth) {
    vec4 viewPos = gbufferProjectionInverse * vec4(vec3(uv, depth) * 2.0 - 1.0, 1.0);
    return viewPos.xyz / viewPos.w;
}

void main() {
    vec4 albedo = texture2D(texture, texCoord) * glColor;
    if (albedo.a < 0.05) discard;

    vec2 effectiveLmCoord = getLocalLightmapCoord(lmCoord, viewDir);
    vec3 lightColor = texture2D(lightmap, effectiveLmCoord).rgb;
    vec3 worldBaseNormal = normalize((gbufferModelViewInverse * vec4(normalize(viewNormal), 0.0)).xyz);
    // Only water loses its texture pattern; glass and ice keep theirs.
    if (isWater > 0.5) {
        float verticalFace = smoothstep(0.30, 0.86, 1.0 - abs(worldBaseNormal.y));
        float textureStrength = max(WATER_TEXTURE_STRENGTH, verticalFace * WATER_TEXTURE_MIN_VERTICAL);
        if (isEyeInWater == 1) textureStrength = max(textureStrength, WATER_TEXTURE_MIN_UNDERWATER);
        albedo.rgb = mix(glColor.rgb * WATER_TEXTURE_AVERAGE, albedo.rgb, textureStrength);
    }
    // Only water ripples; glass and ice keep their flat face normal.
    float waveHeight = 0.0;
    vec3 worldWaterNormal = worldBaseNormal;
    if (isWater > 0.5) {
        worldWaterNormal = getWaterSurfaceNormal(worldPos, worldBaseNormal, length(viewDir), frameTimeCounter, rainStrength, waveHeight);
    }
    float ripple = waveHeight * isWater;
    vec3 waterNormal = normalize((gbufferModelView * vec4(worldWaterNormal, 0.0)).xyz);
    float facing = clamp(abs(dot(waterNormal, normalize(-viewDir))), 0.0, 1.0);
    float fresnel = pow(1.0 - facing, 2.0) * isWater;
    vec3 worldDir = normalize((gbufferModelViewInverse * vec4(normalize(viewDir), 0.0)).xyz);
    vec3 reflectionDir = normalize(reflect(worldDir, worldWaterNormal));
    vec3 skyReflection = getSkyWaterReflectionColor(reflectionDir, worldTime, rainStrength);
    vec3 waterTint = getSkyWaterTint(reflectionDir, worldTime, rainStrength);

    vec3 baseColor = albedo.rgb * lightColor;
    vec3 waterColor = mix(baseColor, baseColor * waterTint, 0.34);
    float verticalWater = smoothstep(0.30, 0.86, 1.0 - abs(worldWaterNormal.y)) * isWater;
    waterColor += waterTint * (0.014 + fresnel * 0.022 + ripple * 0.004) * isWater;
    waterColor = mix(waterColor, waterColor * vec3(0.68, 0.78, 0.92), verticalWater * 0.28);
    float aboveWater = float(isEyeInWater == 0);
    waterColor += skyReflection * fresnel * 0.036 * isWater * aboveWater * (1.0 - verticalWater * 0.72);

    vec3 outColor = mix(baseColor, waterColor, isWater);
    float baseAlpha = WATER_FALLBACK_ALPHA;
    if (isWater > 0.5 && isEyeInWater == 0 && verticalWater < 0.5) {
        vec2 screenUv = gl_FragCoord.xy / vec2(viewWidth, viewHeight);
        float columnDepth = getWaterColumnDepth(depthtex1, screenUv, viewDir, gbufferProjectionInverse, gbufferModelViewInverse);
        float depthFactor = getWaterDepthFactor(columnDepth);
        baseAlpha = mix(WATER_SHALLOW_ALPHA, WATER_DEEP_ALPHA, depthFactor);
    }
    float waterAlpha = clamp(baseAlpha + fresnel * WATER_FRESNEL_ALPHA_BOOST, 0.0, 1.0);
    float outAlpha = mix(albedo.a, waterAlpha, isWater);
#if WATER_REFRACTION == 1
    // From above, the eye sees the refracted floor faded per channel along the underwater path plus the
    // water's own color, so the result replaces the scene instead of alpha blending over it.
    if (isWater > 0.5 && isEyeInWater == 0) {
        vec2 screenUv = gl_FragCoord.xy / vec2(viewWidth, viewHeight);
        float surfaceColumn = getWaterColumnDepth(depthtex1, screenUv, viewDir, gbufferProjectionInverse, gbufferModelViewInverse);
        // Shallow edges barely bend the floor; distortion grows with depth and shrinks with distance.
        vec2 rippleTilt = (waterNormal - normalize(viewNormal)).xy;
        float depthScale = clamp(surfaceColumn / WATER_REFRACTION_DEPTH_FULL, 0.0, 1.0);
        vec2 refractUv = screenUv + rippleTilt * WATER_REFRACTION_UV_SCALE * WATER_REFRACTION_STRENGTH * depthScale / (1.0 + length(viewDir) / 16.0);
        refractUv = clamp(refractUv, vec2(0.001), vec2(0.999));
        float floorDepth = texture2D(depthtex1, refractUv).r;
        vec3 floorViewPos = getOpaqueViewPosition(refractUv, floorDepth);
        // An offset that lands on something in front of the water (banks, mobs) falls back to the unrefracted floor.
        if (floorViewPos.z > viewDir.z - 0.01) {
            refractUv = screenUv;
            floorDepth = texture2D(depthtex1, refractUv).r;
            floorViewPos = getOpaqueViewPosition(refractUv, floorDepth);
        }
        float pathLength = floorDepth >= 1.0 ? WATER_MISSING_FLOOR_PATH : distance(floorViewPos, viewDir);
        float surfaceOpacity = WATER_SURFACE_MIN_OPACITY + fresnel * WATER_FRESNEL_ALPHA_BOOST;
        vec3 transmittance = exp(-getWaterAbsorption(glColor.rgb) * pathLength) * (1.0 - surfaceOpacity);
        vec3 floorColor = texture2D(colortex6, refractUv).rgb;
        outColor = floorColor * transmittance + waterColor * (1.0 - transmittance);
        outAlpha = 1.0;
    }
#endif

    gl_FragData[0] = vec4(outColor, outAlpha);

    // colortex2 material masks: R = wet floor, G = wall, B = lava, A = water.
    // Alpha doubles as the blend weight: 1 replaces the opaque data, 0 keeps it (see shaders.properties).
    float waterOwner = step(0.5, isWater);
    gl_FragData[1] = vec4(0.0, 0.0, 0.0, waterOwner);

    vec3 encodedNormal = normalize(worldWaterNormal) * 0.5 + 0.5;
    gl_FragData[2] = vec4(encodedNormal, waterOwner);
    vec3 localLight = albedo.rgb * getLocalBlockLight(effectiveLmCoord);
    localLight *= mix(vec3(1.0), waterTint, 0.34 * isWater);
    localLight *= mix(vec3(1.0), vec3(0.68, 0.78, 0.92), verticalWater * 0.28);
    // Blend local color with the same opacity as the scene; only attenuate the flame marker.
    gl_FragData[3] = vec4(min(localLight, outColor), outAlpha);
}
