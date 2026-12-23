#pragma once

// 전투 AI 수치. 거리는 미터, 시간은 초.
// 병사: 이동 명령이 먼저다. 명령을 마친 뒤 사거리 안에 좀비가 있으면 멈춰서 쏘고, 없으면 대열을 따라간다.
// 좀비: 보이는 병사는 쫓아가서 문다. 안 보이면 군집 신호(HordeSignals)로 받은 위치를 포위한다.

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
constexpr float MOVING_AIM = 0.5f;        // 걸으면서 쏠 때 명중률 배율
constexpr float ORDER_ARRIVED = 1.0f;     // 자기 자리에 이만큼 다가가면 이동 명령을 마친다
constexpr float ORDER_PATIENCE = 1.5f;    // 막혀서 이만큼 못 움직이면 이동 명령을 포기하고 싸운다
constexpr float ORDER_MIN_PACE = 0.3f;    // 이보다 느리면 막힌 것으로 본다

// 병사 협력 이동(SquadCohesion)
constexpr float TEAM_GOAL_RADIUS = 16.0f; // 목표가 이 안에 모인 병사는 한 팀이다
constexpr float TEAM_RADIUS = 30.0f;      // 이보다 떨어진 동료는 기다리지 않는다
constexpr float LANE_LIMIT = 5.0f;        // 모퉁이를 돌 때 팀 경로에서 벗어나는 최대 거리
constexpr float LEAD_LIMIT = 3.0f;        // 팀 평균보다 이만큼 앞서면 속도를 늦춘다
constexpr float LEAD_PACE = 0.6f;
constexpr float PERSONAL_SPACE = 1.5f;    // 이보다 가까운 동료에게서 비켜난다. 대열 간격(1.6)보다 작아야 한다
constexpr float PUSH_SPEED = 3.0f;

// 좀비
constexpr float ZOMBIE_HP = 100.0f;
constexpr float AGGRO_RADIUS = 22.0f;
constexpr float CHASE_RADIUS = 40.0f;
constexpr float CHASE_SPEED = 4.0f;
constexpr float STAGGER_TIME = 0.6f;
constexpr float STAGGER_SLOW = 0.3f;
constexpr float BITE_RANGE = 1.3f;
constexpr float BITE_INTERVAL = 1.2f;
constexpr float BITE_DAMAGE = 30.0f;
constexpr float CROWD_RING = 0.8f;        // 한 병사에게 몰린 좀비가 둘러서는 반지름

// 좀비 군집 신호(HordeSignals)
constexpr float HEAR_RADIUS = 80.0f;      // 총소리가 들리는 거리
constexpr float HEAR_ERROR = 0.2f;        // 소리로 짐작한 위치의 최대 오차(들은 거리에 대한 비율)
constexpr float LEAD_MEMORY = 25.0f;      // 짐작한 위치를 믿고 따라가는 시간
constexpr float LEAD_REFRESH = 1.0f;      // 이보다 최근에 직접 알게 된 좀비는 총소리를 다시 듣지 않는다
constexpr float SHOUT_RADIUS = 45.0f;     // 울부짖음이 닿는 거리
constexpr float SHOUT_DELAY = 0.6f;       // 전해 들은 좀비가 다시 울부짖기까지
constexpr float SHOUT_COOLDOWN = 4.0f;    // 같은 좀비가 다시 울부짖기까지
constexpr int MAX_SHOUT_HOPS = 3;         // 이만큼 건너 전해 들은 좀비는 더 전하지 않는다
constexpr float RELAY_DECAY = 0.9f;       // 전할 때마다 믿는 시간이 이 비율로 준다
constexpr float RELAY_ERROR = 3.0f;       // 전할 때마다 더해지는 최대 오차(m)
constexpr float HORDE_SPEED = 3.6f;       // 짐작한 위치로 몰려가는 속도
constexpr float FLANK_RADIUS = 14.0f;     // 포위할 때 짐작한 위치에서 둘러설 거리
constexpr float FLANK_SPREAD = 1.6f;      // 포위 자리를 옆으로 흩는 각도(라디안)
constexpr float SEARCH_RADIUS = 3.0f;     // 짐작한 위치에 도착해도 아무도 없으면 곧 잊는다
constexpr float SEARCH_MEMORY = 3.0f;

constexpr float STRIKE_FALLOFF = 0.8f;   // 폭발 가장자리에서 피해가 이만큼 줄어든다

constexpr float GRID_CELL = 8.0f;
