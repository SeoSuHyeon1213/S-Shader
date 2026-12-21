// Low-cost water-only screen-space reflection utilities

const int SSR_STEPS = 24;
const int SSR_BINARY_STEPS = 6;
const float SSR_STEP_SIZE = 0.30;   // first step; later steps grow so the ray reaches ~85 blocks
const float SSR_STEP_GROWTH = 1.18;
const float SSR_THICKNESS = 0.28;   // minimum hit thickness; long steps accept proportionally thicker hits
const float SSR_MAX_DISTANCE = 96.0;
const float SSR_ROUGH_BLUR_RADIUS = 0.0045;
const float SSR_MIN_HIT_HEIGHT = 0.05; // blocks above the water; anything lower is the water surface itself

float getScreenEdgeFade(vec2 uv) {
    vec2 edge = min(uv, 1.0 - uv);
    return smoothstep(0.0, 0.08, min(edge.x, edge.y));
}

vec2 projectViewToScreen(vec3 viewPos, mat4 projection) {
    vec4 clipPos = projection * vec4(viewPos, 1.0);
    vec3 ndc = clipPos.xyz / max(clipPos.w, 0.0001);
    return ndc.xy * 0.5 + 0.5;
}

vec3 reconstructSSRViewPosition(vec2 uv, float depth, mat4 projectionInverse) {
    vec4 clipPos = vec4(uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
    vec4 viewPos = projectionInverse * clipPos;
    return viewPos.xyz / viewPos.w;
}

// Positive: the ray is in front of the scene. Negative: it has passed behind it.
float getSSRDepthDelta(vec3 rayPos, vec2 hitUv, sampler2D depthTexture, mat4 projectionInverse) {
    float sceneDepth = texture2D(depthTexture, hitUv).r;
    if (sceneDepth >= 1.0) return 9999.0; // sky is always behind the ray

    vec3 sceneViewPos = reconstructSSRViewPosition(hitUv, sceneDepth, projectionInverse);
    return rayPos.z - sceneViewPos.z;
}

float getSSRHitConfidence(float depthDelta, float rayDistance, vec2 hitUv) {
    float edgeFade = getScreenEdgeFade(hitUv);
    float distanceFade = 1.0 - smoothstep(SSR_MAX_DISTANCE * 0.35, SSR_MAX_DISTANCE, rayDistance);
    float thicknessFade = 1.0 - smoothstep(SSR_THICKNESS * 0.22, SSR_THICKNESS, abs(depthDelta));
    return clamp(edgeFade * distanceFade * thicknessFade, 0.0, 1.0);
}

vec3 refineSSRHit(
    vec3 previousRayPos,
    vec3 currentRayPos,
    mat4 projection,
    sampler2D depthTexture,
    mat4 projectionInverse
) {
    vec3 startPos = previousRayPos;
    vec3 endPos = currentRayPos;

    for (int i = 0; i < SSR_BINARY_STEPS; i++) {
        vec3 midPos = mix(startPos, endPos, 0.5);
        vec2 midUv = projectViewToScreen(midPos, projection);
        if (midUv.x < 0.0 || midUv.x > 1.0 || midUv.y < 0.0 || midUv.y > 1.0) {
            endPos = midPos;
            continue;
        }

        float depthDelta = getSSRDepthDelta(midPos, midUv, depthTexture, projectionInverse);
        if (depthDelta < 0.0) {
            endPos = midPos;
        } else {
            startPos = midPos;
        }
    }

    return endPos;
}

vec3 sampleSSRReflectionBlur(sampler2D sceneTexture, vec2 hitUv, float roughness) {
    float r = SSR_ROUGH_BLUR_RADIUS * roughness;
    vec2 radius = vec2(r, r * 0.62);
    vec2 diag = radius * vec2(0.72, 1.28);
    vec3 color = texture2D(sceneTexture, hitUv).rgb * 0.30;
    color += texture2D(sceneTexture, clamp(hitUv + vec2( radius.x, 0.0), vec2(0.001), vec2(0.999))).rgb * 0.115;
    color += texture2D(sceneTexture, clamp(hitUv - vec2( radius.x, 0.0), vec2(0.001), vec2(0.999))).rgb * 0.115;
    color += texture2D(sceneTexture, clamp(hitUv + vec2(0.0,  radius.y), vec2(0.001), vec2(0.999))).rgb * 0.115;
    color += texture2D(sceneTexture, clamp(hitUv - vec2(0.0,  radius.y), vec2(0.001), vec2(0.999))).rgb * 0.115;
    color += texture2D(sceneTexture, clamp(hitUv + diag, vec2(0.001), vec2(0.999))).rgb * 0.085;
    color += texture2D(sceneTexture, clamp(hitUv - diag, vec2(0.001), vec2(0.999))).rgb * 0.085;
    color += texture2D(sceneTexture, clamp(hitUv + diag.yx, vec2(0.001), vec2(0.999))).rgb * 0.085;
    color += texture2D(sceneTexture, clamp(hitUv - diag.yx, vec2(0.001), vec2(0.999))).rgb * 0.085;
    return color;
}

vec3 applyWaterSSR(
    vec3 color,
    sampler2D sceneTexture,
    sampler2D depthTexture,
    vec2 uv,
    vec3 viewPos,
    float waterMask,
    vec3 worldNormal,
    float viewDistance,
    vec3 skyReflectionColor,
    float rainStrength,
    float frameTimeCounter,
    mat4 projection,
    mat4 projectionInverse,
    mat4 modelView,
    float intensity
) {
    float mask = clamp(waterMask, 0.0, 1.0);
    if (mask <= 0.001 || intensity <= 0.0) return color;

    float verticalWater = smoothstep(0.30, 0.86, 1.0 - abs(normalize(worldNormal).y));
    float nearWater = 1.0 - smoothstep(6.0, 24.0, viewDistance);
    float waterfallMask = verticalWater * nearWater;

    vec3 incidentDir = normalize(viewPos);
    vec3 viewDir = -incidentDir;
    // The normal buffer already holds the world-space ripples from gbuffers_water (lib/water_waves.glsl).
    vec3 worldWaveNormal = normalize(worldNormal);
    vec3 normal = normalize((modelView * vec4(worldWaveNormal, 0.0)).xyz);
    // Face the camera so views from below the surface still reflect away from the eye.
    normal = faceforward(normal, incidentDir, normal);
    vec3 rayDir = reflect(incidentDir, normal);
    // Tilted ripples can send a grazing ray below the water; mirror it back above the surface.
    vec3 upDir = normalize((modelView * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
    rayDir -= upDir * (2.0 * min(dot(rayDir, upDir), 0.0));
    float horizontalWater = 1.0 - verticalWater;
    float rippleTilt = length(worldWaveNormal.xz);
    float roughness = clamp(0.42 + rainStrength * 0.34 + rippleTilt * 1.35 + waterfallMask * 0.36, 0.30, 1.0);

    if (rayDir.z > -0.02) {
        float fallbackAmount = mask * getWaterReflectionAmount(dot(viewDir, normal), intensity) * horizontalWater;
        return mix(color, skyReflectionColor, fallbackAmount);
    }

    vec3 rayPos = viewPos;
    vec3 previousRayPos = viewPos;
    vec3 hitColor = vec3(0.0);
    float hitFade = 0.0;
    float stepLength = SSR_STEP_SIZE;

    for (int i = 0; i < SSR_STEPS; i++) {
        previousRayPos = rayPos;
        rayPos += rayDir * stepLength;
        float hitThickness = max(SSR_THICKNESS, stepLength * 1.5);
        stepLength *= SSR_STEP_GROWTH;

        if (length(rayPos - viewPos) > SSR_MAX_DISTANCE) break;

        vec2 hitUv = projectViewToScreen(rayPos, projection);
        if (hitUv.x < 0.0 || hitUv.x > 1.0 || hitUv.y < 0.0 || hitUv.y > 1.0) break;

        float sceneDepth = texture2D(depthTexture, hitUv).r;
        if (sceneDepth >= 1.0) continue;

        vec3 sceneViewPos = reconstructSSRViewPosition(hitUv, sceneDepth, projectionInverse);
        float depthDelta = rayPos.z - sceneViewPos.z;

        // Without the height test the ray hits the water it starts on, which hides the sky reflection
        // everywhere except in the screen-edge fade and leaves bright bands at both sides.
        float hitHeight = dot(sceneViewPos - viewPos, upDir);
        if (depthDelta < 0.0 && depthDelta > -hitThickness && hitHeight > SSR_MIN_HIT_HEIGHT) {
            vec3 refinedRayPos = refineSSRHit(previousRayPos, rayPos, projection, depthTexture, projectionInverse);
            vec2 refinedUv = projectViewToScreen(refinedRayPos, projection);
            refinedUv = clamp(refinedUv, vec2(0.001), vec2(0.999));

            hitColor = sampleSSRReflectionBlur(sceneTexture, refinedUv, roughness);
            float refinedDelta = getSSRDepthDelta(refinedRayPos, refinedUv, depthTexture, projectionInverse);
            float rayDistance = length(refinedRayPos - viewPos);
            hitFade = getSSRHitConfidence(refinedDelta, rayDistance, refinedUv);
            break;
        }
    }

    float reflectionAmount = mask * getWaterReflectionAmount(dot(viewDir, normal), intensity) * horizontalWater;
    vec3 reflectionColor = mix(skyReflectionColor, hitColor * vec3(0.68, 0.82, 0.98), hitFade);
    return mix(color, reflectionColor, reflectionAmount);
}
