# 전투 AI 재설계 인계 기록 (2026-12-17, 작업 중단 시점)

> 완료됨. 남은 작업 1~7을 모두 끝냈다. 현재 설계와 측정은 [AI_TECH.md](../AI_TECH.md), 작업 기록은 [daily_dev.md](daily_dev.md)에 있다. 아래는 중단 당시의 기록이다.

다음 작업자를 위한 기록이다. **현재 작업 트리는 빌드되지 않는다.** 마지막으로 정상 동작한 커밋은 `main`의 `bd20d4f`(결속 방식)이다.

## 1. 사용자 요구 (재설계 이유)

`bd20d4f`의 결속(Cohesion) 방식은 "주변 동료 수 → 명중률, 공포 내성 상승"이었다. 사용자는 이 방향을 거부했다. 요구 사항은 다음과 같다.

- 병사 한 명 = 독립 노드. 병사 간 **연결(링크)** 을 통해 정보, 상태, 행동 의도를 공유하는 **분산형 집단 지능**이다.
- 다른 병사가 곁에 있다는 것만으로 개인 능력치가 오르면 안 된다. 정보 교환과 상호작용으로 **혼자서는 할 수 없는 집단 행동**이 나와야 한다.
- 시냅스처럼 **중간 노드를 거치는 간접 전달**도 있어야 한다. 연결망의 형성, 단절, 재구성에 따라 집단 행동이 달라져야 한다.
- **밀집도와 연결성은 다른 개념**이다.
- 결속 수치의 밸런스를 조정하는 게 아니라, Distributed Multi-Agent System, Graph-based Communication, Emergent Collective Intelligence 관점에서 다시 설계한다.
- C++ GDExtension, SoA, 공간 격자, 0.1초 고정 단계 구조는 유지한다.

코드 규칙은 [CLAUDE.md](../CLAUDE.md)를 반드시 따른다. 특히 다음 규칙에 주의한다.
- 삼항연산자 금지(C++의 `?:`, GDScript의 `a if c else b`)
- operator 정의 금지(정렬에는 람다 비교자를 쓴다)
- 모든 함수는 class 멤버 함수로 쓴다
- struct는 데이터만 담는다
- AI 코드는 `native/src/ai/`에 둔다

## 2. 새 설계 요약

### 노드와 링크

| 개념 | 규칙 |
|------|------|
| 링크 형성 | 12m(`VOICE_RANGE`) 안, 양쪽 모두 빈 슬롯이 있어야 한다. 한 병사당 최대 4개(`LINK_SLOTS`, 주의력 한계). 가까운 순으로 고르되 다른 분대원은 6m(`STRANGER_COST`) 더 먼 것으로 취급한다 |
| 링크 유지와 단절 | 15m(`VOICE_KEEP`)를 넘거나 상대가 죽으면 끊긴다. 양쪽에 대칭으로 저장한다(`linkUid`) |
| 신뢰 | 같은 분대원은 바로, 다른 분대원은 4초(`TRUST_TIME`) 연결된 뒤부터 사격 의도와 엄호를 주고받는다. 접촉, 지원 요청, 소식은 신뢰와 상관없이 오간다 |
| 무전 | 무리마다 무전기 한 대. 무전기 병사끼리는 160m 안이면 연결된다. 접촉, 지원 요청, 소식만 오가고 의도와 엄호는 오가지 않는다. 무전병이 죽으면 4초 뒤 연결이 가장 많은 병사가 줍는다(재구성) |
| 공황 | 공황에 빠진 병사는 말하지도 듣지도 않는다(링크는 유지). 새 링크도 맺지 않는다 |

밀집도와 연결성이 다른 이유는 세 가지다. 첫째, 슬롯 상한 때문에 빽빽한 무리도 연결 수는 4개뿐이라 정보가 여러 홉을 거쳐야 한다. 둘째, 섞인 분대는 신뢰가 쌓이기 전까지 협조하지 못한다. 셋째, 10m 간격의 긴 줄은 밀도가 낮아도 연결돼 있다.

### 메시지 (한 단계에 한 홉)

