#pragma once

// 전투 AI 수치. 거리는 미터, 시간은 초.
//
// 병사의 능력치(명중률, 공포 내성)는 곁에 누가 있든 바뀌지 않는다.
// 병사는 연결된 동료와 메시지를 주고받으며, 메시지는 한 단계에 한 홉씩 퍼진다.
// 집단의 힘은 교환한 정보로 혼자서는 할 수 없는 행동을 하는 데서 나온다.
//   1. 접촉 공유: 동료가 본 좀비를 내 눈으로 보기 전에 쏠 수 있다.
//   2. 사격 의도 공유: 이미 충분히 맞고 있는 좀비를 피해 화력을 나눈다.
//   3. 지원 요청: 붙잡힌 동료의 요청이 중계되어 그 주변 좀비가 먼저 쏴진다.
//   4. 엄호 재장전: 요청과 수락을 주고받은 뒤에만 미리 재장전한다.
//   5. 상황 인식: 다른 동료가 맡고 있는 좀비는 덜 무섭다. 대신 전사 소식도 퍼진다.

// 병사 능력
constexpr float SOLDIER_HP = 100.0f;
constexpr float SIGHT_RANGE = 18.0f;      // 혼자서 좀비를 알아볼 수 있는 거리
constexpr float FIRE_RANGE = 28.0f;       // 위치를 알면 쏠 수 있는 거리
constexpr float MELEE_RANGE = 2.0f;       // 탄약이 없을 때 개머리판으로 칠 수 있는 거리
constexpr float FIRE_INTERVAL = 0.5f;
constexpr int MAGAZINE_SIZE = 20;
constexpr int LOW_ROUNDS = MAGAZINE_SIZE / 10; // 이하이면 엄호를 요청한다. 더 일찍 갈면 쏘지 못하는 시간만 는다
constexpr int COVER_MIN_ROUNDS = MAGAZINE_SIZE / 5; // 엄호를 맡으려면 이보다 많이 남아 있어야 한다
constexpr float RELOAD_TIME = 3.0f;
constexpr float BASE_HIT = 0.35f;         // 가까운 거리 명중률
constexpr float RANGE_FALLOFF = 0.5f;     // 최대 사거리에서 명중률이 이만큼 줄어든다
constexpr float MOVING_AIM = 0.6f;
constexpr float NO_AMMO_AIM = 0.5f;
constexpr float HIT_DAMAGE = 50.0f;
constexpr float HOLD_RADIUS = 20.0f;      // 앞으로 가다가 좀비가 이 안에 오면 멈춰서 쏜다

// 연결
constexpr float VOICE_RANGE = 12.0f;      // 목소리로 연결을 맺을 수 있는 거리
constexpr float VOICE_KEEP = 15.0f;       // 이미 맺은 연결이 끊기는 거리
constexpr float STRANGER_COST = 6.0f;     // 다른 분대원은 이만큼 멀리 있는 것처럼 고른다
constexpr float TRUST_TIME = 4.0f;        // 다른 분대원과는 이만큼 함께 있어야 의도와 엄호를 나눈다
constexpr float RADIO_RANGE = 160.0f;
constexpr float RADIO_PICKUP_TIME = 4.0f; // 무전병이 쓰러지면 다른 병사가 무전기를 줍기까지

// 메시지
constexpr int CONTACT_MAX_HOPS = 6;
constexpr float CONTACT_MAX_AGE = 3.0f;   // 이보다 오래된 위치는 버린다
constexpr float CONTACT_AGE_COST = 4.0f;  // 기억할 위치를 고를 때 1초 묵을 때마다 이만큼 먼 것으로 본다
constexpr float INTENT_SHOTS = 2.0f;      // 사격 의도는 앞으로 이만큼 쏠 피해로 알린다
constexpr int HELP_HOPS = 3;
constexpr float HELP_TRIGGER = 3.0f;      // 이 안에 좀비가 둘 이상이거나 물리면 지원을 요청한다
constexpr float HELP_GRAB = 1.6f;         // 이 안에 좀비가 있으면 물리는 중으로 보고 지원을 요청한다
constexpr float HELP_RADIUS = 5.0f;       // 지원 요청 위치에서 이 안의 좀비를 먼저 쏜다
constexpr float HELP_PRIORITY = 15.0f;
constexpr float COVER_RADIUS = 6.0f;      // 엄호하는 병사는 재장전 중인 동료 주변 좀비를 먼저 쏜다
constexpr float COVER_PRIORITY = 15.0f;
constexpr float OVERKILL_PENALTY = 30.0f;
constexpr int NEWS_HOPS = 3;

// 분대 지휘 AI. 무전기 병사와 이어진 병사들의 보고만 보고 판단하고, 명령은 무전기 병사에게서 퍼진다.
constexpr float COMMAND_INTERVAL = 1.0f;  // 지휘 판단 주기
constexpr float COMMAND_SIGHT = 45.0f;    // 분대 중심에서 이 안의 좀비를 위협으로 센다
constexpr float HOLD_RATIO = 2.0f;        // 아는 좀비가 싸울 수 있는 병사의 이 배 이상이면 전진을 멈춘다
constexpr float DENSE_HOLD_RATIO = 0.5f;  // 빽빽한 분대는 벌려 서야 하므로 더 일찍 멈춘다
constexpr float ADVANCE_SHARE = 0.4f;     // 멈춘 기준의 이 비율 아래로 위협이 줄면 다시 전진한다
constexpr float HOLD_MIN_TIME = 3.0f;
constexpr float WITHDRAW_PANIC = 0.4f;    // 공황 병사가 이 비율 이상이면 물러난다
constexpr float WITHDRAW_LOSS = 0.3f;     // 최근 손실이 이 비율 이상이면 물러난다
constexpr float LOSS_MEMORY = 10.0f;      // 최근 손실을 기억하는 시간
constexpr float WITHDRAW_DISTANCE = 40.0f;
constexpr float WITHDRAW_MIN_TIME = 8.0f;
constexpr float RALLY_PANIC = 0.1f;       // 공황 비율이 이 아래로 내려와야 후퇴를 멈춘다
constexpr float DEPLOY_SPACING = 5.0f;    // 위협이 보이면 이 간격으로 벌려 선다. 이웃과 목소리는 닿는다
constexpr float DEPTH_GAP = 2.0f;         // 정지 임무에서 줄 사이 거리. 뒷줄이 앞으로 다가와 모두 쏠 수 있게 한다

// 공포
constexpr float FEAR_RADIUS = 8.0f;
constexpr int FEAR_ZOMBIE_CAP = 3;
constexpr float STRESS_UNHANDLED = 0.3f;  // 아무도 맡지 않은 가까운 좀비 한 마리당 초당 증가
constexpr float STRESS_HANDLED = 0.05f;   // 동료가 쏘고 있다고 들은 좀비
constexpr float STRESS_PER_BITE = 0.35f;
constexpr float STRESS_SEEN_DEATH = 0.2f; // 눈앞에서 동료가 쓰러질 때
constexpr float STRESS_NEWS = 0.1f;       // 연결망으로 전사 소식을 들을 때
constexpr float STRESS_DECAY = 0.15f;
constexpr float STRESS_MAX = 2.0f;
constexpr float STRESS_AIM_LOSS = 0.35f;
constexpr float PANIC_ENTER = 1.0f;
constexpr float PANIC_LEAVE = 0.4f;
constexpr float FLEE_SPEED = 3.0f;        // 겁에 질려 허둥대므로 좀비보다 느리다
constexpr float FLEE_DISTANCE = 6.0f;
constexpr float FLEE_TRIGGER = 12.0f;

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
