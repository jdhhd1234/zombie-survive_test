#pragma once

#include "spatial_grid.hpp"
#include "tactics_data.hpp"

#include <cstdint>
#include <vector>

// 한 전투 단계 동안 쓰는 중간 계산값. 유닛 배열과 같은 인덱스를 쓴다.
struct CombatScratch
{
    SpatialGrid soldierGrid;
    SpatialGrid zombieGrid;
    std::vector<std::uint8_t> isSoldier;
    std::vector<std::uint8_t> isZombie;
    std::vector<int> uidIndex; // uid로 현재 인덱스를 찾는다. 없으면 -1

    std::vector<int> threatTarget; // 좀비: 노리는 병사, 없으면 -1
    std::vector<float> threatDist; // 좀비: 노리는 병사까지 거리

    std::vector<std::vector<int>> roster; // 무리별 살아 있는 병사 인덱스
    std::vector<std::vector<TeamPlan>> teams; // 무리별 조 계획
    std::vector<int> teamRank; // 병사: 조 안 순번(0이 조장)
    std::vector<int> nearby; // 격자 검색 결과를 담는 버퍼
};

// 마지막 전투 단계의 결과. 무리 번호가 곧 인덱스다.
struct CombatReport
{
    std::vector<int> deaths;
    std::vector<int> shots;
    std::vector<int> members; // 살아 있는 병사 수
    std::vector<int> broken;  // 무너진 병사 수
};
