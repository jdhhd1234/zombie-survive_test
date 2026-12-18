#pragma once

// 전투 AI 수치. 거리는 미터, 시간은 초.
//
// 구조는 세 층이다.
//   1. 병사: 자기 눈과 기억으로 좀비를 알고, 상태 머신으로 움직이고, 점수로 표적을 고른다.
//      처음 본 좀비는 반응시간이 지나야 쏜다. 보이지 않는 좀비의 신뢰도는 시간이 지나며 줄어든다.
//   2. 분대: 병사의 접촉 보고를 무전 지연 뒤에 모은다. 작전 상태(전진, 견제, 측면, 돌격, 수습)를
//      정하고 병사에게 역할(따라감, 화력조, 기동조)을 맡긴다.
//   3. 플레이어 명령: 이동 또는 지역 확보. 확보 명령은 진출, 장악, 소탕, 확보 단계로 진행한다.

// 병사 능력
constexpr float SOLDIER_HP = 100.0f;
constexpr float WOUNDED_HP = 40.0f;       // 이 아래면 크게 다쳤다
constexpr float SIGHT_RANGE = 18.0f;      // 혼자서 좀비를 알아볼 수 있는 거리
constexpr float FIRE_RANGE = 28.0f;       // 분대 보고로 어디를 볼지 알면 이 거리까지 찾아 쏜다
constexpr float MELEE_RANGE = 2.0f;       // 탄약이 없을 때 개머리판으로 칠 수 있는 거리
constexpr float FIRE_INTERVAL = 0.5f;
constexpr int MAGAZINE_SIZE = 20;
constexpr float RELOAD_TIME = 3.0f;
constexpr float BASE_HIT = 0.35f;         // 가까운 거리 명중률
constexpr float RANGE_FALLOFF = 0.5f;     // 최대 사거리에서 명중률이 이만큼 줄어든다
constexpr float MOVING_AIM = 0.6f;
constexpr float WOUNDED_AIM = 0.7f;
constexpr float NO_AMMO_AIM = 0.5f;
constexpr float HIT_DAMAGE = 50.0f;
constexpr float WOUNDED_SPEED = 0.7f;     // 크게 다친 병사의 걸음 배율

// 감지와 기억
constexpr float REACTION_MIN = 0.20f;     // 병사마다 이 사이에서 반응시간을 뽑는다
constexpr float REACTION_MAX = 0.48f;
constexpr float MEMORY_FADE = 9.0f;       // 가려진 좀비의 신뢰도가 0이 되기까지
constexpr float MEMORY_MIN_CONFIDENCE = 0.12f; // 이 아래면 표적 후보에서 빠지고 잊는다
constexpr float BLIND_TOLERANCE = 2.0f;   // 안 보이는 좀비를 기억한 위치로 쏠 때, 좀비가 이 안에 있어야 맞는다

// 표적 점수: 신뢰도 x 3 - 거리 x 0.045 + 보정
constexpr float SCORE_CONFIDENCE = 3.0f;
constexpr float SCORE_DISTANCE = 0.045f;
constexpr float SCORE_TARGETS_ME = 1.0f;  // 나를 노리는 좀비
constexpr float SCORE_FOCUS = 0.6f;       // 분대 집중 표적
constexpr float SCORE_VISIBLE = 0.3f;     // 지금 보이는 좀비

// 분대 보고
constexpr float RADIO_DELAY = 0.8f;       // 보고가 분대에 반영되기까지
constexpr float REPORT_INTERVAL = 1.0f;   // 같은 좀비를 다시 보고하는 간격
constexpr float REPORT_REPEAT_GAP = 2.0f; // 이 안의 위치를 방금 보고했으면 다시 보내지 않는다
constexpr float CONTACT_FORGET = 9.0f;    // 분대가 갱신 없는 접촉을 잊기까지
constexpr int SQUAD_CONTACT_CAP = 48;

// 병사 행동
constexpr float REPOSITION_RANGE = 4.5f;  // 이 안의 좀비에게서 물러난다
constexpr float REPOSITION_STEP = 3.0f;
constexpr float REPOSITION_SPEED = 2.5f;
constexpr float SLOT_REACHED = 0.7f;      // 자리에 닿은 것으로 보는 거리
constexpr float HALT_RANGE = 20.0f;       // 가는 쪽에 보이는 좀비가 이 안이면 멈춰서 쏜다
constexpr float FLEE_SPEED = 3.0f;        // 겁에 질려 허둥대므로 좀비보다 느리다
constexpr float FLEE_DISTANCE = 6.0f;
constexpr float ESCAPE_BLOCK_RADIUS = 4.0f; // 달아날 곳 이 안에 좀비가 있으면 길이 막혔다

