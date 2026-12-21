// 설치 광원과 손에 든 광원이 같은 기준으로 빛나도록 발광 모양과 colortex5 alpha 해석을 공유한다.

// Bright part of a flame of any color; torch handles and lantern metal stay unlit.
float getFlameShape(vec3 texel) {
    return smoothstep(0.55, 0.85, max(max(texel.r, texel.g), texel.b));
}

// Bright part of a lamp texture; frames and shells stay unlit.
float getLampShape(vec3 texel) {
    return smoothstep(0.50, 0.85, dot(texel, vec3(0.2126, 0.7152, 0.0722)));
}

// colortex5 alpha: 0-2 = installed light, -1 = plain hand, -1 to -2 = emissive held item.
float getHeldEmission(float localMask) {
    return clamp(-localMask - 1.0, 0.0, 1.0);
}

float getEmissionMask(float localMask) {
    return max(clamp(localMask, 0.0, 1.0), getHeldEmission(localMask));
}
