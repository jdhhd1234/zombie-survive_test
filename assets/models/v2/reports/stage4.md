# ZUnion 공유 리그 유닛 · 4단계

**PASS.** 좀비 → 공병 → 민간인 순서로 제작했고, 유닛마다 GLB 검사와 빈 Blender 재가져오기 재생을 마친 뒤 다음 유닛으로 넘어갔다.

| 유닛 | LOD 0 · 4,200 이하 | LOD 1 · 1,200 이하 | LOD 2 · 350 이하 | LOD 3 · 80 이하 |
|---|---:|---:|---:|---:|
| 좀비 | [636](../units/zombie_lod0.glb) | [464](../units/zombie_lod1.glb) | [220](../units/zombie_lod2.glb) | [76](../units/zombie_lod3.glb) |
| 공병 | [1,988](../units/engineer_lod0.glb) | [628](../units/engineer_lod1.glb) | [312](../units/engineer_lod2.glb) | [80](../units/engineer_lod3.glb) |
| 민간인 | [736](../units/civilian_lod0.glb) | [516](../units/civilian_lod1.glb) | [272](../units/civilian_lod2.glb) | [80](../units/civilian_lod3.glb) |

각 GLB는 표면 1개, 재질 1개, 내장 Base Color 256×96을 사용한다. 12개 파일의 `unit_rig` 18본 이름·순서·부모·레스트 변환·역바인드 행렬이 보병과 일치한다. LOD 2·3은 정점당 본 1개에 가중치 1이다.

| 유닛 | 클립 길이 | 베이크 예상 프레임 / 소스 샘플 |
|---|---|---:|
| 좀비 | `idle_sway` 2.00초, `move_fwd` 0.60초 · 3.6m/s, `bite` 1.20초 | 114 / 117 |
| 공병 | `idle_stand` 2.00초, `move_fwd` 0.60초 · 6.0m/s, `fire_stand` 0.50초, `fire_walk` 0.70초 · 2.5m/s, `reload_stand` 3.00초 단발, `wounded_walk` 0.833초 · 2.0m/s, `repair` 2.00초 | 290 / 296 |
| 민간인 | `idle_stand` 2.00초, `move_fwd` 0.667초 · 4.0m/s | 80 / 82 |

30fps 인플레이스. 공병의 보병 클립 6개는 내보내기 키까지 일치한다. 12개 클립 모두 Blender 5.2.2에서 재가져와 평가했다. 루프는 3주기씩, `reload_stand`는 끝까지 재생했다.

[32px LOD 2 · 14px LOD 3 사선 비교](stage4_lineup.png)는 하향 55°, 수직 FOV 75° 원근에서 각 유닛의 투영 높이를 맞춘 1:1 픽셀 캡처다. 보병의 청회색 패널, 공병의 노란 패널과 등 쪽 삽, 좀비의 굽은 상체와 회녹색 피부, 민간인의 적갈색 옷과 청록색 배낭이 네 실루엣을 구분한다. 14px에서는 삽날이나 찢어진 옷의 세부 판독이 제한적이다.

- **PASS** — 지정 GLB 검사, 공유 리그·스킨 검사, 빈 Blender 클립 재생, 사선 비교. [검사 JSON](stage4_qa.json)
- **FAIL** — 없음.
- **미실행** — 4단계 유닛의 Godot 본 행렬 텍스처 베이크와 게임 재생.

편집 소스는 `assets/models/_work/v2/stage4/`의 [좀비](../../_work/v2/stage4/zombie/zombie_stage4.blend), [공병](../../_work/v2/stage4/engineer/engineer_stage4.blend), [민간인](../../_work/v2/stage4/civilian/civilian_stage4.blend)이다. [제작 스크립트](../../_work/v2/stage4/build_units.py)와 [검증 스크립트](../../_work/v2/stage4/review_units.py)는 보병 소스와 파이프라인을 사용한다.
