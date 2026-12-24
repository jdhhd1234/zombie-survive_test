# ZUnion 대규모 유닛 렌더링 기술문서

MultiMesh와 강한 LOD로 웹 브라우저에서 수천 유닛을 그리기 위한 설계 문서다. 게임 기획은 [GAME_INTRODUCE.md](GAME_INTRODUCE.md)를 참고한다.

## 1. 목표와 전제

| 항목 | 내용 |
|------|------|
| 엔진 | Godot 4.7, Compatibility 렌더러 |
| 배포 | WASM, WebGL 2.0 |
| 동시 표시 유닛 | 최대 4,372 (LOD별 상한의 합) |
| 유닛 삼각형 예산 | 프레임당 약 31만 tris |
| 유닛 드로우 콜 예산 | 프레임당 40회 이하 |
| 목표 프레임 | 60 FPS (기준 기기 미정) |

캐릭터 최대치인 4,200 tris로 4,372 유닛을 모두 그리면 약 1,836만 tris다. 이 설계는 이를 약 1.7%로 줄인다.

### 핵심 결정

1. 유닛마다 Node를 만들지 않는다. 유닛은 C++ 배열의 데이터이며, 화면에는 MultiMesh로만 나타난다.
2. `Skeleton3D`를 쓰지 않는다. 애니메이션은 본 행렬 텍스처로 구워 정점 셰이더에서 재생한다.
3. LOD는 거리가 아니라 **화면상의 높이(px)** 로 정한다. 줌과 해상도가 바뀌어도 기준이 유지된다.
4. LOD마다 **개수 상한**을 둔다. 유닛이 한곳에 몰려도 삼각형 수가 예산을 넘지 않는다.

## 2. MultiMesh의 제약과 대응

| 제약 | 대응 |
|------|------|
| 인스턴스별 LOD가 없다. 자동 LOD는 MultiMesh 전체에 하나만 적용된다. | LOD별로 MultiMesh를 나누고 C++에서 유닛을 배정한다. |
| 인스턴스별 프러스텀 컬링이 없다. | C++에서 컬링한 뒤 보이는 유닛만 버퍼에 쓴다. |
| 인스턴스별 스켈레톤 애니메이션이 없다. | 본 행렬 텍스처와 `INSTANCE_CUSTOM`을 사용한다. |
| 버퍼를 일부만 올릴 수 없다. | 버퍼 용량을 단계적으로 늘리고 `visible_instance_count`로 그릴 수를 제한한다. |

## 3. LOD 단계

| LOD | 화면상 높이 | 메시 | 상한 | 최대 tris | 애니메이션 |
|-----|-------------|------|------|-----------|------------|
| 0 | 200px 이상 | 4,200 tris | 12 | 50,400 | 본 2개, 프레임 보간 |
| 1 | 90px 이상 | 1,200 tris | 60 | 72,000 | 본 2개, 프레임 보간 |
| 2 | 35px 이상 | 350 tris | 300 | 105,000 | 본 1개, 보간 없음 |
| 3 | 14px 이상 | 80 tris | 1,000 | 80,000 | 본 1개, 보간 없음 |
| 4 | 14px 미만 | 임포스터 2 tris | 3,000 | 6,000 | 아틀라스 프레임 |
| 합계 | | | 4,372 | 313,400 | |

픽셀 기준과 상한은 시작값이며, 기준 기기에서 측정한 뒤 조정한다.

### 배정 규칙

- 화면상 높이는 `유닛 높이 × 뷰포트 높이 ÷ (2 × tan(수직 FOV ÷ 2) × 카메라 깊이)`로 구한다. 직교 카메라를 선택하면 식을 바꿔야 한다.
- 화면에서 큰 유닛부터 배정한다. 상한이 차면 한 단계 낮은 LOD로 내린다.
- LOD 4까지 차면 가장 작게 보이는 유닛부터 그리지 않는다. 시뮬레이션은 계속된다.
- 경계에서 깜빡이지 않도록 LOD를 유지할 때는 기준의 85%, 올라갈 때는 115%를 적용한다.
- LOD 사이의 크로스페이드는 쓰지 않는다. 전환 중인 유닛을 두 번 그려야 하기 때문이다.