단계 시작 시 `scratch.board = crowd.agent`로 모두가 보낸 내용을 복사해 둔다. 병사는 **이웃의 board만 읽고, 자기 agent만 쓴다.** 그래서 정보가 한 단계(0.1초)에 한 홉씩 퍼진다.

| 메시지 | 내용 | 퍼지는 방식 |
|------|------|------|
| 접촉(contact) | 좀비 uid, 위치, 나이, 홉 수. 병사당 6개(`CONTACT_SLOTS`) | 직접 본 것(18m, `SIGHT_RANGE`) + 내 기억 + 이웃의 접촉(홉 +1). 최대 6홉, 3초가 지나면 버린다. `거리 + 나이×4 + 홉×0.5` 점수가 낮은 6개만 기억한다 |
| 사격 의도(intent) | "이 좀비를 맡는다" + 예상 피해(`명중률×50×2`) | 믿을 수 있는 이웃의 의도를 relay 슬롯에 받아 둔다. 표적을 고를 때 이웃의 의도와 이웃의 relay(2홉)를 합친다. 내가 보낸 의도가 돌아온 것은 relaySource로 걸러 낸다 |
| 지원 요청(help) | 붙잡힌 병사의 위치, 남은 홉 | 3홉(`HELP_HOPS`)까지 중계한다. 여러 개를 받으면 나와 가장 가까운 것을 전한다 |
| 엄호(cover) | 요청 `wantCover` → 수락 `coverFor = 요청자 uid` | 믿을 수 있는 이웃 사이의 핸드셰이크. 요청자는 이웃의 `coverFor`가 자기 uid인 걸 확인한 다음 단계에 재장전한다 |
| 전사 소식(news) | 소식 번호, 남은 홉 | 죽은 병사의 링크 상대가 새 번호로 시작해 3홉까지 퍼진다. 받을 때마다 공포 +0.1 |

### 병사 개인 (능력치 고정)

- 쏠 수 있는 대상은 **내 접촉 목록에 있는 좀비뿐**이다. 혼자인 병사는 18m 안에서 본 것만 쏘고, 연결된 병사는 동료가 본 좀비도 28m(`FIRE_RANGE`)까지 쏜다.
- 명중률은 `0.35 × (1 - 0.5×거리/사거리) × 사격 실력 × (1 - 0.35×min(공포,1)) × 이동 중 0.6 × 탄약 없음 0.5`이다. 동료 수 항이 없다.
- 표적 점수는 `거리`에서 시작한다. 받은 지원 요청 위치 5m 안의 좀비는 −15, 내가 엄호 중인 동료 6m 안의 좀비는 −15, 들은 의도의 합이 남은 hp 이상이면 +30이다. 혼자이면 들은 게 없으므로 결국 가장 가까운 좀비를 쏜다.
- 공포는 8m 안의 좀비 중 **동료가 맡았다고 들은 좀비는 초당 0.1, 아무도 안 맡은 좀비는 초당 0.4**로 오른다(각 최대 3마리). 감소는 초당 0.15로 고정이다. 물림 +0.35, 8m 안에서 동료 사망 목격 +0.2(지각이라 링크와 무관), 소식 +0.1. 공황은 1.0 이상에서 시작하고 0.4 이하에서 풀린다.
- 공황에 빠지면 쏘지 않는다. 도주는 12m 안에 좀비가 있을 때, **말하는 링크 상대 쪽**(설계 의도), 없으면 좀비 반대쪽으로 3.0m/s로 간다.
- 정지 규칙은 이전 설계의 문제 5번(후퇴 불가)을 해결하도록 바꿨다. 20m 안에 좀비가 있어도 **목표 지점이 좀비 쪽(전진)일 때만 멈춘다.** 후퇴 명령은 이동하면서 쏜다.
- 지원 요청은 3m 안에 좀비가 둘 이상이거나 1.6m 안에 좀비가 있으면(물리는 중) 자기 위치로 `helpHops = 3`을 보낸다.
- 재장전은 세 가지 경우다. 탄창이 비면 무조건 한다. 6발 이하(`LOW_ROUNDS`)이면 엄호를 요청하고, 수락을 확인하면 한다. 표적이 없고 절반 아래면 혼자서도 한다.

