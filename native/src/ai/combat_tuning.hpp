#pragma once

// 개별 전투 수치. 거리는 미터, 시간은 초.
//
// 병사 한 명은 일부러 단순하다. 좀비가 가까우면 멈춰서 가장 가까운 좀비를 쏘고,
// 탄창이 비면 재장전하고, 겁에 질리면 도망친다. 엄폐, 부상자 구조, 회피 같은 개인 기술은 없다.
// 강함은 가까이 붙어 있는 동료 수(결속)에서 나온다.
//   1. 표적 호출: 동료가 많을수록 명중률이 오른다.
//   2. 표적 분담: 동료가 있으면 이미 충분히 맞고 있는 좀비를 피하고,
//      아무 병사에게나 가장 가까이 붙은 좀비를 먼저 쏜다.
//   3. 엄호 재장전: 쏠 수 있는 동료가 있으면 탄창이 비기 전에 미리 갈아 끼운다.
//   4. 공포 완화: 동료가 많을수록 공포를 덜 받고 빨리 가라앉는다.
//   5. 저지 사격: 맞은 좀비는 잠깐 느려진다. 여러 명이 쏘면 좀비가 다가오지 못한다.

// 병사
constexpr float SOLDIER_HP = 100.0f;
constexpr float FIRE_RANGE = 28.0f;
constexpr float MELEE_RANGE = 2.0f;       // 탄약이 없을 때 개머리판으로 칠 수 있는 거리
constexpr float FIRE_INTERVAL = 0.5f;
constexpr int MAGAZINE_SIZE = 20;
constexpr float RELOAD_TIME = 3.0f;
constexpr float BASE_HIT = 0.3f;          // 혼자일 때 가까운 거리 명중률
constexpr float RANGE_FALLOFF = 0.5f;     // 최대 사거리에서 명중률이 이만큼 줄어든다
constexpr float MOVING_AIM = 0.6f;
constexpr float NO_AMMO_AIM = 0.5f;
constexpr float HIT_DAMAGE = 50.0f;
constexpr float HOLD_RADIUS = 20.0f;      // 좀비가 이 안에 있으면 이동을 멈추고 쏜다

// 결속
constexpr float COHESION_RADIUS = 10.0f;
constexpr int COHESION_CAP = 12;
constexpr float CALLOUT_BONUS = 0.025f;   // 동료 한 명당 명중률 증가
constexpr float CALLOUT_MAX = 0.2f;
constexpr int SHARE_MIN_ALLIES = 2;       // 이만큼 동료가 있어야 표적을 나눈다
constexpr float SELF_DISTANCE_WEIGHT = 0.4f;
constexpr float OVERKILL_PENALTY = 30.0f;
constexpr int COVER_MIN_ALLIES = 2;       // 엄호해 줄 동료가 이만큼 있으면 미리 재장전
constexpr int TACTICAL_RELOAD_ROUNDS = MAGAZINE_SIZE / 3;

// 공포
constexpr float FEAR_RADIUS = 8.0f;
constexpr int FEAR_ZOMBIE_CAP = 3;
constexpr float STRESS_PER_ZOMBIE = 0.3f; // 가까운 좀비 한 마리당 초당 증가
constexpr float STRESS_PER_BITE = 0.35f;
constexpr float STRESS_PER_ALLY_DEATH = 0.25f;
// 좀비와 동료 죽음이 주는 공포는 곁의 동료가 많을수록 나뉜다: 배율 = 이 값 / (이 값 + 동료 수)
constexpr float FEAR_SHARE = 3.0f;
constexpr float STRESS_DECAY = 0.08f;
constexpr float STRESS_DECAY_PER_ALLY = 0.06f;
constexpr float STRESS_MAX = 2.0f;
constexpr float STRESS_AIM_LOSS = 0.35f;
constexpr float PANIC_ENTER = 1.0f;
constexpr float PANIC_LEAVE = 0.4f;
constexpr float FLEE_SPEED = 3.0f;     // 겁에 질려 허둥대므로 좀비보다 느리다
constexpr float FLEE_DISTANCE = 6.0f;
constexpr float FLEE_TRIGGER = 12.0f;

// 좀비
constexpr float ZOMBIE_HP = 100.0f;
constexpr float AGGRO_RADIUS = 22.0f;
constexpr float CHASE_RADIUS = 40.0f;
constexpr float NOISE_RADIUS = 45.0f; // 방금 총을 쏜 병사는 이 거리의 좀비까지 끌어들인다
constexpr float HUNT_RADIUS = 80.0f;  // 경보를 들은 좀비는 보이는 병사가 없으면 이 거리까지 찾아간다
constexpr float CHASE_SPEED = 3.6f;
constexpr float STAGGER_TIME = 0.6f;
constexpr float STAGGER_SLOW = 0.3f;
constexpr float BITE_RANGE = 1.3f;
constexpr float BITE_INTERVAL = 1.2f;
constexpr float BITE_DAMAGE = 30.0f;
constexpr float CROWD_RING = 0.8f; // 한 병사에게 몰린 좀비가 둘러서는 반지름

constexpr float GRID_CELL = 8.0f;