### 메시 제작 규칙

- LOD 0~3은 **같은 스켈레톤과 같은 본 순서**를 쓴다. 그래야 애니메이션 텍스처 하나를 공유할 수 있다.
- 본은 30개 이하로 제한한다. 손가락과 얼굴 본은 만들지 않는다.
- 유닛 하나는 표면(surface) 하나, 머티리얼 하나로 만든다. 표면이 늘면 드로우 콜도 늘어난다.
- 무기와 장비는 유닛 메시에 합친다. LOD 3에서는 실루엣만 남긴다.
- LOD 2 이하는 자동 감소 결과를 그대로 쓰지 말고 실루엣을 직접 확인한다.
- 임포트할 때 Godot의 자동 LOD 생성은 끈다. 직접 만든 LOD와 중복된다.

## 4. 데이터 흐름

```
시뮬레이션 (고정 틱, C++)
  → 위치 보간
  → 프러스텀 컬링, 화면상 높이 계산
  → LOD 배정
  → (유닛 종류, LOD)별 버퍼 작성
  → RenderingServer::multimesh_set_buffer()
  → RenderingServer::multimesh_set_visible_instances()
```

- 시뮬레이션은 초당 10~20회, 렌더링 갱신은 매 프레임 실행한다.
- MultiMesh는 (유닛 종류 × LOD)마다 하나다. 유닛 7종이면 최대 35 드로우 콜이다.
- 같은 종류 안의 차이는 메시를 늘리지 않고 색조 번호로 표현한다.
- 버퍼는 C++에서 작성한다. GDScript에서 유닛을 하나씩 순회하지 않는다.
- 유닛 수가 변할 때마다 버퍼를 다시 할당하지 않는다. 용량이 부족할 때만 2배로 늘린다.
- CPU에서 컬링하므로 `custom_aabb`를 작전 지역 전체로 지정해 엔진의 재계산과 잘못된 컬링을 막는다.

### 인스턴스 버퍼

`TRANSFORM_3D`와 `use_custom_data`를 켜고 인스턴스 색상은 쓰지 않는다. 인스턴스당 float 16개(64바이트)이며, 4,372 유닛이면 약 280KB다.

| 위치 | 내용 |
|------|------|
| 0~3 | basis X행, origin.x |
| 4~7 | basis Y행, origin.y |
| 8~11 | basis Z행, origin.z |
| 12 | 애니메이션 프레임 A |
| 13 | 애니메이션 프레임 B |
| 14 | A와 B의 보간 비율(0~1) |
| 15 | 색조 번호 |

재생 시간은 CPU에서 프레임 번호로 바꿔 전달한다. Compatibility 렌더러는 custom 값을 16비트 float로 다룰 수 있으므로, 정수가 정확히 표현되는 2,048 이하로 프레임 번호를 제한한다.

## 5. 애니메이션 텍스처

| 항목 | 내용 |
|------|------|
| 형식 | `RGBAH` (16비트 float), 압축과 밉맵 없음 |
| 가로 | 본 수 × 3 (3×4 행렬의 각 행) |
| 세로 | 모든 클립의 프레임을 이어 붙인 수, 최대 2,048 |
| 값 | `본의 포즈 행렬 × 바인드 포즈 역행렬` |
| 예시 크기 | 본 30개 × 300프레임 = 90×300, 약 216KB |

정점 위치를 굽는 방식(VAT)은 쓰지 않는다. LOD마다 텍스처가 따로 필요하고 용량이 커서 웹 다운로드에 불리하다.

베이크는 에디터 도구로 미리 수행한다. 메시에는 `CUSTOM0`에 `(본 A, 본 B, 가중치 A, 가중치 B)`를 `ARRAY_CUSTOM_RGBA_FLOAT` 형식으로 저장한다. 가중치의 합은 1이어야 한다. LOD 2~3은 본 A만 사용하므로 영향이 가장 큰 본을 A에 넣는다.

### 셰이더

`unit_skin.gdshaderinc`

