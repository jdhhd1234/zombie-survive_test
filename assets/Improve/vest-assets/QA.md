# 전술 RTS 방탄복 5종

[Blender 원본](Tactical_Vests.blend)의 모델별 장면에서 앞판과 등판, 어깨 덮개, 허리 둘레, 스트랩을 개별 편집할 수 있다. `00 | Vest Catalog`는 [비교 이미지](Vest_Preview.png)를 렌더링한 장면이다. 실루엣은 IBA의 OTV, IOTV Gen III, MSV Gen II, 6B23, 6B43의 공개 외형을 참고했다. IOTV와 6B43에는 사선에서 보이는 어깨 덮개와 하단 플랩을 포함했다. 천 패턴은 5종 모두 새로 만들었다.

| 모델 | GLB 삼각형 | 폭 × 깊이 × 높이 (mm) |
|---|---:|---:|
| [IBA](glb/IBA.glb) | 2,886 | 482.1 × 323.2 × 506.8 |
| [IOTV](glb/IOTV.glb) | 3,722 | 557.5 × 356.9 × 647.4 |
| [MSV](glb/MSV.glb) | 2,350 | 490.0 × 331.4 × 475.0 |
| [6B23](glb/6B23.glb) | 2,064 | 482.0 × 321.6 × 534.8 |
| [6B43](glb/6B43.glb) | 3,798 | 557.5 × 359.6 × 668.1 |

치수는 외부 부품까지 포함한 게임 모델의 경계 상자다. 각 GLB에 정적 메시 1개, PBR 재질 1개와 1024 × 1024 Base Color 아틀라스를 담았다. 공통 피벗은 몸통 중앙 `(0, 0, 0)`이고 단위는 미터다. Blender는 위 `+Z`·앞 `-Y`, GLB는 위 `+Y`·앞 `+Z`다.

## 검수

- Blender 5.2.2 LTS에서 원본을 다시 열고 최종 GLB 5개를 각각 빈 장면에 재가져왔다. 원본과 삼각형 수 및 경계 상자가 일치했고 피벗, 축 변환, UV, 내장 이미지 크기를 확인했다.
- 스킬의 `check_glb.py --max-triangles 4000 --self-contained` 검사에서 5개 모두 통과했다. GLB마다 프리미티브, 재질, 내장 이미지는 각각 1개다.
- 직교 카메라의 전후 사선에서 여밈, 슬롯, 웨빙과 플랩을 비교했다. 하향각 50°에서 64px와 32px로 확인했다. 32px에서는 주로 색과 바깥 윤곽이 남는다.
- 대상 게임 엔진 임포트와 캐릭터 리그 장착은 미검증이다.

## 재생성

이 폴더에서 Blender 5.2.2 LTS로 아래 명령을 실행하면 원본, GLB 5개, 비교 이미지가 생성된다.

```powershell
blender --background --python-exit-code 1 --python build_vests.py -- --render
```

외형 참고 자료. [IBA](https://www.flickr.com/photos/usaasc/8583133451/), [IOTV Gen III](https://www.benning.army.mil/tenant/LRC/content/pdf/IOTV%20GEN%20III%20TM%2010-8470-210-10.pdf#page=1), [MSV Gen II](https://www.armorexpress.com/product/msv-gen-ii/), [6B23](https://commons.wikimedia.org/wiki/Category%3A6B23_vest), [6B43](https://commons.wikimedia.org/wiki/File%3A%D0%9E%D0%A8%D0%91_6%D0%9143.jpg)
