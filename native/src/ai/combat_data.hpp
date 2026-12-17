#pragma once

#include "spatial_grid.hpp"

#include <cstdint>
#include <vector>

// 한 전투 단계 동안 쓰는 중간 계산값. 유닛 배열과 같은 인덱스를 쓴다.
struct CombatScratch
{
    SpatialGrid soldierGrid;
    SpatialGrid zombieGrid;
    std::vector<std::uint8_t> isSoldier;
    std::vector<std::uint8_t> isZombie;
    std::vector<int> allies;       // 병사: 결속 반경 안의 동료 수
    std::vector<int> coverAllies;  // 병사: 그중 지금 바로 쏠 수 있는 동료 수
    std::vector<int> threatTarget; // 좀비: 노리는 병사, 없으면 -1
    std::vector<float> threatDist; // 좀비: 노리는 병사까지 거리
    std::vector<float> claimed;    // 좀비: 이번 단계에 이미 겨눠진 기대 피해
    std::vector<int> nearby;       // 격자 검색 결과를 담는 버퍼
};

// 마지막 전투 단계의 결과. 무리 번호가 곧 인덱스다.
struct CombatReport
{
    std::vector<int> deaths;
    std::vector<int> shots;
    std::vector<int> members;   // 살아 있는 병사 수
    std::vector<int> allySum;   // 병사별 동료 수의 합. members로 나누면 평균 결속
    std::vector<int> panicking;
};
