# 전술 RTS 소품 M4A1 · AK‑12

[Blender 원본](Tactical_Rifle_Props.blend)의 모델별 장면에서 외형 파츠를 개별 편집할 수 있다. `00 | Prop Catalog` 장면을 [비교 이미지](Rifle_Preview.png)로 렌더링했다. 두 모델은 공개 사진의 실루엣을 바탕으로 게임 화면에 맞춰 단순화한 정적 외형 소품이다. 총구 끝과 몸체는 닫힌 표면이다.

| 모델 | 조립 GLB | 본체 GLB | 탄창 GLB |
|---|---:|---:|---:|
| M4A1 | [2,652 tris](glb/M4A1.glb) | [2,260 tris](glb/M4A1_Body.glb) | [392 tris](glb/M4A1_Magazine.glb) |
| AK‑12 | [2,636 tris](glb/AK-12.glb) | [2,268 tris](glb/AK-12_Body.glb) | [368 tris](glb/AK-12_Magazine.glb) |

조립 GLB는 본체 메시와 탄창 메시를 별도 노드로 담는다. 탄창을 움직일 때는 `Prop_M4A1_Magazine` 또는 `Prop_AK-12_Magazine` 노드에 키를 준다. Blender 원본에서는 해당 모델 장면의 `M4A1_Magazine` 또는 `AK-12_Magazine` 오브젝트를 사용한다. 분리 파일을 조합할 때는 본체의 `Prop_<모델>_Magazine_Attach`를 탄창의 부모로 지정하고, 탄창의 로컬 위치·회전을 0, 스케일을 1로 둔다.

각 GLB는 PBR 재질 1개와 내장 512 × 512 Base Color 아틀라스를 사용한다. 본체 원점은 손잡이 부근이며, 탄창 원점은 장착 지점에 있다. 단위는 미터이고 Blender는 위 `+Z`·앞 `-Y`, GLB는 위 `+Y`·앞 `+Z`다.

## 검수

- Blender 5.2.2 LTS에서 GLB 여섯 개를 각각 빈 장면에 재가져왔다. 조립 상태의 삼각형 수와 정점 위치를 분리 전 버전과 비교했다. 독립 탄창을 본체 소켓 위치에 맞췄을 때 조립본과 일치했고, 탄창 노드를 이동시켜 본체 정점이 고정되는 것을 확인했다.
- 스킬의 `check_glb.py --max-triangles 4000 --self-contained` 검사에서 여섯 GLB가 모두 통과했다.
- 측면과 사선에서 M4A1의 삼각형 앞 윤곽과 짧게 휜 탄창, AK‑12의 낮은 상단선과 길게 휜 탄창을 비교했다. 하향각 50°에서 64px 및 32px 견본을 확인했다. 32px에서는 전체 길이와 개머리판·탄창 윤곽이 주로 남는다.
- 대상 게임 엔진 임포트와 캐릭터 리그 장착은 미검증이다.

## 재생성

이 폴더에서 Blender 5.2.2 LTS로 아래 명령을 실행하면 원본, GLB 여섯 개와 비교 이미지가 생성된다.

```powershell
blender --background --python-exit-code 1 --python build_props.py -- --render
```

외형 참고 사진. [M4A1](https://commons.wikimedia.org/wiki/File:M4A1-flattop.jpg), [AK‑12](https://commons.wikimedia.org/wiki/File:5.45mm_assault_rifle_6P70_01.jpg)
