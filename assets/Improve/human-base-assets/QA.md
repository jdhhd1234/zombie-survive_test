# 공용 남성 인체 베이스

[Male_Base.blend](Male_Base.blend)의 `Male Base | A Pose` 장면에 회색 성인 남성 메시와 편집 가능한 리그가 있다. [Male_Base.glb](Male_Base.glb)는 **7,734 tris**, 스킨 메시 1개, 재질 1개, 관절 42개로 구성했다. 기본 포즈는 A포즈이고, 발 사이 지면이 루트 원점이다. 키는 약 1.79m다. 단위는 미터이고 Blender는 위 `+Z`·앞 `-Y`, GLB는 위 `+Y`·앞 `+Z`다.

[Body_UV_2048.png](Body_UV_2048.png)는 그림 위에 올려 쓸 수 있는 2048 × 2048 투명 UV 가이드다. 텍스처를 입힐 때는 `Body_UV`를 사용하고, Blender의 `Body_Gray` 재질에 있는 `Optional PNG Base Color` 이미지 노드에 원하는 PNG를 불러온 뒤 색상 출력을 Principled BSDF의 Base Color에 연결한다. 이 방식으로 같은 베이스에서 피부색이나 얼굴 디테일을 바꿀 수 있다.

리그는 `Root → Pelvis → Spine → Chest → Neck → Head`를 중심으로 쇄골·팔·손·손가락과 다리·발 체인을 둔다. 좌우는 `.L`, `.R`을 사용한다. 정점당 스킨 영향은 최대 4개다.

## 검수

- Blender 5.2.2 LTS에서 원본과 깨끗한 장면에 재가져온 GLB의 삼각형 수, 관절 수, 바운드, UV 및 스킨 가중치를 비교했다. 팔꿈치와 무릎을 굽히는 두 자세에서 원본과 GLB 스킨 변형을 확인했다.
- 원본 인체가 하나의 닫힌 메시인지 확인했다. 1024px 샘플 검사에서 UV 섬 내부의 겹침과 면적이 0인 UV 삼각형이 검출되지 않았다.
- 스킬의 `check_glb.py --max-triangles 8000 --require-skin --self-contained` 검사를 통과했다. [비교 이미지](Human_Preview.png)의 50° 직교 사선에서 64px 및 32px 실루엣을 검토했다.
- 기존 ACU와 VKBO를 같은 A포즈 좌표에서 대조했다. 소매 끝, 겨드랑이, 밑단과 바지 안쪽에 일부 메시 교차가 남아 있다. 실제 착용 조합은 해당 부위를 맞춰야 한다. 대상 게임 엔진 임포트는 미검증이다.

## 재생성

이 폴더에서 Blender 5.2.2 LTS로 실행한다.

```powershell
blender --background --python-exit-code 1 --python build_human.py -- --render
```
