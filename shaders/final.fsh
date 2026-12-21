#version 120

varying vec2 texCoord;

uniform sampler2D colortex0; // finished image from composite2
uniform float viewWidth;
uniform float viewHeight;

#include "/lib/fxaa.glsl"

#define FXAA_STRENGTH 0.75 // Edge smoothing (anti-aliasing) [0.0 0.25 0.5 0.75 1.0]

void main() {
    vec2 pixel = 1.0 / vec2(viewWidth, viewHeight);
    gl_FragColor = vec4(applyFXAA(colortex0, texCoord, pixel, FXAA_STRENGTH), 1.0);
}
