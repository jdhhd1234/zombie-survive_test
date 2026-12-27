# Meshy 커뮤니티 원본

라이선스는 모두 CC0이다(2026-12-23에 각 글에서 확인). 원본 GLB는 용량이 커서 커밋하지 않는다. 다시 만들려면 아래 글에서 받아 `community/<이름>.glb`로 저장하고 `build_community_assets.py`를 실행한다.

| 이름 | 글 |
|------|----|
| rifle | https://www.meshy.ai/ko/posts/019c74b1-2dfb-7e48-99cc-e606d315f45f |
| house_b | https://www.meshy.ai/ko/posts/house-01a12cec-0126-73ee-a8b7-0ee59f5d6015 |
| shop | https://www.meshy.ai/ko/posts/019fafa3-3221-784f-966a-0f9c0d18f858 |
| office | https://www.meshy.ai/ko/posts/01a1f47d-1de4-7156-8e61-f1afb422a6e3 |
| field_hospital | https://www.meshy.ai/ko/posts/0199c014-b37e-7e5b-bbe3-a82f5f12b390 |
| barracks | https://www.meshy.ai/ko/posts/01a20176-433c-7372-87dc-8e948818f0a8 |
| water_plant | https://www.meshy.ai/ko/posts/019ca00e-be5f-77dd-a510-31eab2e93082 |
| military_truck | https://www.meshy.ai/ko/posts/Military-cargo-truck-01a0136b-39b4-7535-be72-b2ae058f7931 |
| patrol_vehicle | https://www.meshy.ai/ko/posts/0196d658-dd31-7c06-aa1b-ca05c124bb9a |
| wrecked_car | https://www.meshy.ai/ko/posts/019f8534-308d-7dca-a06a-e3985fc4c97d |
| wrecked_police_car | https://www.meshy.ai/ko/posts/police-ee-uu-019fce45-dc32-7810-b842-455958d53bb8 |
| military_tent | https://www.meshy.ai/ko/posts/019cb5b6-2fa4-74f2-86ff-ff9f07d92d43 |
| watchtower | https://www.meshy.ai/ko/posts/01a16ff6-4060-75cb-8c5a-f20679d057bd |
| crate_stack | https://www.meshy.ai/ko/posts/019e9594-b9e5-7bac-bfc4-90576c0c46e0 |

# Meshy로 직접 생성한 병사, 좀비, 방벽

2026-12-23에 만들었다. 원본은 `infantry_source.glb`, `engineer_source.glb`, `zombie_source.glb`, `gabion_source.glb`, `sandbags_source.glb`이다.

# Meshy로 직접 생성한 전차

2026-12-23에 text_to_image로 그림을 만들고 image_to_3d(meshy-smart-topology-latest, meshy-n1)로 바꿨다. 원본은 `m1a2_source.glb`, `t90_source.glb`이고 `build_meshy_tanks.py`가 포탑, 포신, 옥상 기총, 바퀴로 나눈다.

# Meshy로 직접 생성한 작전 에셋

2026-12-23에 text_to_image(nano-banana)로 그림을 만들고 image_to_3d(meshy-t2.5, meshy-n1)로 바꿨다. 에셋 8개에 144크레딧을 썼다. 원본은 `<이름>_source.glb`이고 `build_meshy_operation.py`가 크기와 방향을 맞추고 헬기 로터를 붙인다.
이름: `transport_heli`, `attack_heli`, `howitzer`, `tower`, `apartment`, `gas_station`, `motel`, `water_tower`

# Meshy로 직접 생성한 도시 건물

2026-12-23에 같은 방법(nano-banana 그림, meshy-t2.5 형태, meshy-n1 텍스처)으로 만들었다. 에셋 5개에 90크레딧을 썼다. 같은 스크립트가 크기를 맞추고, 비어 있던 연립주택 뒷벽을 막고, 색 변형을 만든다.
이름: `rowhouse`, `warehouse`, `school`, `church`, `supermarket`. 색 변형: `rowhouse_b`, `warehouse_b`, `apartment_b`

# Meshy로 직접 생성한 텍사스 맵 에셋

2026-12-24에 96크레딧을 썼다.

- 건물 `ranch_house`, `brick_block`, `skyscraper`: 위와 같은 방법(에셋마다 18크레딧). `build_meshy_operation.py`가 크기를 맞춘다.
- 식물 `live_oak`, `juniper`, `cedar_elm`, `mesquite`, `shrub`, `prickly_pear`: text_to_3d(meshy-t2.5)로 형태만 만들었다(에셋마다 5크레딧). `build_meshy_nature.py`가 비율을 고치고 꼭짓점 색을 입힌다. `grass_tuft`는 이 스크립트가 직접 만든다.
- 바닥 그림 4장(12크레딧): 배경이 지워져 쓰지 못했다. 아스팔트의 금만 `../ground-assets/cracks_source.png`로 남겼다.

# Meshy로 직접 생성한 특수 좀비와 장갑차

2026-12-24에 meshy-cli로 만들었고 103크레딧을 썼다. text-to-image(nano-banana)로 그림을 만들고(6장, 브래들리는 한 번 다시 그렸다) image-to-3d(좀비는 meshy-t2.5, 차량은 meshy-smart-topology-latest, 텍스처는 meshy-n1)로 바꿨다. 원본은 `<이름>_source.glb`이고 `build_meshy_special.py`가 게임 규격에 맞춘다.

- 좀비 `boomer`, `fester`: `zombie_rig.glb`의 뼈를 새 몸의 관절로 옮겨 동작을 그대로 쓴다. `flybat`은 스크립트가 날개 뼈대와 동작을 만든다.
- 차량 `stryker`, `bradley`: 차체, 바퀴, 포탑, 기관포(무기 스테이션)로 나눈다. 크기는 공개된 제원(M1126 길이 6.95m, M2A3 길이 6.55m)을 따랐다.

# 텍사스 점령전 에셋

2026-12-26에 만들었다. `build_campaign.py`가 게임 규격에 맞춘다.

- 받은 모델: `f16`, `f15e`, `engineer_vehicle`. Meshy 커뮤니티에서 받았다. 다운로드 기록의 글 주소는 `f16`이 https://www.meshy.ai/ko/posts/01a1d10d-8434-76c4-9118-94110efd1ada , `engineer_vehicle`이 https://www.meshy.ai/ko/posts/military-supply-excavator-01a25bb9-e26d-759e-a8d0-0e37565cc70d 이다. `f15e`는 프로젝트 주인이 확인한 https://www.meshy.ai/ko/posts/f-15-01a23332-7e3a-7394-92b3-92208b4ad739 이다. 프로젝트 주인이 준 Meshy 모델(각각 `F_16_Fighting_Falcon`, `Ocean_Sentinel`, `Supply`)이다. 원본은 33~158MB라 저장소에 넣지 않고, `reduce_source.py`로 줄인 것을 `<이름>_source.glb`로 남겼다.
- 직접 생성: `control_tower`, `hangar`, `fort_hq`. text_to_image(nano-banana-2-lite)와 image_to_3d(meshy-t2.5, meshy-n1)로 에셋마다 18크레딧을 썼다. 지역 풍경 그림 3장(9크레딧)은 배경이 지워져 쓰지 않았다.
- `t90_source.glb`는 6차에서 T-90을 빼면서 쓰지 않는다. 게임용 모델은 지웠다.