// 사기(절망). 압박에 (1.5 - 규율)을 곱하고 지원을 뺀 만큼 초당 쌓인다.
constexpr float DISCIPLINE_MIN = 0.4f;
constexpr float DISCIPLINE_MAX = 0.7f;
constexpr float FEAR_RADIUS = 8.0f;
constexpr int FEAR_ZOMBIE_CAP = 3;
constexpr float DESPAIR_NEAR = 0.8f;      // 가까운 좀비 한 마리당
constexpr float DESPAIR_GRABBED = 1.0f;   // 좀비가 몸에 붙었다
constexpr float DESPAIR_WOUND = 1.0f;     // 잃은 체력 비율만큼
constexpr float DESPAIR_NO_AMMO = 0.5f;
constexpr float DESPAIR_RELOADING = 0.4f; // 가까이 좀비가 있는데 재장전 중
constexpr float LOCAL_ENEMY_RADIUS = 20.0f;
constexpr float LOCAL_FRIEND_RADIUS = 15.0f;
constexpr float DESPAIR_RATIO = 0.3f;     // 주변 좀비가 주변 동료보다 많은 배수만큼
constexpr float DESPAIR_RATIO_CAP = 1.5f;
constexpr float SUPPORT_RADIUS = 10.0f;
constexpr int SUPPORT_CAP = 4;
constexpr float DESPAIR_SUPPORT = 0.15f;  // 곁의 동료 한 명당 빼는 양
constexpr float DESPAIR_DECAY = 0.3f;
constexpr float DESPAIR_CALM_DECAY = 1.0f; // 압박이 없을 때
constexpr float DESPAIR_PER_BITE = 1.5f;
constexpr float DESPAIR_SEEN_DEATH = 1.5f;
constexpr float SEEN_DEATH_RADIUS = 10.0f;
constexpr float DESPAIR_NEWS = 0.5f;      // 무전으로 분대원 사망을 들었다
constexpr float DESPAIR_BREAK = 8.0f;
constexpr float DESPAIR_HOLD_GRIT = 1.25f; // 진지를 지키는 명령이면 이 배까지 버틴다
constexpr float DESPAIR_RALLY = 4.0f;     // 이 아래로 내려오면 다시 싸운다
constexpr float DESPAIR_MAX = 12.0f;
constexpr float DESPAIR_AIM_LOSS = 0.35f;

// 분대 작전
constexpr float SQUAD_THINK = 0.5f;
constexpr float SQUAD_SIGHT = 45.0f;      // 분대 중심에서 이 안의 접촉을 상황 판단에 쓴다
constexpr float ENGAGE_RANGE = 30.0f;     // 아는 좀비가 이 안에 오면 멈춰 화력으로 붙잡는다
constexpr float FIX_LOST_TIME = 2.0f;     // 접촉이 이만큼 없으면 다시 전진한다
constexpr float ASSAULT_RATIO = 0.3f;     // 아는 좀비가 싸울 수 있는 병사의 이 배 아래면 돌격
constexpr float ASSAULT_STOP_RATIO = 0.6f;
constexpr float ASSAULT_MIN_DISTANCE = 8.0f;
constexpr float FIX_SETTLE = 3.0f;        // 화력조가 자리 잡는 시간
constexpr int FLANK_MIN_FIGHTERS = 6;
constexpr float FLANK_RATIO = 0.5f;       // 이 이상 몰려올 때만 측면 기동이 값어치가 있다
constexpr float FLANK_SAFE = 12.0f;       // 좀비가 이보다 가까우면 기동하지 않는다
constexpr float FLANK_SHARE = 0.34f;      // 기동조 비율
constexpr float FLANK_GAP = 6.0f;         // 횡대 끝에서 기동조가 시작하는 거리
constexpr float FLANK_SPACING = 4.0f;
constexpr float FLANK_TIMEOUT = 15.0f;
constexpr float FLANK_HOLD = 2.0f;        // 기동조가 자리 잡은 뒤 다시 판단하기까지
constexpr float RECOVER_BROKEN = 0.3f;    // 무너진 병사가 이 비율 이상이면 수습
constexpr float RECOVER_LOSS = 0.25f;     // 최근 손실이 이 비율 이상이면 수습
constexpr float LOSS_MEMORY = 10.0f;
constexpr float RECOVER_DISTANCE = 30.0f;
constexpr float RECOVER_MIN_TIME = 6.0f;
constexpr float RECOVER_RALLY = 0.1f;     // 무너진 병사 비율이 이 아래로 내려와야 수습을 끝낸다
constexpr float RECOVER_CLEAR = 15.0f;    // 가장 가까운 좀비가 이보다 멀어야 수습을 끝낸다
constexpr float DEPLOY_SPACING = 5.0f;    // 위협이 보이면 이 간격으로 벌려 선다
constexpr float DEPTH_GAP = 2.0f;         // 횡대 줄 사이 거리. 뒷줄이 앞으로 다가와 모두 쏠 수 있게 한다
constexpr float WOUNDED_PULLBACK = 4.0f;  // 다친 병사는 분대 중심에서 위협 반대쪽 이만큼에 선다

