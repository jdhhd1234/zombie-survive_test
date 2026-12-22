#pragma once

// 전투 AI 수치. 거리는 미터, 시간은 초.
// 병사: 사거리 안 가장 가까운 좀비가 있으면 멈춰서 쏘고, 없으면 대열을 따라간다.
// 좀비: 병사를 보거나 총소리를 들으면 쫓아가서 문다.

// 병사
constexpr float SOLDIER_HP = 100.0f;
constexpr float FIRE_RANGE = 70.0f;
constexpr float FIRE_INTERVAL = 0.5f;
constexpr int MAGAZINE_SIZE = 20;
constexpr float RELOAD_TIME = 3.0f;
constexpr float BASE_HIT = 0.35f;         // 가까운 거리 명중률
constexpr float RANGE_FALLOFF = 0.5f;     // 최대 사거리에서 명중률이 이만큼 줄어든다
constexpr float MELEE_RANGE = 2.0f;       // 탄약이 없을 때 개머리판으로 칠 수 있는 거리
constexpr float NO_AMMO_AIM = 0.5f;
constexpr float HIT_DAMAGE = 50.0f;
constexpr float MISS_SPREAD = 1.5f;       // 화면 효과: 빗나간 탄이 표적에서 떨어지는 최대 거리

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
