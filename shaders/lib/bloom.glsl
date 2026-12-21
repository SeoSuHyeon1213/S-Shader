// Separable bloom kernels shared by the horizontal (composite) and vertical (composite1) passes.
const float BLOOM_SPREAD    = 4.0; // texel multiplier
const float BLOOM_CLAMP     = 8.0;
const float BLOOM_TIGHT_WEIGHT = 0.6; // share of the sharp bloom next to the wide mip levels
const float BLOOM_WIDE_WEIGHT = 0.5;
const vec3 LAVA_BLOOM_COLOR = vec3(1.000, 0.227, 0.125);
const float LAVA_BLOOM_STRENGTH = 0.8;
const float LAVA_GLOW_SPREAD = 18.0;
const float LAVA_GLOW_SCALE = 0.25;
const float LAVA_BLOOM_TINT = 0.40;
const float EMISSIVE_BLOOM_LUMA = 0.55; // every light source blooms with this luminance, whatever its texture

float gaussianWeight(int offset) {
    if (offset == 0) return 0.4026;
    if (offset == -1 || offset == 1) return 0.2442;
    return 0.0545;
}

// Equalizes texture brightness between light sources but keeps the hue; saturated colors stop at a peak of 1.
vec3 normalizeEmission(vec3 color) {
    float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
    float peak = max(max(color.r, color.g), color.b);
    return color * min(EMISSIVE_BLOOM_LUMA / max(luma, 0.05), 1.0 / max(peak, 0.05));
}

vec3 getLavaBloomColor(vec3 color) {
    return normalizeEmission(mix(color, LAVA_BLOOM_COLOR, LAVA_BLOOM_TINT)) * LAVA_BLOOM_STRENGTH;
}

// Four diagonal taps hide the blocks of a magnified mip level. The bias equals the level for a fullscreen pass.
vec3 sampleBloomLevel(sampler2D bloomTexture, vec2 uv, vec2 viewSize, float level) {
    vec2 offset = exp2(level) * 0.75 / viewSize;
    vec3 color = texture2D(bloomTexture, uv + offset, level).rgb;
    color += texture2D(bloomTexture, uv - offset, level).rgb;
    color += texture2D(bloomTexture, uv + vec2(offset.x, -offset.y), level).rgb;
    color += texture2D(bloomTexture, uv + vec2(-offset.x, offset.y), level).rgb;
    return color * 0.25;
}

// About 8, 24 and 64 pixels wide, so small lamps get a visible halo.
vec3 getWideBloom(sampler2D bloomTexture, vec2 uv, vec2 viewSize) {
    return sampleBloomLevel(bloomTexture, uv, viewSize, 3.0) * 0.40
         + sampleBloomLevel(bloomTexture, uv, viewSize, 4.5) * 0.35
         + sampleBloomLevel(bloomTexture, uv, viewSize, 6.0) * 0.25;
}

float lavaGlowWeight(int offset) {
    return offset == 0 ? 0.5 : 0.25;
}

float isBloomUvInside(vec2 uv) {
    return float(uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0);
}
