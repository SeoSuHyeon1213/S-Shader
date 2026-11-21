#version 120

uniform sampler2D texture;
uniform sampler2D lightmap;
uniform sampler2D depthtex1; // opaque scene copied before translucent water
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

/* DRAWBUFFERS:0235 */

const float WATER_FRESNEL_ALPHA_BOOST = 0.06;

float getWaterSpecular(vec3 normal, float ripple) {
    vec3 viewDir = vec3(0.0, 0.0, 1.0);
    vec3 lightDir = normalize(vec3(-0.25, 0.35, 0.90));
    vec3 halfDir = normalize(viewDir + lightDir);
    float spec = pow(max(dot(normal, halfDir), 0.0), 48.0);
    return spec * (0.55 + ripple * 0.25);
}

void main() {
    vec4 albedo = texture2D(texture, texCoord) * glColor;
    if (albedo.a < 0.05) discard;

    vec2 effectiveLmCoord = getLocalLightmapCoord(lmCoord, viewDir);
    vec3 lightColor = texture2D(lightmap, effectiveLmCoord).rgb;
    vec3 worldBaseNormal = normalize((gbufferModelViewInverse * vec4(normalize(viewNormal), 0.0)).xyz);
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
    float specular = getWaterSpecular(waterNormal, ripple) * isWater;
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
    waterColor += skyReflection * (fresnel * 0.036 + specular * 0.026) * isWater * aboveWater * (1.0 - verticalWater * 0.72);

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
