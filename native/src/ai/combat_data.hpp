#pragma once

#include "agent_data.hpp"
#include "spatial_grid.hpp"

#include <cstdint>
#include <vector>

// 병사가 기억할 후보로 받은 좀비 위치 하나.
struct ContactOffer
{
    float score; // 작을수록 먼저 기억한다
    std::uint32_t uid;
    float x;
    float z;
    float age;
    std::uint8_t hops;
};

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

    // 연결 상대의 현재 인덱스와 믿을 수 있는 연결인지. [병사 * LINK_SLOTS + 슬롯]
    std::vector<int> partner;
    std::vector<std::uint8_t> trusted;
    std::vector<int> radioHolders; // 말할 수 있는 무전기 병사

    // 메시지 판: 단계를 시작할 때 모든 병사가 보낸 내용. 병사는 이웃의 것을 여기서만 읽는다.
    AgentData board;

    std::vector<int> component; // 병사가 속한 연결망 번호. 공황이거나 병사가 아니면 -1
    std::vector<int> nearby;    // 격자 검색 결과를 담는 버퍼
    std::vector<int> queue;     // 연결망을 따라가는 버퍼
};

// 마지막 전투 단계의 결과. 무리 번호가 곧 인덱스다.
struct CombatReport
{
    std::vector<int> deaths;
    std::vector<int> shots;
    std::vector<int> members;   // 살아 있는 병사 수
    std::vector<int> linkSum;   // 병사별 연결 수의 합. members로 나누면 평균 연결 수
    std::vector<int> contactSum; // 병사별로 아는 좀비 수의 합
    std::vector<int> networks;  // 분대원이 나뉘어 있는 연결망 수
    std::vector<int> radio;     // 무전기를 가진 병사가 있으면 1
    std::vector<int> panicking;
};