// 플레이어 명령
constexpr float ARRIVE_RADIUS = 6.0f;
constexpr float TAKE_QUIET = 4.0f;        // 이만큼 조용하면 소탕을 시작한다
constexpr float SWEEP_SHARE = 0.5f;       // 소탕 지점은 목표 지역 반지름의 이 비율에 있다
constexpr int SWEEP_POINTS = 4;
constexpr float SWEEP_REACHED = 8.0f;

// 좀비
constexpr float ZOMBIE_HP = 100.0f;
constexpr float AGGRO_RADIUS = 22.0f;
constexpr float CHASE_RADIUS = 40.0f;
constexpr float NOISE_RADIUS = 45.0f;     // 방금 총을 쏜 병사는 이 거리의 좀비까지 끌어들인다
constexpr float HUNT_RADIUS = 80.0f;      // 경보를 들은 좀비는 보이는 병사가 없으면 이 거리까지 찾아간다
constexpr float CHASE_SPEED = 3.6f;
constexpr float STAGGER_TIME = 0.6f;
constexpr float STAGGER_SLOW = 0.3f;
constexpr float BITE_RANGE = 1.3f;
constexpr float BITE_INTERVAL = 1.2f;
constexpr float BITE_DAMAGE = 30.0f;
constexpr float CROWD_RING = 0.8f;        // 한 병사에게 몰린 좀비가 둘러서는 반지름

constexpr float GRID_CELL = 8.0f;

// 조(8명)와 이동
constexpr int TEAM_SIZE = 8;
constexpr float TEAM_SPACING = 9.0f;      // 소대 안 조끼리 옆 간격
constexpr float TEAM_STAGGER = 3.0f;      // 홀수 조는 이만큼 뒤에 선다
constexpr float MEMBER_SIDE = 2.2f;       // 쐐기 대형에서 조원 옆 간격
constexpr float MEMBER_BACK = 1.8f;       // 쐐기 대형에서 조원 앞뒤 간격
constexpr float MEMBER_JITTER = 0.6f;     // 조원마다 자리를 이만큼 흩뜨린다
constexpr float LEADER_PACE = 1.0f;       // 조장은 소대 속도로 간다. 조원은 이보다 조금 빨라 따라붙는다
constexpr float FOLLOWER_PACE_MIN = 1.0f;
constexpr float FOLLOWER_PACE_SPREAD = 0.1f;
constexpr float CATCH_UP_DISTANCE = 5.0f; // 자리에서 이만큼 떨어지면 서둘러 따라간다
constexpr float CATCH_UP_PACE = 1.15f;
constexpr float LEADER_MOVING = 3.0f;     // 조장이 목표에서 이만큼 멀면 아직 가는 중이다
constexpr float TEAM_FACE_DISTANCE = 12.0f; // 소대 중심이 목표에서 이만큼 멀 때만 진행 방향을 다시 잡는다

// 명령 수행
constexpr float ORDER_LISTEN = 1.4f;      // 조장이 무전으로 명령을 듣는 시간
constexpr float ORDER_STAGGER = 0.12f;    // 조원은 순번마다 이만큼 늦게 출발한다

// 감지와 엄폐
constexpr float ALERT_TIME = 0.7f;
constexpr float COVER_TRIGGER = 26.0f;    // 아는 좀비가 이 안이면 엄폐물을 찾는다
constexpr float COVER_SEARCH = 10.0f;     // 내 위치에서 이 안의 엄폐 지점만 본다
constexpr float COVER_ABANDON = 5.0f;     // 좀비가 이보다 가까우면 엄폐를 버리고 물러난다
constexpr float COVER_FACING = 0.3f;      // 엄폐물이 위협 쪽을 이만큼 이상 가려야 한다
constexpr float COVER_SLOT_WEIGHT = 0.6f; // 맡은 자리에서 먼 엄폐 지점은 덜 고른다
constexpr float COVER_RETRY = 1.0f;
constexpr float COVER_REACHED = 0.6f;
constexpr float COVER_SPRINT = 1.15f;     // 엄폐물로 급하게 뛰어가는 속도 배율
constexpr float COVER_AIM = 1.15f;        // 엄폐물에 기대 쏘면 명중률이 오른다
constexpr float COVER_DIVE_TIME = 0.6f;   // 엄폐물에 몸을 던져 웅크리는 시간

// 지원
constexpr float RADIO_CALL_TIME = 2.0f;
constexpr float SUPPORT_CALL_RANGE = 90.0f; // 지원 요청을 받는 다른 소대까지 거리
constexpr float SUPPORT_CALL_GAP = 20.0f;   // 지원 요청 사이 최소 간격
constexpr float MEDIC_SAFE = 12.0f;       // 이 안에 보이는 좀비가 없어야 치료한다
constexpr float MEDIC_RANGE = 25.0f;      // 이 안의 조원만 치료하러 간다
constexpr float BANDAGE_REACH = 1.3f;
constexpr float BANDAGE_TIME = 6.0f;
constexpr float BANDAGE_HEAL = 40.0f;
constexpr float BANDAGE_MAX_HP = 80.0f;
