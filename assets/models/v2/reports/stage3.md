# ZUnion 보병 마감 · 3단계

**PASS.** 저채도 올리브색 전투복과 모래색 캐리어, 청회색 헬멧 윗면·어깨 식별 패널을 적용했다. 각 GLB는 단일 표면, 단일 재질, 256×96 내장 Base Color를 쓴다.

| GLB | 삼각형 / 예산 | 정점당 본 | 55° 사선 캡처 |
|---|---:|---:|---|
| [`infantry_lod0.glb`](../units/infantry_lod0.glb) | 1,856 / 4,200 | 1–2 | [120px](stage3_lod0_120px.png) |
| [`infantry_lod1.glb`](../units/infantry_lod1.glb) | 520 / 1,200 | 1–2 | [64px](stage3_lod1_64px.png) |
| [`infantry_lod2.glb`](../units/infantry_lod2.glb) | 228 / 350 | 1 | [32px](stage3_lod2_32px.png) |
| [`infantry_lod3.glb`](../units/infantry_lod3.glb) | 80 / 80 | 1 | [14px](stage3_lod3_14px.png) |

캡처는 수직 FOV 75° 원근에서 왼쪽 단독 1기, 오른쪽 군집 9기를 보여준다. 32px와 14px에서 청회색 식별 패널과 헬멧·몸통·다리 덩어리가 남는다. 14px에서 손동작과 장비의 세부 판독은 제한적이다.

| LOD 0 클립 | 길이 | 방식 | 기준 속도 |
|---|---:|---|---:|
| `idle_stand` | 2.000초 | 루프 | 0 m/s |
| `move_fwd` | 0.600초 | 루프 | 6.0 m/s |
| `fire_stand` | 0.500초 | 루프 | 0 m/s |
| `fire_walk` | 0.700초 | 루프 | 2.5 m/s |
| `reload_stand` | 3.000초 | 단발 | 0 m/s |
| `wounded_walk` | 0.833초 | 루프 | 2.0 m/s |

30 fps 인플레이스. 베이크 도구의 샘플 계산 기준 **230 / 300프레임**이며 소스의 양 끝 키를 모두 포함하면 235개다. LOD 1–3은 같은 리그에 스킨했으며 클립은 LOD 0에 들어 있다.

- **PASS** — [지정 GLB 검사기](stage3_glb_check.json)로 4개 파일을 검증했다. 2단계 기준과 18본의 이름·순서·부모·레스트 변환·역바인드 행렬, 기존 3개 클립의 내보내기 키가 일치한다.
- **PASS** — 빈 Blender 5.2.2에서 새 클립 3개를 재생했다. 두 보행 루프를 각각 3주기, 단발을 끝까지 평가했고 루트 고정과 접지 구간 속도를 확인했다. [재가져오기 JSON](stage3_blender_qa.json) · [새 클립 포즈 시트](stage3_playback.png)
- **FAIL** — 없음.
- **미실행** — Godot 베이크와 게임에서의 LOD 전환·클립 재생은 Claude 확인 범위다. 게임 확인 후 4단계를 시작한다.

편집 소스는 [`infantry_stage3.blend`](../../_work/v2/stage3/infantry_stage3.blend)다. Blender 헤드리스에서 [`finish_infantry.py`](../../_work/v2/stage3/finish_infantry.py)로 제작하고 [`review_stage3.py`](../../_work/v2/stage3/review_stage3.py)로 검사와 캡처를 재현할 수 있다.
