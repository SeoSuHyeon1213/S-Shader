// Rendered-item identity prevents an emissive item in one hand from lighting up the other hand's skin/item.
uniform int currentRenderedItemId;

#include "/lib/emission.glsl"

float getHeldBloomMask(vec3 texel) {
    // Torches and small flames, then large flames, then lamps; IDs match block.properties.
    if (currentRenderedItemId == 11002 || currentRenderedItemId == 11010 || currentRenderedItemId == 11012) {
        return getFlameShape(texel);
    }
    if (currentRenderedItemId == 11011) {
        return getLampShape(texel);
    }
    if (currentRenderedItemId == 11003) {
        float hotColor = smoothstep(0.45, 0.80, texel.r);
        float orange = smoothstep(0.08, 0.30, texel.r - texel.g);
        return hotColor * orange * (1.0 - smoothstep(0.35, 0.60, texel.b));
    }
    return 0.0;
}
