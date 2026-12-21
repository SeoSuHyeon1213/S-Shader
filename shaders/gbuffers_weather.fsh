#version 120
// 비·눈을 별도 버퍼에 그려, 뒤 지형의 안개·그림자·반사가 빗줄기에 섞이지 않게 한다.

uniform sampler2D texture;
uniform sampler2D lightmap;

varying vec2 texCoord;
varying vec2 lmCoord;
varying vec4 glColor;

#define RAIN_STREAK_OPACITY 0.4 // Rain streak visibility, snow is not affected [0.0 0.1 0.2 0.3 0.4 0.5 0.6 0.7 0.8 1.0]

const vec3 RAIN_STREAK_COLOR = vec3(0.84, 0.88, 0.94);
const float RAIN_TEXTURE_COLUMNS = 64.0; // vanilla rain.png width; each drop is one column wide
const float RAIN_STREAK_WIDTH = 0.45;    // visible share of a column

/* DRAWBUFFERS:7 */

void main() {
    vec4 weather = texture2D(texture, texCoord) * glColor;
    // The rain texture is strongly blue while snow is white, so the hue tells them apart.
    float isRain = smoothstep(0.10, 0.25, weather.b - weather.r);

    // Keep only the middle of each column. Far away a column is under a pixel, so use the average coverage there.
    float column = texCoord.x * RAIN_TEXTURE_COLUMNS;
    float footprint = fwidth(column);
    float edge = clamp(footprint, 0.02, 0.5);
    float offCenter = abs(fract(column) - 0.5) * 2.0;
    float thinStreak = 1.0 - smoothstep(RAIN_STREAK_WIDTH - edge, RAIN_STREAK_WIDTH + edge, offCenter);
    thinStreak = mix(thinStreak, RAIN_STREAK_WIDTH, smoothstep(0.35, 0.80, footprint));

    weather.rgb = mix(weather.rgb, RAIN_STREAK_COLOR, isRain);
    weather.a *= mix(1.0, thinStreak * RAIN_STREAK_OPACITY, isRain);
    if (weather.a < 0.004) discard;

    weather.rgb *= texture2D(lightmap, lmCoord).rgb;
    gl_FragData[0] = weather;
}