좀비 행동은 `bd20d4f`와 같다(시야 22m, 총소리 45m, 경보 시 80m 수색, 3.6m/s, 물기 30/1.2초, 저지 사격 0.6초 30% 속도). 둘러서는 각도만 인덱스 대신 uid로 정하도록 바꿨다(자리 튐 해결).

## 3. 파일별 상태

### 완료 (작성됨, 아직 컴파일 확인 안 함)

| 파일 | 내용 |
|------|------|
| `native/src/ai/agent_data.hpp` | 유닛별 AI 상태 SoA. 슬롯 값은 `[유닛 * 슬롯 수 + 슬롯]`. uid, 전투 상태(hp, cooldown, reload, rounds, stress, stagger, panic, aggro), 링크, 접촉, 의도와 relay, help, cover, news |
| `native/src/ai/agent_store.*` | AgentData push와 moveLast(슬롯 블록 이동 포함). CrowdMover가 호출한다 |
| `native/src/crowd_data.hpp` | 전투 필드를 지우고 `AgentData agent;`와 `std::uint32_t nextUid = 1;`를 추가했다 |
| `native/src/crowd_mover.*` | `pushCombatState`를 지우고 `AgentStore agents` 멤버를 추가했다. addUnits에서 uid를 발급하고, eraseAt은 `agents.moveLast`를 호출하고, removeDead는 `crowd.agent.hp`를 쓴다 |
| `native/src/ai/combat_tuning.hpp` | 새 수치 전체. 결속 수치(CALLOUT, FEAR_SHARE 등)는 삭제했다 |
| `native/src/ai/combat_data.hpp` | `ContactOffer`, `CombatScratch`(uidIndex, partner, trusted, radioHolders, board, component, queue), `CombatReport`(deaths, shots, members, linkSum, contactSum, networks, radio, panicking) |
| `native/src/ai/combat_senses.*` | 격자, `uidIndex`, 좀비 표적. 동료 수 계산은 삭제했다 |
| `native/src/ai/link_network.*` | 링크 정리, 형성, partner와 trusted 해석, 무전 배정과 재배정, `measure`(BFS로 연결망 수 계산, 리포트 채우기), `setEnabled`(비교 실험용 통신 끄기) |
| `native/src/ai/message_relay.*` | board 스냅샷과 접촉, 의도, 지원 요청, 소식, 엄호 수락 교환 |
| `native/src/ai/zombie_brain.*` | `crowd.agent.*`를 쓰도록 바꿨고, 둘러서는 각도는 uid 기반이다 |

### 남은 작업 (순서대로)

1. **`ai/soldier_brain.hpp/.cpp` 다시 쓰기.** 지금 파일은 옛 결속 버전이라 컴파일되지 않는다. 헤더 설계안은 다음과 같다.
   - `update(crowd, groups, const scratch, random, hasAmmo, delta, report)`: shots만 report에 쓴다. 나머지는 `LinkNetwork::measure`가 쓴다.
   - `feelFear`: 위 공포 규칙과 지원 요청을 처리하고 가장 가까운 좀비 인덱스를 돌려준다. 맡았는지 여부는 `heardClaims > 0`으로 판단한다.
   - `chooseStance`: 공황 도주(링크 상대 쪽)와 전진 중 정지를 정한다.
   - `tryCoveredReload`: 이웃 board의 `coverFor == 내 uid`인지 확인한다.
   - `pickTarget`: 내 `contactUid` 슬롯을 `uidIndex`로 현재 위치에 맞춘 뒤 점수를 매긴다.
   - `fire`: 위 명중률을 적용하고, `intentUid`와 `intentDamage`를 갱신하고, 탄창을 처리한다.
   - `heardClaims`: 믿을 수 있는 partner의 `board.intentUid`와 `board.relay*`(relaySource가 내 uid인 것은 제외)를 합친다.
   - `isMoving`, `goalOf`: 대열 목표 또는 moveX/moveZ.
   - 주의: 쏘지 않는 단계(쿨다운, 재장전, 공황, 표적 없음)에는 의도를 지운다(`NO_UID`). 공황이나 재장전 중에는 `wantCover = 0`이다.
