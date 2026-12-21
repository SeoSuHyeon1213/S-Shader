// 뇌우 때 태양 쪽만 남기고 어둡게 하는 하늘·지형 밝기와 구름 뒤 태양빛.
#define THUNDER_BRIGHTNESS 0.5 // Natural light left during a thunderstorm, 1.0 = same as rain [0.3 0.4 0.5 0.55 0.6 0.65 0.7 0.75 0.8 0.9 1.0]
#define STORM_SUN_GLOW 1.0 // Sun glow behind rain and storm clouds [0.0 0.25 0.5 0.75 1.0 1.25 1.5 2.0 2.5 3.0]
#define STORM_FOG_DENSITY 1.0 // Rain and thunderstorm fog thickness [0.0 0.25 0.5 0.75 1.0 1.25 1.5 2.0 2.5 3.0 4.0]
#define STORM_DESATURATION 0.5 // How much a thunderstorm drains color from naturally lit surfaces [0.0 0.1 0.2 0.3 0.4 0.5 0.6 0.7 0.8 0.9 1.0]

const float STORM_NIGHT_AMOUNT = 0.35;  // nights are already dark, so storms darken them less
const float STORM_RAIN_GLOW = 0.35;     // share of the glow shown in plain rain
const float STORM_NEUTRAL_SKY = 0.4;    // sky level used when no sun is up
const float STORM_SUN_FACING_LIFT = 0.6;
const float STORM_FOG_PER_BLOCK = 0.014; // thunderstorm: about 24% fog at 20 blocks, 43% at 40, 75% at 100
const float STORM_RAIN_FOG = 0.4;        // share of the fog density in plain rain
const float STORM_RAIN_DESATURATION = 0.35; // share of the desaturation in plain rain
const float STORM_BLUE_EXCESS_CUT = 0.6;    // the vanilla storm lightmap keeps blue while dimming red and green
const vec3 STORM_SKY_TINT = vec3(0.92, 0.98, 1.08);
const vec3 STORM_GLOW_COLOR = vec3(1.00, 0.97, 0.90);
const vec3 STORM_GLOW_TWILIGHT_COLOR = vec3(1.00, 0.72, 0.48);

float getStormAmount(float thunder, float dayMask) {
    return clamp(thunder, 0.0, 1.0) * mix(STORM_NIGHT_AMOUNT, 1.0, dayMask);
}

// Sky multiplier: at the default brightness about 0.70 toward the sun and 0.36 opposite it.
// The spread shrinks with (1 - brightness), so 1.0 stays identical to plain rain.
vec3 getStormSkyLight(vec3 worldDir, vec3 sunDir, float sunVisibility, float stormAmount) {
    float toward = dot(worldDir, sunDir) * 0.5 + 0.5;
    toward = mix(STORM_NEUTRAL_SKY, toward * toward, sunVisibility);
    float level = THUNDER_BRIGHTNESS * (1.0 + (1.0 - THUNDER_BRIGHTNESS) * mix(-0.56, 0.80, toward));
    vec3 tint = mix(STORM_SKY_TINT, vec3(1.0), THUNDER_BRIGHTNESS);
    return mix(vec3(1.0), level * tint, stormAmount);
}

// Terrain multiplier: sunlit faces keep more light than the rest.
float getStormSceneLight(float sunFacing, float stormAmount) {
    float level = THUNDER_BRIGHTNESS * (1.0 + (1.0 - THUNDER_BRIGHTNESS) * STORM_SUN_FACING_LIFT * sunFacing);
    return mix(1.0, level, stormAmount);
}

// 0 = no storm fog, 1 = full thunderstorm. Fades out where the eye gets no sky light, so caves stay clear.
float getStormFogWeather(float rain, float thunder, float eyeSkyLight) {
    float weather = clamp(rain, 0.0, 1.0) * mix(STORM_RAIN_FOG, 1.0, clamp(thunder, 0.0, 1.0));
    return weather * smoothstep(0.0, 0.5, eyeSkyLight);
}

float getStormFogFactor(float viewDistance, float fogWeather) {
    return 1.0 - exp(-viewDistance * STORM_FOG_PER_BLOCK * STORM_FOG_DENSITY * fogWeather);
}

// Removes the blue-purple cast first, then pulls the rest toward gray.
vec3 applyStormDesaturation(vec3 color, float rain, float thunder) {
    float amount = clamp(rain, 0.0, 1.0) * mix(STORM_RAIN_DESATURATION, 1.0, clamp(thunder, 0.0, 1.0)) * STORM_DESATURATION;
    color.b -= max(color.b - max(color.r, color.g), 0.0) * STORM_BLUE_EXCESS_CUT * amount;
    return mix(color, vec3(dot(color, vec3(0.2126, 0.7152, 0.0722))), amount);
}

// Narrow bright core plus a wide faint halo; no disc, since thick clouds would hide it.
vec3 getStormSunGlow(vec3 worldDir, vec3 sunDir, float sunVisibility, float twilight, float rain, float thunder) {
    float weather = clamp(rain, 0.0, 1.0) * mix(STORM_RAIN_GLOW, 1.0, clamp(thunder, 0.0, 1.0));
    float facing = max(dot(worldDir, sunDir), 0.0);
    float glow = pow(facing, 180.0) * 0.30 + pow(facing, 24.0) * 0.16 + pow(facing, 5.0) * 0.06;
    vec3 glowColor = mix(STORM_GLOW_COLOR, STORM_GLOW_TWILIGHT_COLOR, twilight);
    return glowColor * glow * weather * sunVisibility * STORM_SUN_GLOW;
}