```glsl
uniform highp sampler2D bone_tex : filter_nearest, repeat_disable;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec3 tints[8] : source_color;

varying flat vec3 v_tint;

mat4 read_bone(int bone, int frame) {
	int x = bone * 3;
	vec4 r0 = texelFetch(bone_tex, ivec2(x, frame), 0);
	vec4 r1 = texelFetch(bone_tex, ivec2(x + 1, frame), 0);
	vec4 r2 = texelFetch(bone_tex, ivec2(x + 2, frame), 0);
	return transpose(mat4(r0, r1, r2, vec4(0.0, 0.0, 0.0, 1.0)));
}

mat4 read_pose(vec4 skin, int frame) {
#ifdef UNIT_FAR
	return read_bone(int(skin.x + 0.5), frame);
#else
	return read_bone(int(skin.x + 0.5), frame) * skin.z
			+ read_bone(int(skin.y + 0.5), frame) * skin.w;
#endif
}

void vertex() {
	// INSTANCE_CUSTOM = (프레임 A, 프레임 B, 보간 비율, 색조 번호)
	mat4 pose = read_pose(CUSTOM0, int(INSTANCE_CUSTOM.x + 0.5));
#ifndef UNIT_FAR
	mat4 next_pose = read_pose(CUSTOM0, int(INSTANCE_CUSTOM.y + 0.5));
	pose = pose * (1.0 - INSTANCE_CUSTOM.z) + next_pose * INSTANCE_CUSTOM.z;
#endif
	VERTEX = (pose * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(mat3(pose) * NORMAL);
	v_tint = tints[int(INSTANCE_CUSTOM.w + 0.5)];
}

void fragment() {
	ALBEDO = texture(albedo_tex, UV).rgb * v_tint;
	ROUGHNESS = 1.0;
}
```

`unit_far.gdshader` (LOD 2~3). LOD 0~1용 `unit_near.gdshader`는 `#define` 줄만 뺀다.

```glsl
shader_type spatial;
render_mode specular_disabled;
#define UNIT_FAR
#include "res://unit_skin.gdshaderinc"
```

정점당 텍스처 읽기는 LOD 0~1이 12회, LOD 2~3이 3회다.

## 6. LOD 배정 코드

`unit_lod.hpp`

```cpp
#pragma once

#include <array>
#include <cstdint>
#include <vector>

constexpr int LOD_COUNT = 5;
constexpr std::uint8_t LOD_HIDDEN = 255;

struct LodRule
{
    float minPixels;
    int capacity;
};

struct UnitLodData
{
    std::vector<float> screenPixels; // 화면 밖이면 0
    std::vector<std::uint8_t> lod;   // 이전 프레임 값을 읽고 새 값으로 덮어쓴다
};

class LodSelector
{
public:
    void selectLods(const std::array<LodRule, LOD_COUNT>& rules, UnitLodData& units);

private:
    int findWantedLod(const std::array<LodRule, LOD_COUNT>& rules, float pixels, int previousLod) const;

    std::vector<int> order; // 매 프레임 재할당하지 않도록 보관한다
};
```

`unit_lod.cpp`

```cpp
#include "unit_lod.hpp"

#include <algorithm>

int LodSelector::findWantedLod(const std::array<LodRule, LOD_COUNT>& rules, float pixels, int previousLod) const
{
    for (int lod = 0; lod < LOD_COUNT - 1; ++lod)
    {
        // 경계에서 LOD가 떨리지 않도록 올라갈 때와 내려갈 때의 기준을 다르게 둔다.
        const float hysteresis = previousLod <= lod ? 0.85f : 1.15f;
        if (pixels >= rules[lod].minPixels * hysteresis)
        {
            return lod;
        }
    }
    return LOD_COUNT - 1;
}

void LodSelector::selectLods(const std::array<LodRule, LOD_COUNT>& rules, UnitLodData& units)
{
    order.clear();
    for (int id = 0; id < static_cast<int>(units.screenPixels.size()); ++id)
    {
        if (units.screenPixels[id] > 0.0f)
        {
            order.push_back(id);
        }
        else
        {
            units.lod[id] = LOD_HIDDEN;
        }
    }

    // 화면에서 큰 유닛이 상위 LOD 자리를 먼저 차지한다.
    std::sort(order.begin(), order.end(), [&units](int a, int b)
    {
        return units.screenPixels[a] > units.screenPixels[b];
    });

    std::array<int, LOD_COUNT> used{};
    for (const int id : order)
    {
        int lod = findWantedLod(rules, units.screenPixels[id], units.lod[id]);
        while (lod < LOD_COUNT && used[lod] >= rules[lod].capacity)
        {
            ++lod;
        }

        if (lod == LOD_COUNT)
        {
            units.lod[id] = LOD_HIDDEN;
            continue;
        }

        units.lod[id] = static_cast<std::uint8_t>(lod);
        ++used[lod];
    }
}
```

