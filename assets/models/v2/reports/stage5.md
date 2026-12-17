# ZUnion 정적 환경 · 5·6단계

**PASS.** 우선순위 1~4의 GLB 31개를 제작했다. 크기는 건물·소품의 가로×깊이×높이, 차량의 길이×폭×높이로 기록했다. 차량 길이는 전방 +Z 축이다.

각 캡처는 원근 하향각 55°, 수직 FOV 75°로 찍었으며 1.8m 보병 1기를 같은 장면에 놓았다.

## 1순위 · 방어·기지

[55° 사선 캡처](stage5_priority_1.png)

| 파일 | tris / 예산 | 크기 (m) |
|---|---:|---:|
| [props/concrete_barrier.glb](../props/concrete_barrier.glb) | 116 / 200 | 3 × 0.6 × 0.9 |
| [props/gabion_wall.glb](../props/gabion_wall.glb) | 228 / 300 | 3 × 1 × 2 |
| [props/gabion_corner.glb](../props/gabion_corner.glb) | 132 / 150 | 1 × 1 × 2 |
| [props/sandbag_corner.glb](../props/sandbag_corner.glb) | 196 / 300 | 2 × 2 × 1 |
| [props/base_gate.glb](../props/base_gate.glb) | 300 / 800 | 8 × 1 × 4 |
| [props/watchtower.glb](../props/watchtower.glb) | 580 / 900 | 3 × 3 × 7 |
| [props/chainlink_fence.glb](../props/chainlink_fence.glb) | 128 / 200 | 4 × 0.1 × 2.2 |

## 2순위 · 기지 건물·방벽 재제작

[55° 사선 캡처](stage5_priority_2.png)

| 파일 | tris / 예산 | 크기 (m) |
|---|---:|---:|
| [buildings/command_post.glb](../buildings/command_post.glb) | 996 / 3,000 | 16 × 12 × 6 |
| [buildings/barracks.glb](../buildings/barracks.glb) | 988 / 2,000 | 24 × 10 × 5 |
| [buildings/field_hospital.glb](../buildings/field_hospital.glb) | 688 / 2,000 | 16 × 10 × 5 |
| [buildings/supply_depot.glb](../buildings/supply_depot.glb) | 1,184 / 2,500 | 20 × 14 × 6 |
| [buildings/power_plant.glb](../buildings/power_plant.glb) | 3,048 / 4,000 | 30 × 24 × 18 |
| [buildings/water_plant.glb](../buildings/water_plant.glb) | 2,504 / 4,000 | 30 × 24 × 10 |
| [props/wall_segment.glb](../props/wall_segment.glb) | 92 / 200 | 6 × 0.6 × 3 |
| [props/sandbags.glb](../props/sandbags.glb) | 196 / 300 | 3 × 1 × 1 |

## 3순위 · 차량·도시 소품

[55° 사선 캡처](stage5_priority_3.png)

| 파일 | tris / 예산 | 크기 (m) |
|---|---:|---:|
| [vehicles/military_truck.glb](../vehicles/military_truck.glb) | 948 / 2,500 | 8 × 2.5 × 3.2 |
| [vehicles/patrol_vehicle.glb](../vehicles/patrol_vehicle.glb) | 832 / 2,500 | 5.5 × 2.4 × 2.4 |
| [vehicles/wrecked_bus.glb](../vehicles/wrecked_bus.glb) | 672 / 1,500 | 12 × 2.6 × 3.2 |
| [vehicles/wrecked_police_car.glb](../vehicles/wrecked_police_car.glb) | 552 / 800 | 4.8 × 1.9 × 1.6 |
| [props/wrecked_car.glb](../props/wrecked_car.glb) | 456 / 600 | 4.5 × 1.8 × 1.5 |
| [props/debris_pile.glb](../props/debris_pile.glb) | 372 / 400 | 4 × 3 × 1 |
| [props/street_lamp.glb](../props/street_lamp.glb) | 116 / 150 | 0.6 × 0.6 × 6 |
| [props/traffic_light.glb](../props/traffic_light.glb) | 200 / 200 | 0.6 × 3 × 5 |
| [props/crate_stack.glb](../props/crate_stack.glb) | 156 / 200 | 2 × 2 × 1.5 |
| [props/barrel_cluster.glb](../props/barrel_cluster.glb) | 288 / 300 | 1.5 × 1.5 × 1.2 |
| [props/military_tent.glb](../props/military_tent.glb) | 396 / 600 | 6 × 5 × 3 |
| [props/tree_dead.glb](../props/tree_dead.glb) | 400 / 400 | 4 × 4 × 7 |

## 4순위 · 민간 건물 재제작

[55° 사선 캡처](stage5_priority_4.png)

| 파일 | tris / 예산 | 크기 (m) |
|---|---:|---:|
| [buildings/house_a.glb](../buildings/house_a.glb) | 348 / 1,000 | 10 × 8 × 6 |
| [buildings/house_b.glb](../buildings/house_b.glb) | 408 / 1,000 | 12 × 9 × 7 |
| [buildings/shop.glb](../buildings/shop.glb) | 1,112 / 1,500 | 18 × 12 × 6 |
| [buildings/office.glb](../buildings/office.glb) | 1,616 / 2,000 | 16 × 16 × 20 |

## 검증

- **PASS** · GLB 31개 모두 지정 검사기의 예산·자체 포함 검사와 빈 Blender 5.2.2 재가져오기를 통과했다. 바닥 중앙 원점, 단일 표면·재질, 내장 Base Color 512×256을 확인했다. 리그와 애니메이션이 없는 정적 에셋이다.
- **PASS** · 콘크리트 차단벽, 철망 방벽·모서리, 방벽 한 칸, 철조망의 양끝 단면을 확인했다. 기지 출입문의 개구부 너비는 6m다. 야전병원과 폐경찰차에는 가상 표식을 적용했다.
- **FAIL** · 없음. **미완료** · 없음.
- **미실행** · 실제 Godot 배치와 웹 빌드 검증.

[파일별 검사 JSON](stage5_qa.json) · [제작 스크립트](../../_work/v2/environment/build_environment.py) · [캡처 스크립트](../../_work/v2/environment/review_environment.py). 편집용 Blender 파일은 assets/models/_work/v2/environment/candidate/의 에셋별 폴더에 있다.