2. **`ai/squad_combat.*` 다시 쓰기.** 순서는 `senses.sense` → `network.update` → `relay.exchange` → `zombies.update` → `soldiers.update` → `countDeaths` → `network.measure`이다.
   - countDeaths: 죽은 병사마다 8m 안의 병사(격자)에 공포 +0.2를 준다. 죽은 병사의 링크 상대(`linkUid` → `uidIndex`)에게 `newsId = ++newsCounter`, `newsHops = NEWS_HOPS`를 준다.
   - resetReport에서 새 report 필드를 모두 초기화한다.
   - `alertGroup`은 `crowd.agent.aggro`를 쓴다.
   - `setNetworkEnabled(bool)` → `network.setEnabled`.
   - 게터: getDeaths, getShots, getLinks(linkSum/members), getNetworks, getHasRadio, getKnowledge(contactSum/members), getPanicking.
3. **`crowd_system.*`**: `getGroupCohesion`을 지우고 `get_group_links`, `get_group_networks`, `get_group_has_radio`, `get_group_knowledge`, `set_network_enabled`를 추가하고 바인딩한다.
4. **GDScript**
   - `scripts/sim/battle_rules.gd`: `squad.cohesion` 대신 links, networks, has_radio를 채운다.
   - `scripts/sim/squad.gd`: 필드를 교체한다.
   - `scripts/ui/hud.gd`: 분대 줄에 "연결 2.8  망 1  무전 O"를 표시하고, 선택 정보의 결속 문구를 교체한다.
5. **빌드**: `.\build.ps1`. SConstruct는 이미 `src/ai/*.cpp`를 포함한다. `native/src/ai/*.obj`의 옛 결과물은 지워도 된다.
6. **테스트와 측정**
   - `tests/test_rules.gd` 전체 통과
   - `tests/cohesion_duel.gd`와 `tests/cohesion_report.gd`를 연결망 비교용으로 바꾼다(이름 변경 권장). 같은 밀도에서 통신을 켠 경우와 끈 경우(`set_network_enabled`), 흩어짐과 뭉침, 10m 간격 줄(연결됨)과 14m 간격 줄(끊김)을 비교한다.
   - `test_rules.gd`의 `_test_cohesion`을 "통신을 켠 뭉친 분대가 통신을 끈 뭉친 분대보다 낫다"로 바꾼다.
   - 무전병 사망 → 4초 뒤 재배정 확인
   - 전체 공략 시뮬레이션과 전투 단계 시간 측정(이전 평균 0.4ms. 메시지 판 복사가 추가되어 늘어날 수 있다)
7. **문서**: [AI_TECH.md](../AI_TECH.md)는 아직 **옛 결속 설계**를 설명한다(커밋되지 않은 파일). 새 설계로 다시 쓰고, `docs/daily_dev.md`에 기록한다.

## 4. 주의할 점

- uid는 `crowd.nextUid`에서 1부터 발급하고 다시 쓰지 않는다. `uidIndex`는 매 단계 `nextUid` 크기로 만든다. 접촉과 링크의 uid를 쓰기 전에 범위와 `-1`을 확인한다.
- 유닛 삭제는 "마지막을 빈자리로 옮기기"라서 인덱스가 바뀐다. 단계를 넘어 남는 참조는 반드시 uid로 둔다.
- `removeUnits`(탈영, 테스트)와 `removeDead` 모두 `eraseAt` → `AgentStore::moveLast`를 거치므로 배열 길이가 맞는다. 새 AgentData 필드를 추가하면 `agent_store.cpp`의 push와 moveLast 양쪽에 넣어야 한다.
- `LinkNetwork::handRadios`는 처음에는 무리마다 바로 무전기를 준다. 무전병이 죽으면 4초 뒤에 준다. 무리 번호는 병사 무리(0~9)만 쓴다.
- 이전 설계에서 측정한 문제(병력을 많이 모으면 너무 쉽다, 탄약 소모, 길찾기 없음, 분대 겹침, 구역이 원격으로 탈환됨 등)는 `AI_TECH.md` 9장에 있다. 새 설계에서도 다시 확인해야 한다.
- 커밋되지 않은 사용자 파일 `build.ps1`(수정됨)과 `PROBLEM.md`는 건드리지 않는다.
