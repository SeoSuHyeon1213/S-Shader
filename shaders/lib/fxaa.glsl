// 완성된 화면의 밝기 경계를 따라 계단 현상을 줄이는 FXAA 방식 안티앨리어싱.
const float FXAA_EDGE_THRESHOLD = 0.125;     // contrast relative to the brightest neighbor that counts as an edge
const float FXAA_EDGE_THRESHOLD_MIN = 0.045; // ignores noise and dithering in dark areas
const float FXAA_SUBPIXEL = 0.5;             // smoothing of single-pixel detail such as distant grass
const int FXAA_SEARCH_STEPS = 8;

float getFxaaLuma(sampler2D scene, vec2 uv) {
    return dot(texture2D(scene, uv).rgb, vec3(0.299, 0.587, 0.114));
}

vec3 applyFXAA(sampler2D scene, vec2 uv, vec2 pixel, float strength) {
    vec3 center = texture2D(scene, uv).rgb;
    if (strength <= 0.0) return center;

    float lumaM = dot(center, vec3(0.299, 0.587, 0.114));
    float lumaN = getFxaaLuma(scene, uv + vec2(0.0, pixel.y));
    float lumaS = getFxaaLuma(scene, uv - vec2(0.0, pixel.y));
    float lumaE = getFxaaLuma(scene, uv + vec2(pixel.x, 0.0));
    float lumaW = getFxaaLuma(scene, uv - vec2(pixel.x, 0.0));
    float lumaMax = max(lumaM, max(max(lumaN, lumaS), max(lumaE, lumaW)));
    float lumaMin = min(lumaM, min(min(lumaN, lumaS), min(lumaE, lumaW)));
    float range = lumaMax - lumaMin;
    if (range < max(FXAA_EDGE_THRESHOLD_MIN, lumaMax * FXAA_EDGE_THRESHOLD)) return center;

    float lumaNE = getFxaaLuma(scene, uv + pixel);
    float lumaSW = getFxaaLuma(scene, uv - pixel);
    float lumaNW = getFxaaLuma(scene, uv + vec2(-pixel.x, pixel.y));
    float lumaSE = getFxaaLuma(scene, uv + vec2(pixel.x, -pixel.y));

    // The edge runs along the axis across which the luma bends the least.
    float bendVertical = abs(lumaNW + lumaSW - 2.0 * lumaW) + 2.0 * abs(lumaN + lumaS - 2.0 * lumaM) + abs(lumaNE + lumaSE - 2.0 * lumaE);
    float bendHorizontal = abs(lumaNW + lumaNE - 2.0 * lumaN) + 2.0 * abs(lumaW + lumaE - 2.0 * lumaM) + abs(lumaSW + lumaSE - 2.0 * lumaS);
    bool horizontalEdge = bendVertical >= bendHorizontal;

    // Step across the edge toward the side with the stronger contrast.
    float lumaPositive = horizontalEdge ? lumaN : lumaE;
    float lumaNegative = horizontalEdge ? lumaS : lumaW;
    float gradientPositive = abs(lumaPositive - lumaM);
    float gradientNegative = abs(lumaNegative - lumaM);
    float side = gradientPositive >= gradientNegative ? 1.0 : -1.0;
    vec2 across = (horizontalEdge ? vec2(0.0, pixel.y) : vec2(pixel.x, 0.0)) * side;
    vec2 along = horizontalEdge ? vec2(pixel.x, 0.0) : vec2(0.0, pixel.y);
    float edgeLuma = 0.5 * (lumaM + (side > 0.0 ? lumaPositive : lumaNegative));
    float gradientLimit = 0.25 * max(gradientPositive, gradientNegative);

    // Walk both ways along the boundary until its luma changes; later steps are longer.
    vec2 edgeUv = uv + across * 0.5;
    float distanceForward = 0.0;
    float distanceBackward = 0.0;
    float endForward = 0.0;
    float endBackward = 0.0;
    bool doneForward = false;
    bool doneBackward = false;
    float stepLength = 1.0;
    for (int i = 0; i < FXAA_SEARCH_STEPS; i++) {
        if (!doneForward) {
            distanceForward += stepLength;
            endForward = getFxaaLuma(scene, edgeUv + along * distanceForward) - edgeLuma;
            doneForward = abs(endForward) >= gradientLimit;
        }
        if (!doneBackward) {
            distanceBackward += stepLength;
            endBackward = getFxaaLuma(scene, edgeUv - along * distanceBackward) - edgeLuma;
            doneBackward = abs(endBackward) >= gradientLimit;
        }
        if (doneForward && doneBackward) break;
        if (i >= 3) stepLength += 1.0;
    }

    // Shift most next to the nearer end of the step, and only if the boundary bends away from this pixel there.
    float nearest = min(distanceForward, distanceBackward);
    float nearestEnd = distanceForward < distanceBackward ? endForward : endBackward;
    float edgeOffset = (nearestEnd < 0.0) != (lumaM < edgeLuma) ? 0.5 - nearest / (distanceForward + distanceBackward) : 0.0;

    float average = (2.0 * (lumaN + lumaS + lumaE + lumaW) + lumaNE + lumaNW + lumaSE + lumaSW) / 12.0;
    float subpixel = smoothstep(0.0, 1.0, clamp(abs(average - lumaM) / range, 0.0, 1.0));
    float offset = max(edgeOffset, subpixel * subpixel * FXAA_SUBPIXEL);
    return texture2D(scene, uv + across * offset * strength).rgb;
}
