#version 120

uniform sampler2D texture;
uniform sampler2D lightmap;

varying vec2 texCoord;
varying vec2 lmCoord;
varying vec4 glColor;
varying vec3 worldNormalOut;
varying vec3 viewPositionOut;

#include "/lib/local_light.glsl"
#include "/lib/held_bloom.glsl"

/* DRAWBUFFERS:0235 */

void main() {
    vec4 textureSample = texture2D(texture, texCoord);
    vec4 albedo = textureSample * glColor;
    if (albedo.a < 0.10) discard;

    vec2 effectiveLmCoord = getLocalLightmapCoord(lmCoord, viewPositionOut);
    // Emissive texels ignore the lightmap and count fully as local light, like installed light sources.
    float heldEmission = getHeldBloomMask(textureSample.rgb);
    vec3 litColor = albedo.rgb * mix(texture2D(lightmap, effectiveLmCoord).rgb, vec3(1.0), heldEmission);
    vec3 localLight = min(albedo.rgb * getLocalBlockLight(effectiveLmCoord), litColor);
    localLight = mix(localLight, litColor, heldEmission);
    albedo.rgb = litColor;

    // Held items and hands must stay opaque in the scene color buffer.
    gl_FragData[0] = vec4(albedo.rgb, 1.0);

    // No terrain material, lava, or water masks for held items/entities.
    gl_FragData[1] = vec4(0.0);

    vec3 encodedNormal = normalize(worldNormalOut) * 0.5 + 0.5;
    gl_FragData[2] = vec4(encodedNormal, 1.0);
    // -1 is non-emissive hand; -2 is a fully emissive item texel.
    gl_FragData[3] = vec4(localLight, -1.0 - heldEmission);
}
