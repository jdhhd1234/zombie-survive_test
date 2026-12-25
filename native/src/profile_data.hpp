#pragma once

#include <array>

// 프로파일러가 시간을 재는 구간
constexpr int PROFILE_COHESION = 0;
constexpr int PROFILE_MOVE = 1;
constexpr int PROFILE_PATH = 2; // PROFILE_MOVE 안에 들어 있다
constexpr int PROFILE_GRID = 3;
constexpr int PROFILE_PAIRS = 4;
constexpr int PROFILE_SEPARATE = 5;
constexpr int PROFILE_WALLS = 6;
constexpr int PROFILE_COMBAT = 7;
constexpr int PROFILE_VISION = 8;
constexpr int PROFILE_RENDER = 9;
constexpr int PROFILE_COUNT = 10;
// GDScript로 넘길 때의 이름. 위 번호와 순서가 같다.
constexpr std::array<const char*, PROFILE_COUNT> PROFILE_NAMES = { "cohesion", "move", "path", "grid", "pairs",
    "separate", "walls", "combat", "vision", "render" };

// 프로파일러가 세는 양. 이동 단계마다 더한다.
constexpr int TALLY_STEPS = 0;
constexpr int TALLY_ACTIVE = 1; // 충돌 검사에 깨어 있는 유닛
constexpr int TALLY_PAIRS = 2;  // 가까운 두 유닛의 쌍
constexpr int TALLY_PATHS = 3;  // 길을 물은 횟수
constexpr int TALLY_COUNT = 4;
constexpr std::array<const char*, TALLY_COUNT> TALLY_NAMES = { "steps", "active", "pair_count", "path_count" };