`screenPixels`와 `lod`의 크기는 항상 유닛 수와 같아야 한다. 새 유닛의 `lod`는 `LOD_HIDDEN`으로 초기화한다.

## 7. 임포스터 (LOD 4)

- 유닛을 8방향에서 미리 렌더링한 아틀라스를 사용한다.
- 대기, 이동, 사망의 3클립을 8프레임씩 담는다. 한 칸이 64×64px이면 192칸, 1024×768 텍스처 하나다.
- 셰이더에서 카메라와 유닛 방향의 각도로 칸을 고른다.
- 알파 블렌딩 대신 `ALPHA_SCISSOR_THRESHOLD`를 사용해 정렬 비용과 순서 문제를 피한다.
- 아틀라스는 실제 카메라의 내려다보는 각도로 굽는다. 카메라 시점이 정해진 뒤 제작한다.

## 8. 그림자와 조명

- 유닛은 실시간 그림자를 만들지 않는다(`SHADOW_CASTING_SETTING_OFF`). 그림자 패스에서 유닛을 다시 그리지 않기 위해서다.
- LOD 0~3은 바닥에 원형 그림자 쿼드를 그린다. MultiMesh 하나, 1 드로우 콜, 최대 2,744 tris다.
- LOD 4에는 그림자를 그리지 않는다.
- 실시간 조명은 방향광 하나를 기본으로 한다. 총구 화염과 폭발은 조명 대신 발광 메시로 표현한다.

## 9. 빌드 환경과 웹 빌드

### 언어별 역할

- **C++ (`native/src/`)**: LOD 배정, 컬링, 대량 배열 처리 등 유닛 수에 비례하는 핵심 연산
- **GDScript (`scripts/`)**: UI, 씬 전환, 입력, 설정 등 나머지
- 두 언어 사이에서는 유닛을 하나씩 넘기지 않고 `PackedFloat32Array` 같은 배열로 한 번에 넘긴다.

### 빌드 명령

| 명령 | 결과 |
|------|------|
| `.\build.ps1` | 에디터용 Windows debug 빌드 |
| `.\build.ps1 web -Serve` | 웹 debug 빌드와 내보내기 후 `http://localhost:8060`에서 실행 |
| `.\build.ps1 web -Release` | 배포용 빌드, 결과물은 `build/web/` |
| `vercel deploy build/web --project zunion --prod` | 위에서 만든 `build/web/`을 Vercel에 정적 파일로 올린다. 처음 한 번은 `--create-if-missing`을 붙인다 |

| 도구 | 버전 | 위치 |
|------|------|------|
| Godot | 4.7.2 (비 Mono) | `build.ps1`의 `-Godot`으로 변경 가능 |
| godot-cpp | 10.0.1-stable (API 4.7) | `native/godot-cpp`, 없으면 자동으로 받음 |
| Emscripten | 4.0.20 | `~/emsdk`, `-Emsdk`로 변경 가능 |

Vercel 서버에서는 Godot과 Emscripten을 빌드하지 않으므로 GitHub 저장소를 연결하지 않고 로컬에서 만든 결과물을 올린다. 스레드를 쓰지 않아 COOP/COEP 헤더는 필요 없다. 파일 하나가 100MB(Hobby 플랜의 한도)를 넘지 않도록 작업용 원본인 `assets/Improve/`는 `export_presets.cfg`에서 내보내기 대상에서 뺐다.

Godot을 업데이트하면 브라우저 콘솔의 `Build configuration`에 표시되는 Emscripten 버전을 확인하고 `build.ps1`도 맞춘다.

### 주의사항

