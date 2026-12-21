# 전술 RTS 야전복 2종

[Blender 원본](Tactical_Uniforms.blend)의 `US_ACU`와 `RU_VKBO` 장면에서 상의, 바지, 주머니 및 부착물을 개별 편집할 수 있다. `00 | Uniform Catalog`는 [비교 이미지](Uniform_Preview.png)를 렌더링한 장면이다. 두 세트 모두 상의와 바지로 구성했다. 미군 ACU는 기울어진 가슴 주머니와 낮은 입식 칼라, 러시아군 VKBO 하계형은 접은 칼라와 팔꿈치 덧댐을 표현했다. 위장무늬는 RTS용으로 새로 제작했다.

| 모델 | GLB 삼각형 | 폭 × 깊이 × 높이 (mm) |
|---|---:|---:|
| [미군 ACU](glb/US_ACU.glb) | 3,680 | 1009.8 × 286.3 × 1452.0 |
| [러시아군 VKBO](glb/RU_VKBO.glb) | 3,652 | 1015.2 × 282.9 × 1442.5 |

삼각형 수와 치수는 상의와 바지, 부착물을 모두 포함한다. 각 GLB는 정적 메시 1개, PBR 재질 1개와 내장 1024 × 1024 Base Color 아틀라스로 구성했다. 두 세트는 공통 A포즈와 미터 단위를 사용한다. 피벗은 발뒤꿈치 사이의 지면 원점 `(0, 0, 0)`이다. Blender는 위 `+Z`·앞 `-Y`, GLB는 위 `+Y`·앞 `+Z`다.

## 검수

- Blender 5.2.2 LTS에서 원본을 다시 열고 두 GLB를 각각 빈 장면에 재가져왔다. 원본과 삼각형 수 및 경계 상자가 일치했고, 피벗과 축, UV, 내장 텍스처 크기를 확인했다.
- 원본에서 상의와 바지의 주 메시가 각각 연결되어 있는지 확인했다. 상의는 목·소매·밑단, 바지는 허리·발목에 개구부를 두었다.
- 스킬의 `check_glb.py --max-triangles 4000 --self-contained` 검사에서 두 파일이 모두 통과했다. 전후 사선에서 칼라와 주머니를 비교했고 50° 직교 RTS 카메라에서 64px 및 32px 견본을 확인했다.
- 기존 방탄복과의 실제 장착, 캐릭터 스킨 변형 및 엔진 임포트는 미검증이다.

## 재생성

이 폴더에서 Blender 5.2.2 LTS로 아래 명령을 실행하면 원본, GLB 2개와 비교 이미지가 생성된다.

```powershell
blender --background --python-exit-code 1 --python build_uniforms.py -- --render
```

외형 참고 자료. [미 육군 ACU](https://cpeground.army.mil/Equipment/Equipment-Portfolio/PM-SSV-Portfolio/Army-Combat-Uniform/), [ACU 상의와 바지 사진](https://www.servicewearapparel.com/wp-content/uploads/2025/01/2025_Propper-Full-Line1-web.pdf#page=30), [러시아군 VKBO 하계형](https://www.russka-store.com/product-page/summer-suit-yudashkin-vkpo-vkbo-russian-army-original)
