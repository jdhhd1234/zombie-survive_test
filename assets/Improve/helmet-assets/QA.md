# 전술 RTS 헬멧 5종

[Blender 원본](Tactical_Helmets.blend)에는 헬멧마다 장면 하나가 있다. 해당 장면에서 쉘, 림, 내피, 스트랩, 외부 부품을 개별 편집할 수 있다. `00 | Helmet Catalog`는 [비교 이미지](Helmet_Preview.png)를 렌더링한 장면이다.

| 모델 | GLB 삼각형 | 폭 × 깊이 × 높이 (mm) |
|---|---:|---:|
| [ACH](glb/ACH.glb) | 2,448 | 252.4 × 288.9 × 279.9 |
| [ECH](glb/ECH.glb) | 2,644 | 258.6 × 296.0 × 281.9 |
| [IHPS](glb/IHPS.glb) | 2,604 | 263.8 × 291.2 × 281.9 |
| [6B47](glb/6B47.glb) | 2,600 | 251.3 × 292.8 × 272.9 |
| [6B27](glb/6B27.glb) | 2,268 | 256.6 × 304.3 × 273.9 |

치수에는 턱끈과 외부 부품이 포함된다. 참고 사진을 바탕으로 RTS 화면용 비율과 색상을 정했고, IHPS 천 위장 패턴을 새로 만들었다. 각 GLB에는 정적 메시 1개, PBR 재질 1개, 512 × 512 Base Color 아틀라스가 들어 있다. 공통 피벗은 머리 부착 기준면의 중앙 `(0, 0, 0)`이다. 단위는 미터이고 Blender는 위 `+Z`·앞 `-Y`, GLB는 위 `+Y`·앞 `+Z`다.

## 검수

- Blender 5.2.2 LTS에서 원본을 다시 열고 GLB 5개를 각각 빈 장면에 재가져왔다. 원본과 재가져온 메시의 치수·삼각형 수가 일치했고, 원점과 UV 및 내장 텍스처를 확인했다.
- 스킬의 `check_glb.py --max-triangles 4000 --self-contained` 검사에서 5개 모두 통과했다. GLB별로 메시, 프리미티브, 재질, 내장 이미지가 각각 1개인지 확인했다.
- 50° 직교 사선과 오른쪽 측면에서 윤곽과 레일을 비교했다. 64px에서는 색과 위장 패턴, 주요 부품이 읽힌다. 32px에서는 색과 큰 윤곽이 주로 읽히며 ACH와 ECH의 형태 차이는 작다.
- 대상 게임 엔진 임포트와 캐릭터 머리 소켓 장착은 미검증이다.

## 재생성

이 폴더에서 Blender 5.2.2 LTS로 다음 명령을 실행하면 원본, GLB 5개와 미리보기 이미지를 다시 생성한다.

```powershell
blender --background --python-exit-code 1 --python build_helmets.py -- --render
```

외형 참고 자료. [ACH 현장 사진](https://home.army.mil/hawaii/2417/5745/8171/AASLT_Packing_List_Photos.pdf#page=10), [ECH 미 육군 자료](https://cpeground.army.mil/Equipment/Equipment-Portfolio/PM-SSV-Portfolio/Enhanced-Combat-Helmet/), [IHPS 미 육군 자료](https://cpeground.army.mil/Equipment/Equipment-Portfolio/PM-SSV-Portfolio/Integrated-Head-Protection-System/), [6B47 쉘 사진](https://commons.wikimedia.org/wiki/File:Russian_6B47_Helmet_without_Cover_Left_Side.jpg), [6B27 외형과 내피 사진](https://forum.guns.ru/forummessage/374/2868444.html)