- GDExtension을 쓰려면 웹 내보내기 설정에서 확장 지원(Extensions Support)을 켜야 한다.
- C++ 라이브러리와 내보내기 템플릿의 스레드 설정이 같아야 한다.
- 기본은 **스레드 없는 빌드**로 한다. 스레드 빌드는 서버에 COOP/COEP 헤더가 필요해 배포할 수 있는 곳이 줄어든다.
- Godot 4의 C# 프로젝트는 웹으로 내보낼 수 없다. Mono 에디터를 사용하더라도 C# 스크립트를 추가하지 않는다.

## 10. 검증 현황

2026-12-16, Godot 4.7.2 데스크톱 Compatibility 렌더러, GeForce RTX 4060, 1920×1080에서 임시 메시로 측정했다.

| 구성 | 유닛 | tris | 드로우 콜 | 프레임 시간 |
|------|------|------|-----------|-------------|
| 모두 LOD 0 | 4,372 | 18,362,400 | 1 | 6.50ms |
| LOD 상한 적용 | 4,372 | 310,400 | 5 | 0.41ms |

두 구성 모두 인스턴스 버퍼를 매 프레임 전송했다. 시뮬레이션, 컬링, 지형, 건물, UI는 포함하지 않았다.

**확인함**

- 5장의 셰이더가 컴파일되고, 프레임 선택과 보간이 올바르게 동작한다.
- 6장의 코드가 MSVC C++17에서 컴파일되고, 상한과 히스테리시스가 동작한다. 유닛 5,000개에 약 0.16ms가 걸린다.
- GDExtension 웹 빌드가 Edge(헤드리스)에서 debug와 release 모두 로드되고 LOD 배정 결과가 맞다. 유닛 5,000개에 약 0.3~0.4ms가 걸린다.

2026-12-17, 실제 캐릭터의 애니메이션 베이크를 붙였다.

- `tools/bake_units.gd`가 `assets/models/v2/units/{name}_lod0~3.glb`를 읽어 `baked/`에 본 행렬 텍스처(`{name}_bones.res`)와 CUSTOM0 메시(`{name}_lod{n}.res`)를 만든다. 메시의 메타 `clips`에 동작 표가 들어 있다.
- `assets/shaders/unit_skin.gdshaderinc`, `unit_near.gdshader`, `unit_far.gdshader`가 5장의 셰이더다. 재질 색, 텍스처, 버텍스 색을 함께 쓴다.
- `native/src/unit_animator.*`가 유닛 상태(이동 속도, 병사 상태, 기억한 좀비, 좀비 aggro)로 동작 자리(`POSE_*`)를 고르고 프레임을 진행한다. 이동 동작은 `실제 속도 ÷ 기준 속도`로 재생 속도를 맞춘다. 클립이 없는 자리는 이동 또는 대기로 대신한다.
- 인스턴스 버퍼는 float 16개(변환 12 + 프레임 A, 프레임 B, 보간 비율, 색조)다. 색조는 아직 0이다.
- 보병 18본, 6클립, 230프레임을 데스크톱에서 굽고 LOD 0·3의 재생을 `tests/anim_preview.gd` 캡처로 확인했다. 구운 메시가 없는 종류는 이전 정적 메시를 쓴다.

**확인하지 않음**

- 웹 브라우저, 내장 GPU, 모바일에서의 렌더링 성능
- 애니메이션을 켠 상태의 프레임 시간
- 임포스터 셰이더(측정에는 같은 개수의 2 tris 쿼드에 LOD 2~3 셰이더를 적용했다)

위 수치는 데스크톱 외장 GPU의 결과이므로 웹 성능의 근거로 쓰지 않는다.

## 11. 구현 순서

1. (완료) 웹으로 내보낸 프로젝트에서 GDExtension 호출을 확인한다.
2. 임시 메시로 10장의 측정을 웹 브라우저와 내장 GPU에서 반복하고, LOD 상한을 조정한다.
3. (완료) 캐릭터 하나로 본 텍스처 베이크와 LOD 0~3을 완성한다.
4. 컬링, LOD 배정, 버퍼 작성을 시뮬레이션과 연결한다.
5. 카메라 시점을 확정하고 임포스터를 제작한다.
6. 나머지 유닛을 추가한다.

2단계에서 목표 프레임에 미치지 못하면 LOD 0과 1의 상한부터 줄인다.
