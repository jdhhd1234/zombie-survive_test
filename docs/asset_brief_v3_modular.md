# 에셋 요청서 v3: 모듈식 병사

`assets/Improve/`의 부품(남성 몸, 군복, 방탄복, 헬멧, 소총)을 조합해 보병과 공병을 다시 만든다.
제작은 Codex가 `$game-asset-pipeline` 스킬로 한다. 애니메이션은 `C:\Users\kym10\Desktop\Defilade_SCript`의 분석
(`Defilade-asset-animation-analysis.md`, `asset-animation-evidence/animation-clip-metadata.csv`)을 참고해 만든다.
그 게임의 에셋이나 키프레임을 복사하지 말고, 동작 구성(클립 길이, 루프 방식, 상하체 구성)만 참고한다.
엔진 연동(`tools/bake_units.gd` 베이크와 게임 반영)은 Claude가 맡는다.

## 1. 입력 부품

| 부품 | 파일 | 비고 |
|------|------|------|
| 몸 | `assets/Improve/human-base-assets/Male_Base.glb` (.blend 원본 있음) | 7,734 tris, 관절 42개(손가락 포함), A포즈, 키 1.79m |
| 군복 | `assets/Improve/uniform-assets/glb/US_ACU.glb`, `RU_VKBO.glb` | 정적 메시. 소매·겨드랑이·밑단에 몸과 교차가 남아 있음 |
| 방탄복 | `assets/Improve/vest-assets/glb/IBA.glb`, `IOTV.glb`, `MSV.glb`, `6B23.glb`, `6B43.glb` | 정적 메시, 피벗은 몸통 중앙 |
| 헬멧 | `assets/Improve/helmet-assets/glb/ACH.glb`, `ECH.glb`, `IHPS.glb`, `6B47.glb`, `6B27.glb` | 정적 메시, 피벗은 머리 부착 기준면 |
| 소총 | `assets/Improve/rifle-prop-assets/glb/M4A1_Body.glb`, `M4A1_Magazine.glb` (AK-12도 있음) | 탄창은 `Prop_<모델>_Magazine_Attach`에 붙음 |

## 2. 만들 것

| 출력 | 조합 |
|------|------|
| `assets/models/v2/units/infantry_lod0~3.glb` | 몸 + US_ACU + IOTV + ACH + M4A1 |
| `assets/models/v2/units/engineer_lod0~3.glb` | 몸 + US_ACU + MSV + ECH + M4A1 (보병과 실루엣이 구별되게) |

좀비와 민간인은 이번에 바꾸지 않는다. 다만 리그가 같아야 하므로 아래 3장을 바꾸면 좀비와 민간인도 같은 `unit_rig`로 다시 스킨해 내보낸다.

모듈식: Blender 원본에서는 몸, 군복, 방탄복, 헬멧, 소총을 각각 별도 오브젝트로 두고 같은 `unit_rig`에 스킨한다.
조합 스크립트(예: `assets/Improve/build_soldiers.py`)가 부품 목록을 받아 합쳐서 내보내게 한다.
나중에 다른 조합(RU_VKBO + 6B43 + 6B47 + AK-12 등)도 이 스크립트로 만들 수 있어야 한다.

## 3. 게임 유닛 계약(`docs/asset_brief_v2.md` 2장과 같음)

- 파일: LOD 0에 스킨 메시 + 아마추어 + 모든 클립, LOD 1~3은 같은 아마추어에 스킨한 메시.
- 최종 GLB의 스킨 메시는 **하나, 표면 하나, 재질 하나**(아틀라스로 합친다). 장비와 총은 메시에 합치고 손 또는 몸통 본에 딱딱하게 스킨한다. 별도 노드 금지.
- 삼각형 예산(합친 뒤): LOD0 4,200 / LOD1 1,200 / LOD2 350 / LOD3 80. 부품 합이 약 18,000이므로 줄여야 한다. 화면에서 4~31px로 보인다.
- 정점당 본 영향: LOD0·1은 최대 2개(합 1), LOD2·3은 1개.
- 리그 `unit_rig`: 본 30개 이하, 손가락·얼굴 본 없음. 루트 본 `root`(바닥)와 `pelvis`를 나눈다. Male_Base 리그의 손가락 본은 손 본으로 합친다. 네 종류가 같은 본 이름, 순서, 부모 구조를 쓴다.
- 축과 단위: 미터, +Y 위, +Z 앞. 원점은 발 사이 바닥.
- 클립: 30fps, 모두 in-place. 루프 클립의 마지막 프레임은 첫 프레임의 복제가 아니어야 한다. 종류당 프레임 합 1,024 이하.

## 4. 클립

게임 AI를 줄여서 병사가 쓰는 상태는 대기, 이동, 제자리 사격, 이동 사격, 재장전뿐이다.

| 클립 | 종류 | 길이 | 기준 속도 | 내용 |
|------|------|------|------|------|
| `idle_stand` | 보병, 공병 | 루프 2.0초 | 0 | 총을 낮게 들고 숨쉬기 |
| `move_fwd` | 보병, 공병 | 루프 | 6.0m/s | 총을 들고 뛰기. 보폭과 길이로 6.0m/s가 나오게 |
| `fire_stand` | 보병, 공병 | 루프 0.5초(한 발) | 0 | 어깨 견착 조준, 반동(어깨 밀림, 총구 들림) |
| `fire_walk` | 보병, 공병 | 루프 | 2.5m/s | 조준한 채 걸으며 쏘기 |
| `reload_stand` | 보병, 공병 | 단발 3.0초 | 0 | 탄창을 빼고 새 탄창을 끼운다. 탄창은 왼손 본을 따라 움직이게 스킨 |
| `wounded_walk` | 보병, 공병 | 루프 | 2.0m/s | 절뚝이며 걷기 |
| `repair` | 공병 | 루프 2.0초 | 0 | 무릎 꿇고 작업 |

`docs/asset_brief_v2.md` 6장의 추가 클립(엄폐, 무전, 붕대 등)은 이번에 만들지 않는다.

## 5. 완료 보고

[모듈식 보병·공병 v3 완료 보고](../assets/models/v2/reports/v3_modular.md)

- 각 GLB의 삼각형 수, 본 수, 클립 이름과 프레임 수.
- 빈 장면에 재가져와 클립이 재생되는지, 장비가 몸을 뚫지 않는지(팔을 굽힌 사격 자세 기준) 확인한 사선 캡처.
- `check_glb.py --require-skin --self-contained` 결과.
- 끝나면 Claude에게 알린다. Claude가 `godot --headless --path . --script res://tools/bake_units.gd`로 베이크하고 게임에서 확인한다.
