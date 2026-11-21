#version 120
// 반투명 물을 그리기 전의 불투명 장면을 복사해 물 패스가 굴절된 바닥을 읽게 한다.

varying vec2 texCoord;

uniform sampler2D colortex0; // opaque scene color, before translucents

/* DRAWBUFFERS:6 */

void main() {
    gl_FragData[0] = vec4(texture2D(colortex0, texCoord).rgb, 1.0);
}
