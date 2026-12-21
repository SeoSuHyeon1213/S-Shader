# S-Shader

> NOT AN OFFICIAL MINECRAFT PRODUCT. NOT APPROVED BY OR ASSOCIATED WITH MOJANG OR MICROSOFT.

S-Shader는 비공식 프로젝트이며, Mojang 또는 Microsoft의 승인이나 제휴를 받은 제품이 아닙니다.

S-Shader는 Iris/NeOculus 환경을 목표로 제작 중인 Minecraft 셰이더팩입니다. 사실적인 렌더링을 완전히 재현하기보다는, 부드러운 색감, 안개, 하늘 색 통합, 젖은 표면, 횃불 조명, 그림자 대비를 통해 분위기 있는 화면을 만드는 것을 목표로 합니다.

현재 개발은 Codex와 Claude Code를 함께 사용해 빠르게 실험하고 있으며, 실제 게임 플레이 스크린샷을 기준으로 색감과 효과를 계속 조정하고 있습니다.

## 문서 읽는 법

이 문서는 다음 네 가지 상태를 구분합니다.

- **구현**: 셰이더 코드에 존재하는 기능입니다. 코드가 있다는 것이 게임 검증을 통과했다는 뜻은 아닙니다.
- **근사·제한**: 화면 정보나 단일 shadow map만으로 계산해 정확하지 않거나, 알려진 한계가 있는 부분입니다.
- **검증 상태**: 실제 게임에서 확인한 범위입니다. 아래 [검증 상태](#검증-상태) 절에 모아 둡니다.
- **향후 기획**: 아직 구현하지 않은 계획입니다.

## 주요 기능

- 노출, 대비, 채도, 따뜻한 색 보정, ACES 톤 매핑, 파스텔 톤 기반 색 보정
- 별도 bloom buffer를 사용한 bloom 추출 및 blur
- `lib/sky.glsl` 기반의 하늘, 구름, 안개, 지형 fog, 물 반사 색 체계 통합
- 낮/밤 전환과 수평선 부근의 색 층 분리 완화 (품질 목표이며 게임 비교는 미검증)
- 비 오는 날 젖은 바닥, 벽면 물 흐름, 웅덩이 반사, wet specular 표현
- 물 전용 `gbuffers_water`와 물 mask 기반 Fresnel/flow/rough reflection 표현
- 횃불을 들었을 때 설치된 횃불과 비슷한 따뜻한 주황빛 조명
- lava mask 기반 자체 발광과 용암 전용 넓은 bloom
- shadow map 기반 PCF/PCSS 그림자, shadow tint, contact shadow
- `colortex3` normal buffer 기반 지형 diffuse/form shadow 보정
- hand/entity 전용 pass를 통한 들고 있는 아이템 반투명 문제 완화
- 나뭇잎·풀·꽃·작물의 바람 흔들림. 그림자도 같은 움직임을 따름

## 주요 색상 팔레트

- Sun: `#F1FEC6`
- Moon: `#BFD8FF`
- Torch: `#F5853F` (기획 색)
- Lava: `#FF3A20`
- Rain accent: `#3423A6`

설치·손 횃불은 같은 lightmap 조명을 사용합니다. `lib/lighting.glsl`의 `TORCH_MID_TINT = vec3(1.000, 0.760, 0.615)`는 원래 설치광과 이전 주황색 손 조명 사이의 색 보정 배율이며, 고정 출력 RGB 색상이 아닙니다. 보정 후 톤 매핑 이전 명도를 원래 설치광과 맞춥니다.

## Shader Options

옵션은 Iris/NeOculus 셰이더 옵션 화면에 직접 노출됩니다.

- `SHADOW_MODE`: `0` = 고정 반경 Poisson PCF (기본값), `1` = 실험적 PCSS
- `shadowDistance`: 그림자 투영 반경(블록). `32`, `48`, `64`, `96`, `128`, `160`, `192`, `256`(기본값), `320`, `384`, `512`. 자동 거리(`SHADOW_AUTO_DISTANCE`)가 켜져 있으면 이 값은 최대치입니다. caster도 이 반경 안에서 렌더링하며 실제 범위는 게임 렌더 거리의 영향을 받습니다. 같은 해상도에서 거리를 늘리면 먼 그림자가 더 거칠어질 수 있습니다.
- `shadowMapResolution`: 그림자 맵 해상도. `1024`, `2048`(기본값), `3072`, `4096`, `6144`, `8192`. 높은 값은 실험용이며 GPU 지원과 VRAM 여유가 필요합니다. 8192의 픽셀 수는 2048의 16배이므로 메모리·렌더링 비용이 크게 증가할 수 있습니다. 문제가 생기면 2048/4096으로 되돌립니다.
- `WATER_REFLECTION_MODE`: `0` = 안정적인 sky/Fresnel 물 반사와 mirrored screen fallback, `1` = 안정 반사를 끄고 SSR 반사로 대체(기본값). SSR이 반사 대상을 찾지 못하거나 반사 방향이 화면 밖을 향하면 하늘 반사색을 사용합니다. 두 모드 모두 수평 수면에만 반사를 적용합니다.
- `ENABLE_CONTACT_SHADOWS`: 가까운 거리 screen-space contact shadow on/off
- `ENABLE_NORMAL_FORM_LIGHTING`: normal buffer 기반 지형 입체 조명 on/off
- `ENABLE_WET_GROUND_LAYER`: 비 오는 날 젖은 바닥 darkening/sheen layer on/off
- `ENABLE_WET_SCREEN_REFLECTIONS`: 젖은 바닥 screen-space reflection on/off
- `ENABLE_WET_SPECULAR`: normal buffer와 material response 기반 젖은 표면 BRDF 하이라이트 on/off
- `ENABLE_WATER_SURFACE`: 물 Fresnel/flow surface shading on/off
- `SHADOW_AUTO_DISTANCE`: `1`(기본값) = 그림자 범위를 `렌더 거리 × SHADOW_AUTO_DISTANCE_RATIO`(최소 16블록, 최대 `shadowDistance`)로 자동 조절, `0` = 항상 `shadowDistance` 사용. 범위가 줄면 같은 그림자 맵 해상도가 좁은 영역에 쓰여 그림자가 더 선명해지고, 그림자 감쇠와 대기 연무 거리도 같은 범위를 따릅니다.
- `SHADOW_AUTO_DISTANCE_RATIO`: 자동 모드에서 렌더 거리 대비 그림자 범위, `0.25`~`1.0`, 기본값 `0.75`. 예: 렌더 거리 12청크(192블록) → 144블록, 16청크 → 192블록, 32청크 → 256블록(최대치).
- `SHADOW_SOFTNESS`: 그림자 가장자리 번짐 폭, `0.0`(이전과 같음)~`1.5`, 기본값 `1.0`(반경 약 0.1블록). 샘플 수는 늘지 않습니다. 텍셀이 커지는 먼 곳에서는 이전 폭을 유지하며, `SHADOW_MODE = 1`(PCSS)에는 적용하지 않습니다.
- `sunPathRotation`: 태양·달이 지나는 길의 기울기(도), `-60.0`~`60.0`, 기본값 `-30.0`. `0.0`이면 머리 위를 곧장 지나 정오에 그림자가 사라집니다. 기본값에서는 정오에도 물체 높이의 약 0.6배 길이가 남고, 하루 동안 그림자 방향이 돌아갑니다.
- `FXAA_STRENGTH`: 계단 현상을 줄이는 안티앨리어싱 세기, `0.0`(끔)~`1.0`, 기본값 `0.75`. 높을수록 윤곽이 매끈하지만 텍스처가 조금 흐려질 수 있습니다.
- `SHADOW_STRENGTH`: 그림자 진하기 배율, `0.0`~`5.0`, 기본값 `1.0`. `0.0`은 그림자 어둡게 하기를 끄고, `1.0`보다 크면 더 어둡게 합니다. 그림자의 범위·선명도를 늘리는 옵션과는 별개이며 높은 값에서는 암부 디테일이 사라질 수 있습니다.
- `PLANT_SHADOW_OPACITY`: 풀·꽃·두 칸 식물이 드리우는 그림자 농도, `0.0`~`1.0`, 기본값 `1.0`. 1보다 작으면 dither로 그림자를 성기게 해 빽빽한 풀밭의 그림자를 옅게 합니다.
- `WAVING_PLANTS`: 나뭇잎·풀·꽃·작물 바람 흔들림 on/off, 기본값 `1`
- `WAVING_STRENGTH`: 흔들림 크기 배율, 기본값 `1.0`. 기본값에서 비가 올 때 최대 이동은 나뭇잎 약 0.09블록, 한 칸 식물 끝 약 0.18블록, 두 칸 식물 끝 약 0.36블록입니다.
- `EXPOSURE`: 기본값 `-0.25`
- `CONTRAST`: 기본값 `1.05`
- `SATURATION`: 기본값 `1.0`
- `SHARPNESS`: 장면 텍스처 선명도, `0.0`~`3.0`, 기본값 `0.0`(기존 화면 유지). 조명·색 보정 이전 장면에 4방향 unsharp mask를 적용하며 HUD는 대상이 아닙니다. 활성화하면 픽셀당 장면 읽기 4회가 추가됩니다. 큰 값은 텍스처 노이즈·윤곽선·이동 중 반짝임을 강조할 수 있습니다.

색 보정 결과는 ACES 톤 매핑으로 압축됩니다. 장면 값은 HDR이 아닌 0~1 표시 색이라, ACES만 쓰면 흰색이 약 0.81에서 멈춥니다. 그래서 장면 값 `1.25`가 흰색 1.0이 되도록 정규화합니다. 이 흰색 기준도 `EXPOSURE`·`CONTRAST`로 같이 보정되므로, 옵션을 바꿔도 흰색이 다시 회색으로 눌리지 않습니다. 기존 옵션 파일에 `EXPOSURE`·`CONTRAST`·`SATURATION`이 저장되어 있으면 새 기본값이 적용되지 않으므로, 옵션 화면에서 기본값으로 되돌린 뒤 비교합니다.
- `LIGHTING_STRENGTH`
- `DAY_LIGHT_STRENGTH`
- `NIGHT_LIGHT_STRENGTH`
- `SUNSET_GLOW_STRENGTH`
- `TORCH_LIGHT_INTENSITY`: 손 광원의 lightmap 레벨 배율. 기본값 `1.0`에서 설치광과 같은 lightmap 응답을 사용하며, `0.0`이면 손 광원만 끕니다. 설치된 횃불의 밝기는 바꾸지 않습니다.
- `LAVA_EMISSION_INTENSITY`: 용암 자체 발광과 전용 bloom 강도, 기본값 `1.0`
- `CONTACT_SHADOW_INTENSITY`
- `THUNDER_BRIGHTNESS`: 뇌우 때 남는 자연광 밝기, `0.3`~`1.0`, 기본값 `0.5`. `1.0`이면 일반 비와 같습니다. 기본값에서 하늘은 태양 쪽 약 70%, 반대쪽 약 36%, 지형은 50%(태양을 향한 면은 최대 65%)로 어두워집니다. 횃불 등 블록광이 비추는 면과 용암은 유지하고, 밤에는 효과를 35%로 줄입니다. 로더의 `thunderStrength` uniform이 필요합니다.
- `STORM_SUN_GLOW`: 비구름 뒤로 번지는 태양빛 세기, `0.0`(끔)~`3.0`, 기본값 `1.0`. 하늘·먼 안개·물 반사에 함께 나타나며, 일반 비에서는 35%만 적용합니다. 낮에만 보입니다.
- `STORM_FOG_DENSITY`: 비·뇌우 안개 농도, `0.0`(끔)~`4.0`, 기본값 `1.0`. 뇌우에서 20블록 약 24%, 40블록 약 43%, 100블록 약 75%가 그 방향의 하늘색으로 묻히고, 일반 비는 농도의 40%만 씁니다. 하늘빛이 닿지 않는 동굴과 물속에서는 적용하지 않습니다.
- `STORM_DESATURATION`: 비·뇌우 때 자연광 표면의 색을 빼는 정도, `0.0`(끔)~`1.0`, 기본값 `0.5`. 푸른·보랏빛 치우침을 먼저 줄입니다. 일반 비는 35%만 적용하고, 횃불이 비추는 면과 용암은 제외합니다.
- `RAIN_STREAK_OPACITY`: 빗줄기 진하기, `0.0`~`1.0`, 기본값 `0.4`. 눈에는 적용하지 않습니다. 빗줄기 폭은 바닐라 `rain.png`의 가로 64칸을 기준으로 줄이므로 고해상도 비 텍스처에서는 모양이 다를 수 있습니다.
- `RAIN_REFLECTION_INTENSITY`
- `WATER_REFRACTION`: `1`(기본값) = 물 밖에서 볼 때 굴절된 바닥과 색별 흡수로 물을 계산, `0` = 이전의 수심별 alpha 합성
- `WATER_CLARITY`: 물 맑기, `0.25`~`6.0`, 기본값 `1.0`. 클수록 빛이 더 깊이 들어가 바닥이 멀리까지 보입니다.
- `WATER_REFRACTION_STRENGTH`: 물결에 의한 바닥 일그러짐 세기, `0.0`~`4.0`, 기본값 `1.0`
- `UNDERWATER_FOG_DENSITY`: 물속 시점의 안개 농도, `0.0`~`6.0`(`0.0`이면 끔), 기본값 `1.0`. `WATER_CLARITY`도 물속 가시거리에 함께 적용됩니다.
- `WATER_TEXTURE_STRENGTH`: 바닐라 물 텍스처 무늬의 세기, `0.0`(무늬 없음)~`1.0`(텍스처 그대로), 기본값 `0.0`. 폭포는 최소 50%, 물속에서 본 수면은 최소 25%를 유지합니다. 무늬를 뺀 색은 바닐라 텍스처의 평균 밝기에 맞추므로, 물 텍스처를 바꾸는 리소스팩에서는 물색이 달라질 수 있습니다.
- `WATER_WAVE_STRENGTH`: 물결 노멀 세기, `0.0`~`4.0`, 기본값 `1.0`. 비가 오면 최대 1.5배까지 강해집니다.
- `WATER_REFLECTION_INTENSITY`: 물 반사 강도의 기준값, 기본값 `0.6`. 수심에 따라 배율이 적용되며, 최종 반사율은 Schlick Fresnel(수직으로 내려다보면 2%, 비스듬할수록 증가)과 수면 방향의 감쇠를 거칩니다. 기본값에서 깊은 물을 아주 비스듬히 보면 거의 완전히 반사합니다. [Shallow / Deep Water](#shallow--deep-water) 참고
- `BLOOM_INTENSITY`: 빛 번짐 강도, `0.0`~`5.0`, 기본값 `1.0`. 횃불·랜턴·발광석·바다 랜턴·용암 등 등록된 광원은 `BLOOM_THRESHOLD`와 관계없이 비슷한 밝기로 번집니다. 등록되지 않은 밝은 표면(눈 등)은 임계값을 넘을 때만 40% 세기로 번집니다. 광원 목록은 `block.properties`의 11002·11010~11012입니다.
- `BLOOM_HALO_STRENGTH`: 어두운 배경의 광원 주변에 더하는 넓은 빛무리, `0.0`~`3.0`, 기본값 `1.0`. 맑은 낮의 야외에서는 30%로 줄입니다. `BLOOM_INTENSITY`가 `0.0`이면 함께 꺼집니다.
- `BLOOM_THRESHOLD`
- `FOG_DENSITY`
- `FOG_START`
- `AERIAL_FOG_STRENGTH`: 블록 거리 기반 대기 연무 세기, `0.0`~`2.0`, 기본값 `0.45`, `0.0`이면 끔. 실제 그림자 범위(자동 거리 적용 후)의 40% 거리부터 서서히 짙어져 그림자 범위 밖 지형의 대비를 낮춥니다.
- `VIGNETTE_OUTER`

## Buffer Layout

- `colortex0`: scene color
- `colortex1`: bloom buffer
- `colortex2.r`: wet floor mask
- `colortex2.g`: wall mask
- `colortex2.b`: lava mask
- `colortex2.a`: water mask
- `colortex3.rgb`: encoded world normal
- `colortex3.a`: valid normal mask
- `colortex4.rgb`: composite에서 composite1로 넘기는 용암 halo 가로 blur 중간값
- `colortex6.rgb`: `deferred` 패스가 물을 그리기 전에 복사한 불투명 장면. 물 굴절에 사용합니다.
- `colortex7.rgb/a`: `gbuffers_weather`가 그린 비·눈의 색과 덮임 정도. composite2가 안개를 적용한 뒤 합성합니다.
- `colortex5.rgb/a`: 태양 그림자에서 분리할 설치·손 블록광 / 설치 광원의 발광 세기(램프·불 0~1, 작은 불꽃 0~2). 손은 alpha -1−발광 마스크로 구분합니다(-1은 비발광, -2는 완전 발광).

bloom은 `composite`에서 가로, `composite1`에서 세로로 나눠 blur합니다. 5×5 bloom·3×3 용암 halo를 유지하며, 횃불 마스크를 포함한 bloom 관련 텍스처 읽기는 픽셀당 29회입니다.

버퍼 형식(`colortex0` RGBA8, `colortex1` RGBA16F, `colortex2` RGBA8, `colortex3` RGBA16F, `colortex4` RGBA16F, `colortex5` RGBA16F, `colortex6` RGBA8, `colortex7` RGBA8)은 `composite.fsh`의 블록 주석 안에 로더 지시문으로 선언합니다. `shaders.properties`의 `colortexNFormat` 키는 로더가 읽지 않으므로 사용하지 않습니다.

### 횃불 조명

지형 lightmap의 블록광 성분을 따로 보존해 태양·달 그림자와 form/mood 조명 때문에 횃불 주변이 과도하게 어두워지지 않도록 합니다. 바닐라의 밝기 분포와 거리 감쇠를 기준으로 하며, 최종 색 보정·안개·비 효과 때문에 바닐라 화면과 완전히 같은 밝기를 보장하지는 않습니다. lightmap은 광원 종류를 구분하지 않아 다른 발광 블록의 주변 조명에도 적용됩니다. 별도의 횃불 그림자나 광선 추적은 추가하지 않습니다.

설치된 광원은 텍스처의 밝은 부분만 발광하며, 명도를 같은 기준으로 맞춘 bloom을 적용합니다. 횃불·랜턴처럼 작은 불꽃은 화면 면적이 작아 2배로 보정합니다. 손에 든 횃불·랜턴·바다 랜턴·발광석 등과 용암 양동이의 주황색 내용물에도 같은 발광 기준을 적용합니다. 꺼진 모습으로 표시되는 레드스톤 램프·구리 전구·양초 아이템은 제외합니다. `item.properties`와 Iris의 [현재 렌더링 아이템 식별](https://shaders.properties/current/reference/uniforms/id/)을 사용하므로 반대쪽 손의 일반 아이템이나 피부를 함께 발광시키지 않습니다. 태양의 bloom 임계값은 그대로 유지합니다. `BLOOM_INTENSITY = 0.0`이면 손 아이템을 포함한 번짐만 꺼지고 주변 조명은 유지됩니다. 마스크는 기본 텍스처 색상 기반 근사이므로 리소스팩에서 모양·색상이 바뀌면 조정이 필요할 수 있습니다. 해당 Iris uniform을 제공하지 않는 로더의 손 bloom은 보장하지 않습니다.

손 광원은 화면 위 주황색 가산 대신 `lib/local_light.glsl`에서 설치광과 동일한 lightmap을 읽어 텍스처를 밝힙니다. 광원 레벨에서 월드 축 방향의 거리 합을 빼 감쇠하며, 설치광과 손 광원 중 높은 레벨을 사용해 중첩 과노출을 막습니다. 양손도 더 밝은 광원 하나의 레벨을 사용합니다. 이전 손 패스의 0.80배 감광과 별도 주황색 가산·깜박임은 제거했습니다. 손·엔티티·반투명 표면도 같은 조명을 사용하며 지정한 발광부 외에는 손 모델의 bloom 제외를 유지합니다. 손 bloom은 RGB 조명 계산을 바꾸거나 추가 버퍼·blur 탭을 늘리지 않습니다.

두 조명에 같은 중간색 보정을 적용하고 보정 전 명도를 유지합니다. 동일 재질·동일 광원 레벨에서 같은 응답을 목표로 하며, 위치가 다른 광원으로 비춘 두 스크린샷의 모든 픽셀을 같게 만들지는 않습니다. 손 광원은 카메라 위치의 근사 광원이며 설치광처럼 블록 경로·벽 차폐를 추적하지 않습니다. lightmap이 광원 종류를 구분하지 않아 다른 발광 블록도 같은 색 보정을 받습니다. 발광부 텍스처는 색 보정에서 제외합니다. 최종 톤 매핑·안개 때문에 표시 명도는 다소 달라질 수 있습니다. 추가 버퍼와 각 수광 패스의 lightmap 샘플 2회, bloom 마스크 샘플 5회, composite2 샘플 1회의 FPS 영향은 게임에서 확인해야 합니다.

## Sky / Fog Layout

- `gbuffers_skybasic`: 기본 하늘 색을 `lib/sky.glsl`의 공통 sky color로 출력
- `gbuffers_clouds`: 바닐라 구름 texture alpha를 유지하면서 RGB를 sky color 체계로 보정
- `gbuffers_skytextured`: 해, 달, 별 texture를 sky color 기반으로 tint
- `composite2.fsh`: 지형 fog를 `fogColor` uniform 대신 `getSkyFogColor()` 기반으로 적용
- 렌더 거리 끝의 fog와 별도로, 실제 그림자 범위에 맞춘 블록 거리 대기 연무(`AERIAL_FOG_STRENGTH`)를 같은 fog 색으로 합성. 물속 시점에는 적용하지 않음
- `depth >= 1.0` 하늘 영역에는 별도 fog 덧칠을 최소화해 하늘 층 분리를 줄임

## Shadow Status

현재 그림자 구현은 실험 단계입니다.

구현된 부분:

- `shadowtex0`, `shadowModelView`, `shadowProjection` 기반 shadow map sampling
- `SHADOW_MODE = 0`: 중심 1곳과 고정 Poisson 8곳, 총 9개 필터 위치의 PCF
- `SHADOW_MODE = 1`: 8-sample blocker search 후 같은 9개 위치로 필터링하는 PCSS. blocker를 찾지 못하면 PCF로 대체
- `shadowMapResolution = 2048` 기본값, 1024~8192 선택 가능(6144/8192는 고비용 실험용)
- `shadowDistance = 256.0` 기본값, 게임 내 셰이더 옵션에서 32~512블록으로 조절 가능
- 자동 거리: 로더의 그림자 투영은 항상 `shadowDistance`를 덮으므로, `shadow.vsh`와 composite2 샘플링이 같은 배율(`shadowDistance / 실제 범위`)로 clip 좌표를 확대해 실제 범위에 맞춥니다. bias도 같은 배율을 반영합니다. 그림자 caster는 로더가 여전히 `shadowDistance` 반경까지 렌더링하므로, 렌더 거리가 길 때 성능이 부족하면 `shadowDistance` 자체를 낮춥니다.
- `shadowDistanceRenderMul = 1.0`으로 그림자 caster를 `shadowDistance` 안에서만 렌더링
- `shadowIntervalSize = 8.0`
- 위 설정과 그림자 왜곡 함수는 `lib/shadow_settings.glsl`에 선언하고 shadow/composite2 패스에서 공유
- 플레이어 중심 그림자 왜곡(`SHADOW_DISTORTION = 0.85`): 그림자 맵 해상도를 가까운 곳에 몰아 줍니다. 2048·160블록 기준 한 텍셀은 플레이어 근처 약 0.02블록, 80블록 거리 약 0.34블록, 범위 끝 약 1블록입니다. bias는 위치별 텍셀 크기에 맞춰 조정합니다.
- 실제 그림자 범위의 72~94% 구간에서 플레이어 기준 원형으로 그림자를 줄여, 그림자 범위가 사각형으로 끊기지 않게 함. 비 노출 판정도 같은 감쇠를 사용
- nearest 깊이 샘플을 비교한 뒤 결과를 bilinear 보간해 깊이 경계의 가짜 표면과 텍셀 단위 튐 완화
- 햇빛을 받는 블록 면은 샘플마다 면의 기울기에 맞춘 깊이와 비교해, 빛이 비스듬히 스치는 벽의 줄무늬와 이동 중 일렁임을 줄임. 빛과 거의 평행한 벽(정오의 동·서쪽 벽 등)은 고른 절반 그늘을 거쳐 서서히 전환
- 식물·물·엔티티처럼 축에 맞지 않는 면은 화면 미분 대신 world normal과 실제 광원 방향·투영 크기로 제한된 slope bias 계산
- 낮은 wet response 재질도 그림자를 받도록 receiver 존재 여부와 wet response 강도 분리
- shadow tint와 rain/weather fade
- 시각 구간 대신 실제 광원(해/달) 고도로 그림자 강도를 줄여, 광원이 지평선에 가까울 때와 해·달 전환 시점에 그림자가 0이 되도록 함. 달 그림자는 0.42배
- screen-space contact shadow
- normal buffer 기반 terrain form lighting
- shadow pass의 기본 alpha cutout 및 water/lava caster 제외
- foliage/crop/glass material의 dithered partial caster rule. 풀·꽃·두 칸 식물은 `PLANT_SHADOW_OPACITY`(기본 1.0, 텍스처 모양 그대로)를 사용
- 물 밖에서 얕은 물을 볼 때 바닥(수초·다시마·물가 지형)의 그림자를 수심에 따라 섞음. 2블록 이하는 바닥 그림자를 그대로, 12블록 이상은 수면 그림자만 사용
- material mask 기반 wet/water/lava shadow tint 및 강도 보정
- 플레이어 거리에 따라 바뀌던 PCF/PCSS 필터 반경과 그림자 농도 보정을 제거해 이동에 따른 필터·농도 변화 완화
- `ENABLE_CONTACT_SHADOWS = 0` 기본값으로 screen-space 그림자 이동감 최소화
- texture-coordinate 기반 partial caster dither로 shadow reprojection crawling 완화
- terrain-only PCSS penumbra 기반 soft shadow 표현력 복구
- 플레이어 거리별 필터 반경·농도 보정을 제거하고 광원 공간의 blocker/receiver 간격으로 PCSS 반경 계산
- 실제 shadowModelView 광원 방향으로 표면 음영과 sky tint 계산, 시선 각도에 따른 form shadow 감쇠 제거
- 그림자 강도 0.94와 tint 밝기 배율 0.62로 그림자 명도 감소, 어두운 재질 보호 유지

근사·제한: 그림자는 카메라를 중심으로 한 단일 shadow map을 사용합니다. 카메라가 `shadowIntervalSize` 8블록 경계를 넘을 때마다 맵이 재투영되고, 텍셀 해상도와 맵 가장자리 fade, `shadowDistance`로 정해지는 가시 범위의 한계가 남아 있습니다. 따라서 이동 중 그림자 경계가 전혀 변하지 않는 것은 아니며, 변경의 시각 품질은 게임에서 확인해야 합니다. 기존 옵션 파일에 `SHADOW_MODE = 1`이 저장되어 있다면 안정성 비교 시 `0`으로 바꿉니다.

`shadowDistance`는 그림자 투영 범위를 넓히며, Minecraft의 청크 렌더 거리를 늘리지는 않습니다. 청크 렌더 거리와 광원 각도, 거리 감쇠에 따라 실제 보이는 그림자 범위는 설정값보다 짧습니다. 왜곡 덕분에 가까운 그림자는 범위를 넓혀도 선명하게 유지되지만, 먼 그림자는 텍셀이 커서 덜 선명합니다. 먼 그림자가 거칠면 `shadowMapResolution`을 올리고, 그림자 패스가 무거우면 `shadowDistance`를 줄입니다. 그림자 범위 밖 지형은 대기 연무로 대비를 낮춰 경계를 가립니다. 실제 FPS와 시각 품질은 게임에서 확인해야 합니다.

각 필터 위치는 주변 깊이 4개를 비교한 뒤 bilinear 보간하므로, PCF 필터당 9개 위치 × 4회 = 최대 36회, 비 노출 판정당 최대 24회의 깊이 읽기를 사용합니다. 비 노출 판정은 비가 올 때만 실행합니다. PCSS 선택 시 blocker 탐색 8회가 추가됩니다. 실제 GPU 비용과 FPS는 게임에서 확인해야 합니다.

향후 기획:

- torch 등 emissive block에 대한 더 정교한 caster rule
- 실제 cascade shadow map 기반 장거리 안정화
- 별도 colored shadow buffer 기반 translucent/colored shadow
- 재질별 shadow tint 세분화
- 더 정확한 directional BRDF 조명 반응

## Water Status

구현된 부분:

- `colortex2.a` water mask 기반 물 표면 효과
- `lib/water_waves.glsl`의 월드 좌표 기반 물결: 방향·파장이 다른 사인파 5개를 합쳐 블록마다 반복되지 않음. 물 패스가 노멀 버퍼에 기록하고 SSR도 같은 노멀을 사용. 24~96블록에서 물결을 35%까지 줄여 먼 수면의 반짝임을 억제하고, 폭포는 세로로 늘인 무늬가 아래로 흐름. 색유리·얼음은 평평한 면 노멀 유지
- sky/Fresnel/roughness/flow 기반 안정 물 반사
- 수평 물 전용 low-cost mirrored screen fallback (현재 화면을 뒤집어 읽는 근사이며, 반사 장면을 별도로 렌더링하는 planar reflection이 아님)
- `WATER_REFLECTION_MODE = 1`에서 안정 반사 대신 water SSR 사용, 실패 시 하늘 반사색으로 대체
- 24-step SSR ray march(첫 보폭 0.3블록, 매 단계 1.18배로 늘려 약 85블록까지 탐색, 보폭에 비례한 hit 두께)와 6-step binary refinement. 반사를 계산하는 수면보다 0.05블록 넘게 높은 장면만 반사 대상으로 인정해 수면이 자신을 반사하지 않게 함
- 실제 해·달 방향(`shadowModelView`)의 물결 반짝임. 그림자 안·비 올 때·광원이 지평선 근처일 때 줄어들고 달빛은 0.42배
- 9-tap roughness blur 기반 SSR reflection filtering
- 물 표면과 depthtex1 불투명 바닥의 world-space 높이 차이에 기반한 수심별 alpha/반사/색 흡수
- `WATER_REFRACTION = 1`: `deferred`가 복사한 불투명 장면(`colortex6`)을 물결 노멀로 비틀어 읽고, 시선 방향의 물속 경로 길이에 따라 채널별로 흡수합니다(Beer–Lambert). 흡수 계수는 모든 채널 공통 0.15/블록에 바이옴 물색(정점 색)의 부족한 채널을 더해, 늪은 탁하고 따뜻한 바다는 맑게 보입니다. 일그러짐은 수심 3블록까지 커지고 거리에 따라 줄며, 물보다 앞에 있는 물체를 읽게 되면 비틀지 않은 바닥으로 대체합니다. 수면에는 최소 15%의 물색이 남습니다. 물속에서 수면을 올려다볼 때는 아직 기존 alpha 합성입니다.
- 물속 시점(`isEyeInWater == 1`)에서는 지상 안개·대기 연무 대신 거리 기반 채널별 흡수 안개를 적용합니다. 색과 맑기는 바닐라가 바이옴별로 주고 경계에서 섞어 주는 물속 안개색(`fogColor`)의 색상에서 얻습니다. 파랑 비중이 낮은 물(늪 등)은 가시거리를 0.4배로 줄입니다. 기본값에서 맑은 바다는 10블록에서 빨강·초록 약 42%, 파랑 약 67%가 남고, 40블록에서 파랑 약 20%가 남습니다. 바닐라 물속 안개색은 거의 순수한 파랑이라 그대로 쓰면 검게 보이므로, 물빛은 그 색상을 흰색 쪽으로 35% 밝힌 뒤 사용합니다. 물빛 밝기는 낮/밤과 눈 위치의 하늘빛(`eyeBrightnessSmooth`)을 따라 깊거나 덮인 곳에서 어두워지며, 밤은 낮의 15%, 하늘빛이 없는 곳은 30%까지 내려갑니다.
- `UNDERWATER_BRIGHTNESS`: 물속에서 보이는 물빛 밝기, `0.25`~`4.0`, 기본값 `1.0`
- 폭포/수직 물기둥의 flow/absorption 중심 표현

향후 기획:

- 별도 reflected scene texture 기반 진짜 planar reflection
- loader별 reflection/depth buffer 지원 여부 확인
- 해안 절벽·바닥 미노출 상황의 수심 근사 개선과 underwater absorption
- SSR edge artifact 및 disocclusion 처리 고도화

### Shallow / Deep Water

수평 수면을 물 밖에서 볼 때 얕은 물은 바닥이 잘 보이도록, 깊은 물은 물 색과 반사가 강하게 보이도록 설정합니다. 기본값은 다음과 같습니다.

| 추정 수심 | 기본 alpha (불투명도) | 반사 강도 입력값 |
|---|---|---|
| 2블록 이하 | 0.35 | 0.25 |
| 2~12블록 | smoothstep 보간 | smoothstep 보간 |
| 12블록 이상 | 0.70 | 0.60 |

값은 `shaders/lib/water_depth.glsl`에 모았습니다. `WATER_REFLECTION_INTENSITY = 0.6`일 때 표의 반사 입력값을 사용하며, 기존 옵션을 바꾸면 얕은 물과 깊은 물의 강도가 함께 조절됩니다. 최종 반사율은 Fresnel과 수면 방향 등의 감쇠를 거칩니다. alpha에는 시선 각도에 따라 최대 0.06이 추가됩니다.

수심은 같은 화면 픽셀의 물 표면과 불투명 바닥을 복원한 뒤 수직 높이 차이로 추정합니다. 카메라와 물의 거리를 수심으로 사용하지 않습니다. 강/바다 바이옴을 판별하는 기능은 아니며, 깊은 강도 깊은 물로 표현합니다. 바닥이 렌더 거리 밖이거나 미노출이면 깊은 물로 처리합니다. 시선이 해안 절벽이나 물 밖의 지형을 가리키는 경우 정확한 수직 수심과 다를 수 있습니다.

폭포와 물속 시점은 수평 수면용 수심 보간을 생략하고 alpha 0.45를 사용합니다. 물속에서 수면 아랫면을 볼 때는 하늘색 안정 반사·SSR·물 패스의 하늘 하이라이트를 적용하지 않습니다. 굴절 창(Snell's window)과 전반사 표현은 아직 구현하지 않았습니다. 물의 추가 깊이 읽기는 수심 계산이 필요한 픽셀에서 gbuffers_water와 composite2에 각각 1회입니다. 반투명 패스의 `colortex2`·`colortex3` alpha는 소유 표시로 씁니다. 물은 1을 써서 바닥 데이터를 교체하고, 색유리·얼음 같은 다른 반투명 블록은 0을 써서 뒤 지형의 마스크와 normal을 그대로 둡니다. 그래서 물 alpha가 작아도 데이터가 섞이지 않습니다. 색유리·얼음 뒤 지형의 그림자는 유리 면이 아니라 `depthtex1`의 불투명 지형 위치에서 계산합니다. 손·엔티티 패스(`gbuffers_hand`, `gbuffers_hand_water`, `gbuffers_entities`)는 이 blending을 끄고 빈 마스크로 덮어써서, 뒤 지형의 그림자·용암 발광이 1인칭 팔이나 엔티티에 비치지 않게 합니다. 게임 컴파일·시각 비교·FPS 검증은 아직 필요합니다.

## Lava Emission

용암은 lightmap 감쇠를 받지 않으며, 텍스처의 밝은 부분을 중심으로 자체 발광을 강화합니다. 최종 발광은 날씨·그림자 보정 이후, 안개·톤 매핑 이전에 적용됩니다.
용암 마스크만 추출하는 추가 9-tap bloom으로 주황빛이 주변 화면에 퍼집니다. 실제 주변 블록에 대한 광원 추적이나 간접 조명은 구현하지 않습니다.

- `LAVA_EMISSION_INTENSITY`는 `0.0`부터 `2.0`까지 조절합니다. `0.0`은 추가 자체 발광과 전용 bloom을 끄며, 용암의 기본 자체 조명과 일반 bloom은 유지됩니다.
- `BLOOM_INTENSITY`는 용암을 포함한 전체 bloom의 최종 합성 강도입니다. `0.0`이면 빛 번짐만 꺼지고 용암 자체 발광은 유지됩니다.
- 용암 전용 halo는 화면 픽셀 기준이며, 활성화 시 composite에 6회, composite1에 3회의 texture sampling이 추가됩니다. 해상도·장면에 따른 시각 품질과 성능은 게임에서 확인해야 합니다.

## Crash / Stability Debug

NeOculus/Embeddium 환경에서 특정 후처리 조합이 GPU/드라이버 쪽 불안정을 만들 수 있다고 의심되어, 최근 기능은 옵션으로 분리했습니다. 크래시의 실제 원인은 게임 로그로 확인되기 전까지 확정하지 않습니다.

크래시가 의심될 때 권장 테스트 순서:

1. `ENABLE_WET_SCREEN_REFLECTIONS = 0`
2. `ENABLE_WATER_SURFACE = 0`
3. `ENABLE_CONTACT_SHADOWS = 0`
4. `ENABLE_NORMAL_FORM_LIGHTING = 0`

## Status

아직 개발 중인 셰이더팩입니다. 핵심 후처리, 하늘/fog 통합, 젖은 표면, 물 표현, PCSS 그림자, contact shadow, normal buffer 기반 지형 조명은 구현되어 있지만 실제 게임 내 낮, 밤, 동굴, 비, 네더, 엔드 환경에서 추가 튜닝이 필요합니다.

## 검증 상태

- 2026-10-31 횃불 변경은 Windows, GTX 1650 Max-Q, NVIDIA 617.42의 OpenGL 4.6 컨텍스트에서 기본·PCSS/SSR/contact shadow·효과 비활성 세 조합, 총 36개 프로그램의 컴파일·링크를 통과했습니다. 이전 Iris 오류를 일으킨 clear-color 지시문의 네 인자 형식과 버퍼 연결도 정적으로 검사했습니다. 실제 Iris 재로드, 바닐라 밝기 비교와 FPS 측정은 미실행입니다.
- 최근 그림자·물 수심·용암 발광·버퍼 형식 변경은 정적 검사(include 경로, 패스 인터페이스, 옵션 연결)만 마쳤습니다. 게임 컴파일, 화면 비교와 FPS 측정은 아직 하지 않았습니다.
- 안정성 향상과 색 층 분리 완화는 품질 목표이며, 아직 게임에서 비교 검증하지 않았습니다.
- 호환성은 실제로 확인한 Minecraft·로더·GPU/드라이버 조합에 대해서만 이 절에 기록합니다. 현재 기록된 확인 조합은 없습니다.

## License

S-Shader의 자체 제작 코드에는 MIT License가 적용됩니다. 자세한 내용은 [LICENSE](LICENSE) 파일을 참고하세요. 외부 코드나 에셋을 포함하는 경우 해당 저작권자의 라이선스와 고지도 별도로 준수해야 합니다.

## Minecraft 정책 안내

S-Shader의 코드 라이선스와 Minecraft의 이용 정책은 별개입니다. Minecraft와 관련된 이용·배포에는 [Minecraft EULA](https://www.minecraft.net/en-us/eula)와 [Minecraft Usage Guidelines](https://www.minecraft.net/en-us/usage-guidelines)를 확인하고 준수해야 합니다.

- 셰이더팩만 배포하며, Minecraft 게임 파일이나 셰이더팩을 포함한 수정된 게임 클라이언트·서버를 함께 재배포하지 않습니다.
- Minecraft의 이름·브랜드·에셋에 관한 권리는 Mojang 및 Microsoft에 있습니다. MIT License는 이들에 대한 사용 권한을 부여하지 않습니다.
- 배포·소개 페이지에서도 비공식 프로젝트임을 표시하고, 공식 제품이나 승인된 프로젝트로 오인하게 하는 이름·로고·표현을 사용하지 않습니다.
- MIT License의 상업적 이용 허용은 Minecraft 관련 판매·수익화를 승인한다는 뜻이 아닙니다. 판매나 수익화를 검토할 때는 적용되는 공식 정책과 허용 범위를 별도로 확인해야 합니다.

이 안내는 MIT License에 추가 제한을 붙이거나 공식 정책을 대체하는 문서가 아닙니다. 정책은 변경될 수 있으므로 이용·배포 시 위 공식 링크의 최신 내용을 확인해야 하며, 안내 문구만으로 정책 준수가 보장되는 것은 아닙니다.
